# Copy the boot console to the USB Serial/JTAG CDC endpoint.
ESP32S31_USB_SERIAL_JTAG_CONSOLE ?= 1

# Uncached frame buffer for the LCD.  The Makefile sets it from boards/*.dts.
ESP32S31_FB_UNCACHED ?= 0

# The size of the PSRAM, also from boards/*.dts.
ESP32S31_PSRAM_MB ?= 16

# The CPU has no mstatush and the CLIC no SIE.  shared/ has the shared-memory
# layout of the ESP-Hosted firmware, for poweroff and the cache lock.
platform-genflags-y = -DFW_NO_MSTATUSH -DCLIC_NO_SIE \
	-I$(platform_src_dir)/../../../shared \
	-DESP32S31_USB_SERIAL_JTAG_CONSOLE=$(ESP32S31_USB_SERIAL_JTAG_CONSOLE) \
	-DESP32S31_FB_UNCACHED=$(ESP32S31_FB_UNCACHED) \
	-DESP32S31_PSRAM_MB=$(ESP32S31_PSRAM_MB)

PLATFORM_RISCV_XLEN = 32
PLATFORM_RISCV_ABI = ilp32
PLATFORM_RISCV_ISA = rv32imac_zicsr_zifencei
PLATFORM_RISCV_CODE_MODEL = medany

# fw_jump runs from reserved PSRAM and starts the kernel in PSRAM.  Internal
# SRAM is for the ESP-IDF firmware, which stays in memory on hart 0.
FW_TEXT_START = 0x50f00000
FW_JUMP = y
FW_JUMP_ADDR = 0x50000000

platform-objs-y += platform.o
