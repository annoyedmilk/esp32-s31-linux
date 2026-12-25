// SPDX-License-Identifier: GPL-2.0-or-later
/*
 * The CDC-ACM port of the USB Serial/JTAG controller of the ESP32-S31.
 * Based on esp32_acm.c for the ESP32-S3 by Max Filippov, which Linux had
 * until 7.0: the registers are the same.
 *
 * The controller has no signal for a terminal at the other end.  When the
 * host does not read a full FIFO for STALL, the driver drops the output until
 * the host reads again.  Thus a board on a charger boots at full speed, and
 * no program blocks on the console.
 */

#include <linux/bits.h>
#include <linux/console.h>
#include <linux/io.h>
#include <linux/iopoll.h>
#include <linux/irq.h>
#include <linux/module.h>
#include <linux/of.h>
#include <linux/platform_device.h>
#include <linux/serial_core.h>
#include <linux/timer.h>
#include <linux/tty_flip.h>

#define DRIVER_NAME	"esp32s31-usb-serial"
#define DEV_NAME	"ttyGS"
#define FIFO_SIZE	64

#define EP1_REG			0x00
#define EP1_CONF_REG		0x04
#define EP1_WR_DONE			BIT(0)
#define EP1_IN_FREE			BIT(1)	/* the TX FIFO takes a byte */
#define EP1_OUT_AVAIL			BIT(2)	/* the RX FIFO has a byte */
#define INT_ST_REG		0x0c
#define INT_ENA_REG		0x10
#define INT_CLR_REG		0x14
#define INT_OUT_RECV			BIT(2)
#define INT_IN_EMPTY			BIT(3)

#define STALL_MS	100

struct usj_port {
	struct uart_port port;
	struct timer_list stall;
	bool absent;		/* the host does not read: drop the output */
	bool full;		/* the last packet was full: end the transfer */
};

static struct usj_port usj;

static bool usj_tx_free(struct uart_port *port)
{
	return readl(port->membase + EP1_CONF_REG) & EP1_IN_FREE;
}

static void usj_flush(struct uart_port *port)
{
	writel(EP1_WR_DONE, port->membase + EP1_CONF_REG);
}

static void usj_irq_enable(struct uart_port *port, u32 bit, bool on)
{
	u32 ena = readl(port->membase + INT_ENA_REG);

	writel(on ? ena | bit : ena & ~bit, port->membase + INT_ENA_REG);
}

static void usj_drop(struct uart_port *port)
{
	port->icount.tx += kfifo_len(&port->state->port.xmit_fifo);
	kfifo_reset(&port->state->port.xmit_fifo);
	uart_write_wakeup(port);
}

/* Called with the port lock held. */
static void usj_transmit(struct uart_port *port)
{
	bool sent = false, stopped;
	u8 ch;

	while (usj_tx_free(port)) {
		if (port->x_char) {
			ch = port->x_char;
			port->x_char = 0;
			port->icount.tx++;
		} else if (uart_tx_stopped(port) || !uart_fifo_get(port, &ch)) {
			break;
		}
		writel(ch, port->membase + EP1_REG);
		sent = true;
	}
	/*
	 * The host keeps the data of a full packet until a shorter packet comes.
	 * After the last full packet, a flush of the empty FIFO sends 0 bytes.
	 */
	if (sent || (usj.full && usj_tx_free(port))) {
		usj.full = !usj_tx_free(port);
		usj_flush(port);
		usj.absent = false;
	}
	if (kfifo_len(&port->state->port.xmit_fifo) < WAKEUP_CHARS)
		uart_write_wakeup(port);

	stopped = uart_tx_stopped(port) || kfifo_is_empty(&port->state->port.xmit_fifo);
	if (stopped && !port->x_char && !usj.full) {
		usj_irq_enable(port, INT_IN_EMPTY, false);
	} else if (usj.absent) {
		usj_drop(port);
	} else {
		usj_irq_enable(port, INT_IN_EMPTY, true);
		mod_timer(&usj.stall, jiffies + msecs_to_jiffies(STALL_MS));
	}
}

static void usj_stalled(struct timer_list *t)
{
	struct uart_port *port = &usj.port;

	guard(uart_port_lock_irqsave)(port);
	if (!usj_tx_free(port))
		usj.absent = true;
	usj_transmit(port);
}

static void usj_receive(struct uart_port *port)
{
	while (readl(port->membase + EP1_CONF_REG) & EP1_OUT_AVAIL) {
		u8 ch = readl(port->membase + EP1_REG);

		port->icount.rx++;
		tty_insert_flip_char(&port->state->port, ch, TTY_NORMAL);
	}
	tty_flip_buffer_push(&port->state->port);
}

static irqreturn_t usj_interrupt(int irq, void *data)
{
	struct uart_port *port = data;
	u32 status = readl(port->membase + INT_ST_REG);

	if (!status)
		return IRQ_NONE;
	guard(uart_port_lock_irqsave)(port);
	writel(status, port->membase + INT_CLR_REG);
	if (status & INT_OUT_RECV)
		usj_receive(port);
	if (status & INT_IN_EMPTY)
		usj_transmit(port);
	return IRQ_HANDLED;
}

static unsigned int usj_tx_empty(struct uart_port *port)
{
	return usj.absent || (!usj.full && usj_tx_free(port)) ? TIOCSER_TEMT : 0;
}

static void usj_set_mctrl(struct uart_port *port, unsigned int mctrl)
{
}

static unsigned int usj_get_mctrl(struct uart_port *port)
{
	return TIOCM_CAR | TIOCM_DSR | TIOCM_CTS;
}

/* usj_transmit() looks at uart_tx_stopped(), and ends the transfer first. */
static void usj_stop_tx(struct uart_port *port)
{
}

static void usj_stop_rx(struct uart_port *port)
{
	usj_irq_enable(port, INT_OUT_RECV, false);
}

static int usj_startup(struct uart_port *port)
{
	int ret = request_irq(port->irq, usj_interrupt, 0, DRIVER_NAME, port);

	if (ret)
		return ret;
	guard(uart_port_lock_irqsave)(port);
	writel(INT_IN_EMPTY, port->membase + INT_CLR_REG);
	usj.full = false;
	usj_irq_enable(port, INT_OUT_RECV, true);
	return 0;
}

static void usj_shutdown(struct uart_port *port)
{
	scoped_guard(uart_port_lock_irqsave, port)
		writel(0, port->membase + INT_ENA_REG);
	free_irq(port->irq, port);
	timer_delete_sync(&usj.stall);
}

/* USB has no baud rate: keep the one of the caller. */
static void usj_set_termios(struct uart_port *port, struct ktermios *termios,
			    const struct ktermios *old)
{
	unsigned int baud = uart_get_baud_rate(port, termios, old, 0, 12000000);

	guard(uart_port_lock_irqsave)(port);
	uart_update_timeout(port, termios->c_cflag, baud);
}

static const char *usj_type(struct uart_port *port)
{
	return "ESP32-S31 USB Serial/JTAG";
}

static void usj_config_port(struct uart_port *port, int flags)
{
	if (flags & UART_CONFIG_TYPE)
		port->type = PORT_GENERIC;
}

static const struct uart_ops usj_ops = {
	.tx_empty	= usj_tx_empty,
	.set_mctrl	= usj_set_mctrl,
	.get_mctrl	= usj_get_mctrl,
	.stop_tx	= usj_stop_tx,
	.start_tx	= usj_transmit,
	.stop_rx	= usj_stop_rx,
	.startup	= usj_startup,
	.shutdown	= usj_shutdown,
	.set_termios	= usj_set_termios,
	.type		= usj_type,
	.config_port	= usj_config_port,
};

/* Interrupts can be off here, so jiffies can stand still: poll with a delay. */
static bool usj_console_wait(struct uart_port *port)
{
	u32 conf;

	if (!usj_tx_free(port)) {
		if (usj.absent)
			return false;
		usj_flush(port);
		if (readl_poll_timeout_atomic(port->membase + EP1_CONF_REG, conf,
					      conf & EP1_IN_FREE, 10,
					      STALL_MS * USEC_PER_MSEC)) {
			usj.absent = true;
			return false;
		}
	}
	usj.absent = false;
	return true;
}

static void usj_console_putchar(struct uart_port *port, unsigned char ch)
{
	if (usj_console_wait(port))
		writel(ch, port->membase + EP1_REG);
}

static void usj_console_write(struct console *co, const char *s, unsigned int count)
{
	struct uart_port *port = &usj.port;
	unsigned long flags;
	bool locked = true;

	if (oops_in_progress)
		locked = uart_port_trylock_irqsave(port, &flags);
	else
		uart_port_lock_irqsave(port, &flags);
	uart_console_write(port, s, count, usj_console_putchar);
	/* After a full packet, this sends the one with 0 bytes. */
	if (usj_console_wait(port))
		usj_flush(port);
	if (locked)
		uart_port_unlock_irqrestore(port, flags);
}

static int usj_console_setup(struct console *co, char *options)
{
	return usj.port.membase ? 0 : -ENODEV;
}

static struct uart_driver usj_driver;

static struct console usj_console = {
	.name	= DEV_NAME,
	.write	= usj_console_write,
	.device	= uart_console_device,
	.setup	= usj_console_setup,
	.flags	= CON_PRINTBUFFER,
	.index	= -1,
	.data	= &usj_driver,
};

static struct uart_driver usj_driver = {
	.owner		= THIS_MODULE,
	.driver_name	= DRIVER_NAME,
	.dev_name	= DEV_NAME,
	.nr		= 1,
	.cons		= &usj_console,
};

static int usj_probe(struct platform_device *pdev)
{
	struct uart_port *port = &usj.port;
	struct resource *res;
	int ret;

	port->membase = devm_platform_get_and_ioremap_resource(pdev, 0, &res);
	if (IS_ERR(port->membase)) {
		ret = PTR_ERR(port->membase);
		port->membase = NULL;
		return ret;
	}
	ret = platform_get_irq(pdev, 0);
	if (ret < 0)
		return ret;
	port->irq = ret;
	port->mapbase = res->start;
	port->dev = &pdev->dev;
	port->type = PORT_GENERIC;
	port->iotype = UPIO_MEM;
	port->ops = &usj_ops;
	port->flags = UPF_BOOT_AUTOCONF;
	port->fifosize = FIFO_SIZE;
	timer_setup(&usj.stall, usj_stalled, 0);

	ret = uart_register_driver(&usj_driver);
	if (ret)
		return ret;
	ret = uart_add_one_port(&usj_driver, port);
	if (ret)
		uart_unregister_driver(&usj_driver);
	return ret;
}

static const struct of_device_id usj_of_match[] = {
	{ .compatible = "esp,esp32s31-usb-serial" },
	{ }
};
MODULE_DEVICE_TABLE(of, usj_of_match);

/* The SoC has one controller, and nothing unbinds the console. */
static struct platform_driver usj_platform_driver = {
	.probe	= usj_probe,
	.driver	= {
		.name			= DRIVER_NAME,
		.of_match_table		= usj_of_match,
		.suppress_bind_attrs	= true,
	},
};
builtin_platform_driver(usj_platform_driver);

MODULE_DESCRIPTION("Espressif ESP32-S31 USB Serial/JTAG console");
MODULE_LICENSE("GPL");
