SHELL := /bin/bash

# The build: a board of boards/*.dts, with its memory size if it has more
# than one.  esp32s31 is the module alone.  See help and make boards.
BOARD ?= esp32s31-n16r16
BOARDS := $(shell scripts/matrix.sh list)
ifeq ($(filter $(BOARD),$(BOARDS)),)
$(error BOARD must be one of $(BOARDS), not "$(BOARD)")
endif

# The version of the images: the tag of a release, else the commit.  CI sets
# it once for each job.  Buildroot and idf.py get it from the environment.
ESP32S31_VERSION ?= $(shell git describe --always --dirty)
ESP32S31_VERSION := $(ESP32S31_VERSION)
export ESP32S31_VERSION

# A setting of the build (scripts/matrix.sh).
setting = $(shell eval "$$(scripts/matrix.sh env $(BOARD))"; echo "$$$(1)")
# The root file system, which the boards share: one of rootfs/*.conf.
ROOTFS ?= $(call setting,ROOTFS)
ROOTFS := $(ROOTFS)

BUILD_DIR := build/$(BOARD)
ROOTFS_DIR := build/rootfs/$(ROOTFS)
LOG_DIR := logs
HOST_OS := $(shell uname -s)

IDF_PATH ?= $(HOME)/esp/esp-idf
IDF_TOOLS_PATH ?= $(HOME)/.espressif
IDF_VERSION := $(shell sed -n 's/^set(IDF_VERSION_M[AI][JN]OR \([0-9]*\))/\1/p' \
	"$(IDF_PATH)/tools/cmake/version.cmake" 2>/dev/null | paste -sd. -)
PYTHON ?= $(lastword $(foreach p,$(sort $(wildcard $(IDF_TOOLS_PATH)/python_env/idf$(IDF_VERSION)_*/bin/python)),$(if $(realpath $(p)),$(p))))
ESPTOOL := $(PYTHON) -m esptool
# The tested esptool, with its flasher stub.
ESPTOOL_VERSION := $(shell cat bootloader/esptool.version)
ESPTOOL_CHECK = @v=$$($(ESPTOOL) version 2>/dev/null | tail -1); \
	test "$$v" = "$(ESPTOOL_VERSION)" || { \
	echo "esptool is $$v, but bootloader/esptool.version wants $(ESPTOOL_VERSION):"; \
	echo '  $(PYTHON) -m pip install esptool==$(ESPTOOL_VERSION)'; exit 1; }
# A host Python upgrade breaks the old virtualenv: PYTHON is the newest one.
IDF_PYTHON_ENV := $(patsubst %/bin/python,%,$(PYTHON))
ESP_RISCV_BIN := $(lastword $(sort $(wildcard $(IDF_TOOLS_PATH)/tools/riscv32-esp-elf/*/riscv32-esp-elf/bin)))
CROSS_COMPILE ?= $(ESP_RISCV_BIN)/riscv32-esp-elf-

# macOS has GNU make as gmake.  On Linux, make is GNU make.
GMAKE ?= $(shell command -v gmake 2>/dev/null || command -v make)
JOBS ?= $(shell sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 4)

OPENSBI_DIR := external/opensbi
OPENSBI_SRC := $(BUILD_DIR)/opensbi-src
OPENSBI_OUT := $(CURDIR)/$(BUILD_DIR)/opensbi
OPENSBI_PATCHES := $(sort $(wildcard opensbi/patches/*.patch))
# The loader config: the common defaults, then the settings of the build.
SDKCONFIG_DEFAULTS := $(CURDIR)/$(BUILD_DIR)/sdkconfig.defaults

# Buildroot runs on Linux: on macOS in a container, with its output in a
# volume (virtiofs is slow).  scripts/buildroot.sh has the steps.
BR_IMAGE ?= esp32s31-buildroot:trixie
BR_VOLUME ?= esp32s31-br
BR_VOLUME_SIZE ?= 60G
# With 8G on an 8 GB Mac, macOS swapped during a build.
BR_MEMORY ?= 6G
# The disk image, copied from the Buildroot output.
BR_OUT := $(ROOTFS_DIR)/buildroot
# GCC needs approximately 1 GB for each job: with more jobs, OOM killed cc1plus.
BR_JOBS ?= 5
export ROOTFS BR_JOBS
ifeq ($(HOST_OS),Darwin)
CONTAINER ?= $(shell command -v container 2>/dev/null)
# $(1): more options of "container run", for a terminal.
BUILDROOT = "$(CONTAINER)" run --rm $(1) --cpus $(JOBS) --memory $(BR_MEMORY) \
	--uid $(shell id -u) --gid $(shell id -g) -e HOME=/br/home -e BR=/br \
	-e ROOTFS=$(ROOTFS) -e BR_JOBS=$(BR_JOBS) \
	-e ESP32S31_VERSION=$(ESP32S31_VERSION) \
	-v $(BR_VOLUME):/br -v "$(CURDIR)":/work "$(BR_IMAGE)" \
	/work/scripts/buildroot.sh
else
BUILDROOT = scripts/buildroot.sh
endif

SD_DISK ?=
# The FAT partition of sdpart, not below 4G.  The root gets the rest minus swap.
SD_DATA_SIZE ?= 28G
export SD_DATA_SIZE

FLASH_PORT ?=
SERIAL_PORT ?=
RESET_PORT ?=
BAUD ?= 115200
BOOT_TIMEOUT ?= 300
OPENOCD_CFG ?= openocd/esp32s31-linux.cfg

.DEFAULT_GOAL := help

# build needs the kernel headers of rootfs for dtb: keep the order with -j.
.NOTPARALLEL:

.PHONY: help version boards check lint patch-check ports build firmware \
	bootloader opensbi dtb \
	kernel defconfigs kernel-check kernel-compile kernel-clean \
	kernel-vmlinux kernel-menuconfig kernel-saveconfig container-image \
	br-volume rootfs rootfs-clean rootfs-menuconfig sdcard sdpart sdwrite \
	sdroot flash monitor openocd clean

# The text after "##" of each target, and the lines that start with "##".
help:
	@awk -F ':.*## ' '/^##/ { print substr($$0, 4) } \
		/^[a-z-]+:.*## / { printf "  make %-18s %s\n", $$1, $$2 }' Makefile

## ESP32-S31 Linux
##
version: ## print the version of the images
	@echo $(ESP32S31_VERSION)

boards: ## list the builds, for BOARD
	@scripts/matrix.sh list

check: ## verify the host tools and the submodules
	@test -n "$(PYTHON)" -a -x "$(PYTHON)" || { echo 'missing ESP-IDF Python environment'; exit 1; }
	@test -n "$(ESP_RISCV_BIN)" -a -x "$(CROSS_COMPILE)gcc" || { echo 'missing Espressif RISC-V toolchain'; exit 1; }
	@test -n "$(GMAKE)" -a -x "$(GMAKE)" || { echo 'missing GNU make'; exit 1; }
	@command -v dtc >/dev/null || { echo 'missing dtc, the device tree compiler'; exit 1; }
	@test -f "$(IDF_PATH)/export.sh" || { echo 'missing ESP-IDF at $(IDF_PATH)'; exit 1; }
ifeq ($(HOST_OS),Darwin)
	@test -n "$(CONTAINER)" -a -x "$(CONTAINER)" || { echo 'missing the container CLI (Buildroot cannot build on macOS)'; exit 1; }
	@"$(CONTAINER)" system status >/dev/null 2>&1 || { echo 'container services are not running: container system start'; exit 1; }
	@"$(CONTAINER)" image inspect "$(BR_IMAGE)" >/dev/null 2>&1 || { echo 'missing the $(BR_IMAGE) image: make container-image'; exit 1; }
endif
	@"$(PYTHON)" -c 'import serial' || { echo 'missing pyserial in ESP-IDF Python environment'; exit 1; }
	$(ESPTOOL_CHECK)
	@git submodule status --recursive

# The checks of CI for each push.  They need no ESP-IDF and no long build.
lint: ## check the scripts, the fragments and the tools (needs shellcheck, ruff)
	@scripts/lint.sh

ports: ## list the connected serial devices
	@"$(PYTHON)" -m serial.tools.list_ports -v

# flash-args.sh checks that each image fits its partition.
build: rootfs firmware ## build all: the rootfs, then the firmware of BOARD

# The parts that differ between the boards of a rootfs: minutes, not hours.
firmware: bootloader opensbi dtb ## the loader, OpenSBI and the device tree
	@scripts/flash-args.sh $(BOARD) >/dev/null

flash: build ## build and flash the complete image (FLASH_PORT)
	@test -n "$(FLASH_PORT)" || { echo 'set FLASH_PORT=/dev/cu.<flash-port>'; exit 1; }
	$(ESPTOOL_CHECK)
	@args=$$(scripts/flash-args.sh $(BOARD)) && \
		$(ESPTOOL) --chip esp32s31 -p "$(FLASH_PORT)" -b 921600 \
		--before default-reset --after hard-reset write-flash $$args

monitor: ## open the Linux terminal (SERIAL_PORT: the UART or the native USB)
	@test -n "$(SERIAL_PORT)" || { echo 'set SERIAL_PORT=/dev/cu.<external-uart>'; exit 1; }
	@"$(PYTHON)" scripts/reset-monitor.py --port "$(SERIAL_PORT)" --baud "$(BAUD)" \
		$(if $(RESET_PORT),--reset-port "$(RESET_PORT)",) --log-dir "$(LOG_DIR)" \
		--timeout "$(BOOT_TIMEOUT)" --success-pattern 'ESP32-S31 Linux / Buildroot' --interactive

openocd: ## start JTAG via the GPIO33/34 USB breakout
	@mkdir -p "$(LOG_DIR)"
	@openocd_bin="$$(command -v openocd 2>/dev/null || true)"; \
	if test -z "$$openocd_bin"; then \
		openocd_bin="$$(find "$(IDF_TOOLS_PATH)/tools/openocd-esp32" \
			\( -path '*/bin/openocd' -o -path '*/bin/openocd.exe' \) \
			-type f 2>/dev/null | sort | tail -n 1)"; \
	fi; \
	test -n "$$openocd_bin" || { echo 'missing OpenOCD'; exit 1; }; \
	exec "$$openocd_bin" -c 'set ESP_RTOS none' -f "$(OPENOCD_CFG)" \
		-l "$(LOG_DIR)/$$(date +%Y%m%d-%H%M%S)-openocd.log"

# The output of Buildroot stays: make rootfs-clean.
clean: ## remove the build output of BOARD, but not that of Buildroot
	@rm -rf "$(BUILD_DIR)"

##
## Component targets, each buildable on its own:
##
# idf.py ignores a changed sdkconfig.defaults.  Here the defaults have priority.
bootloader: ## the ESP-IDF loader application
	@mkdir -p "$(BUILD_DIR)"
	@{ cat bootloader/sdkconfig.defaults && scripts/matrix.sh sdkconfig $(BOARD); } \
		> "$(SDKCONFIG_DEFAULTS).new"
	@cmp -s "$(SDKCONFIG_DEFAULTS).new" "$(SDKCONFIG_DEFAULTS)" || { \
		rm -f "$(BUILD_DIR)/sdkconfig"; \
		mv "$(SDKCONFIG_DEFAULTS).new" "$(SDKCONFIG_DEFAULTS)"; }
	@IDF_PATH="$(IDF_PATH)" scripts/patch-esp-idf.sh --check 2>/dev/null || { \
		echo 'apply the ESP-Hosted patches and the backports to ESP-IDF first:'; \
		echo '  IDF_PATH=$(IDF_PATH) scripts/patch-esp-idf.sh'; exit 1; }
	@want=$$(cat bootloader/esp-idf.version); \
	have=$$(git -C "$(IDF_PATH)" rev-parse HEAD~1); \
	test "$$want" = "$$have" || { \
		echo "ESP-IDF is on $$have, but bootloader/esp-idf.version wants $$want"; exit 1; }
	@export IDF_PYTHON_ENV_PATH="$(IDF_PYTHON_ENV)"; \
	if ! source "$(IDF_PATH)/export.sh" >"$(BUILD_DIR)/idf-export.log" 2>&1; then \
		cat "$(BUILD_DIR)/idf-export.log"; \
		echo 'ESP-IDF environment setup failed (run $(IDF_PATH)/install.sh)'; \
		exit 1; \
	fi; \
	export SOURCE_DATE_EPOCH="$$(git log -1 --format=%ct)"; \
	cd bootloader && idf.py -B ../$(BUILD_DIR)/bootloader \
		-D SDKCONFIG="$(CURDIR)/$(BUILD_DIR)/sdkconfig" \
		-D SDKCONFIG_DEFAULTS="$(SDKCONFIG_DEFAULTS)" \
		-D PROJECT_VER="$(ESP32S31_VERSION)" build

opensbi: ## the patched OpenSBI fw_jump
	@rm -rf "$(OPENSBI_SRC)"
	@mkdir -p "$(OPENSBI_SRC)"
	@cp -R "$(OPENSBI_DIR)"/* "$(OPENSBI_SRC)/"
	@rm -rf "$(OPENSBI_OUT)"
	@# A for loop returns the status of its last iteration: exit on failure.
	@for patch_file in $(OPENSBI_PATCHES); do \
		patch -d "$(OPENSBI_SRC)" -p1 -F0 -s < "$$patch_file" || \
			{ echo "$$patch_file does not apply"; exit 1; }; \
	done
	@$(GMAKE) -C "$(OPENSBI_SRC)" \
		PLATFORM_DIR="$(CURDIR)/opensbi/platform" PLATFORM=esp32s31 \
		O="$(OPENSBI_OUT)" CROSS_COMPILE="$(CROSS_COMPILE)" \
		OPENSBI_VERSION_GIT= \
		ESP32S31_PSRAM_MB=$(call setting,PSRAM_MB) \
		ESP32S31_FB_UNCACHED=$(call setting,LCD) \
		ESP32S31_USB_SERIAL_JTAG_CONSOLE=$(call setting,USB_CONSOLE)
	@cp "$(OPENSBI_OUT)/platform/esp32s31/firmware/fw_jump.elf" "$(BUILD_DIR)/opensbi.elf"
	@cp "$(OPENSBI_OUT)/platform/esp32s31/firmware/fw_jump.bin" "$(BUILD_DIR)/opensbi.bin"

# After "make rootfs", which copies the headers.
dtb: ## the device tree of BOARD
	@test -d "$(ROOTFS_DIR)/include" || { echo "run make rootfs ROOTFS=$(ROOTFS) first"; exit 1; }
	@scripts/build-dtb.sh $(BOARD) "$(ROOTFS_DIR)/include" "$(BUILD_DIR)/board.dtb"

rootfs: br-volume ## Buildroot: the kernel, the userspace and the images
	@$(BUILDROOT) rootfs

rootfs-clean: br-volume ## remove the Buildroot output of ROOTFS
	@$(BUILDROOT) clean

##
## Kernel, which Buildroot builds from a stock release:
##
kernel: br-volume ## rebuild only the kernel
	@$(BUILDROOT) kernel

kernel-check: br-volume ## dry-run the patch series on a pristine tree
	@$(BUILDROOT) kernel-check

# Finds a break in the drivers, for a new kernel or a new ESP-Hosted.
ifneq ($(HOST_OS),Darwin)
kernel-compile: ## compile the kernel of ROOTFS and its device trees (Linux only)
	@$(BUILDROOT) kernel-compile
endif

patch-check: ## apply the ESP-Hosted, OpenSBI and ESP-IDF patches to pristine trees
	@scripts/patch-check.sh

# By hand.  make kernel and make rootfs do this when the kernel inputs change.
kernel-clean: br-volume ## extract the kernel again
	@$(BUILDROOT) linux-dirclean linux-headers-dirclean

kernel-vmlinux: br-volume ## fetch vmlinux from the Buildroot output for GDB
	@$(BUILDROOT) vmlinux
	@ls -l "$(ROOTFS_DIR)/vmlinux"

kernel-menuconfig: br-volume ## configure the kernel
	@$(call BUILDROOT,-i -t) linux-menuconfig

kernel-saveconfig: br-volume ## write linux.config back (ROOTFS=panel)
	@$(BUILDROOT) linux-update-defconfig
	@git diff --stat -- br2-external/board/esp32s31/linux.config

##
## Buildroot (on macOS, it runs in a container):
##
container-image: ## build the Debian build image (macOS only)
	@test -n "$(CONTAINER)" || { echo 'missing the container CLI'; exit 1; }
	@"$(CONTAINER)" build -t "$(BR_IMAGE)" container

# Buildroot must not run as root, so give the volume to the user one time.
br-volume:
ifeq ($(HOST_OS),Darwin)
	@test -n "$(CONTAINER)" || { echo 'missing the container CLI'; exit 1; }
	@"$(CONTAINER)" volume inspect "$(BR_VOLUME)" >/dev/null 2>&1 || { \
		echo "creating the $(BR_VOLUME) volume ($(BR_VOLUME_SIZE))"; \
		"$(CONTAINER)" volume create -s $(BR_VOLUME_SIZE) "$(BR_VOLUME)"; \
		"$(CONTAINER)" run --rm --uid 0 --gid 0 -v $(BR_VOLUME):/br "$(BR_IMAGE)" \
			chown -R $(shell id -u):$(shell id -g) /br; }
endif

rootfs-menuconfig: br-volume ## explore the Buildroot configuration
	@$(call BUILDROOT,-i -t) menuconfig

# Buildroot finds a root file system as <rootfs>_defconfig there.  git ignores the files.
defconfigs: br-volume ## write br2-external/configs from the fragments
	@$(BUILDROOT) defconfigs

##
## Disk (the card or the USB stick), once it is in the Mac
## (see: diskutil list external):
##
sdcard: rootfs ## disk image for a fresh disk
	@test -f "$(BR_OUT)/sdcard.img" || { \
		echo 'Buildroot produced no sdcard.img; check post-image.sh'; exit 1; }
	@ls -l "$(BR_OUT)/sdcard.img"

sdpart: ## lay out a large disk (ERASES SD_DISK=/dev/diskN)
	@scripts/macos-disk.sh part "$(SD_DISK)" $(BR_OUT)

sdwrite: ## write the whole disk image (ERASES SD_DISK=/dev/diskN)
	@scripts/macos-disk.sh write "$(SD_DISK)" $(BR_OUT)

sdroot: ## rewrite only the root partition of SD_DISK=/dev/diskN
	@scripts/macos-disk.sh root "$(SD_DISK)" $(BR_OUT)

##
## FLASH_PORT is the esptool target: the native USB Serial/JTAG
## (/dev/cu.usbmodem*) or the CP2102N UART bridge (/dev/cu.usbserial-*).
## SERIAL_PORT is the port with the Linux console: the UART or the native USB.
## RESET_PORT is a second port.  Its RTS pulse resets the board when
## SERIAL_PORT cannot.  BAUD and BOOT_TIMEOUT set the monitor.
##
## BOARD selects the build, for each target: see make boards.  The default is
## esp32s31-n16r16.  The output goes to build/BOARD.  The boards share four
## root file systems (ROOTFS, from the board): flash, sd (microSD card),
## panel (microSD card, LCD) and usb (USB stick), in build/rootfs/ROOTFS.
