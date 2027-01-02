# gowin.mk -- DEVICE=tangnano20k: Sipeed Tang Nano 20K (GW2AR-LV18QN88C8/I7)
# with a NEORV32 RISC-V SoC, open-source flow (GHDL + yosys, nextpnr-himbaechel,
# gowin_pack, openFPGALoader) in the OSS CAD Suite Docker image. Included by
# the top Makefile, which defines MAKEFILE_PATH, DEVICE, BUILD_PATH,
# TOOL_LOG_DIR, REPORT_DIR, EXPORT_DIR, COMMON_SCRIPTS and the `rev` target.
#
# Flow (each step needs the previous one):
#   sw      software/neorv32/apps/shell -> neorv32_imem_image.vhd (IMEM ROM)
#   synth   yosys: GHDL (NEORV32 + wrapper) + SV (board top, hdl/) -> JSON netlist
#   build   synth + nextpnr-himbaechel (place & route, timing) + gowin_pack -> .fs
#   program load the .fs into the FPGA's SRAM over the BL616 USB-JTAG

PROJECT_NAME  := tangnano20k
BOARD_NAME    := Sipeed Tang Nano 20K

VENDOR        := Gowin
DEVICE_DIR    := $(MAKEFILE_PATH)/fpga/Gowin/TangNano20K
VENDOR_SCRIPTS  := $(MAKEFILE_PATH)/fpga/$(VENDOR)/scripts
CONSTRAINTS_DIR := $(DEVICE_DIR)/constraints
RTL_FILELIST    := $(DEVICE_DIR)/$(DEVICE).f
CST_FILE        := $(CONSTRAINTS_DIR)/$(DEVICE).cst

# nextpnr/gowin_pack names for the GW2AR-18 in the QN88 package.
GOWIN_DEVICE  := GW2AR-LV18QN88C8/I7
GOWIN_CHIPDB  := GW2A-18C
GOWIN_FAMILY  := gw2a
OFL_BOARD     := tangnano20k
# Must match CLK_HZ in board_dependent_top.sv (nextpnr timing target, MHz).
CLK_MHZ       := 27

SYNTH_JSON    := $(BUILD_PATH)/$(DEVICE)/$(PROJECT_NAME)_synth.json
PNR_JSON      := $(BUILD_PATH)/$(DEVICE)/$(PROJECT_NAME)_pnr.json
BITSTREAM     := $(EXPORT_DIR)/$(PROJECT_NAME).fs

# NEORV32 (git submodule) and the application baked into IMEM.
NEORV32_HOME       := $(MAKEFILE_PATH)/third_party/neorv32
NEORV32_WRAPPER    := neorv32_tangnano20k
SW_APP             ?= shell
SW_APP_DIR         := $(MAKEFILE_PATH)/software/neorv32/apps/$(SW_APP)
SW_OUT             := $(BUILD_PATH)/$(DEVICE)/sw/$(SW_APP)
NEORV32_IMEM_IMAGE := $(SW_OUT)/neorv32_imem_image.vhd

# Serial console: the BL616 shows up as two USB serial ports; the second one
# is the FPGA UART (the first is the JTAG channel).
UART_TTY  ?= /dev/ttyUSB1
UART_BAUD ?= 115200

#====================TOOLCHAIN====================================
#
# Everything runs in the OSS CAD Suite image (yosys + GHDL plugin,
# nextpnr-himbaechel, gowin_pack, openFPGALoader, verilator). The image has
# no RISC-V compiler, so `make toolchain` unpacks the xPack GNU RISC-V
# Embedded GCC (the toolchain the NEORV32 docs use, prefix riscv-none-elf-)
# into tools/ (git-ignored), where the container sees it through the mount.
#
OSS_DOCKER_IMAGE ?= oss-cad-suite-ubuntu-24.04.2:2026-12-31
DOCKER_IMAGE     := $(OSS_DOCKER_IMAGE)

YOSYS          ?= yosys
NEXTPNR        ?= nextpnr-himbaechel
GOWIN_PACK     ?= gowin_pack
OPENFPGALOADER ?= openFPGALoader
VERILATOR      ?= verilator

TOOLS_DIR         ?= $(MAKEFILE_PATH)/tools
RISCV_GCC_VERSION ?= 15.2.0-1
RISCV_GCC_SHA256  ?= aaaa8060c914851a3e5ee1ba82cc3d6f80972f90638a05c6e823a37557a33758
RISCV_GCC_TARBALL := xpack-riscv-none-elf-gcc-$(RISCV_GCC_VERSION)-linux-x64.tar.gz
RISCV_GCC_URL     := https://github.com/xpack-dev-tools/riscv-none-elf-gcc-xpack/releases/download/v$(RISCV_GCC_VERSION)/$(RISCV_GCC_TARBALL)
RISCV_GCC_DIR     ?= $(TOOLS_DIR)/xpack-riscv-none-elf-gcc-$(RISCV_GCC_VERSION)
RISCV_GCC         := $(RISCV_GCC_DIR)/bin/riscv-none-elf-gcc

# --privileged -v /dev:/dev give openFPGALoader the USB-JTAG (BL616).
DOCKER_RUN = docker run --rm \
	--privileged -v /dev:/dev \
	--user "$$(id -u):$$(id -g)" \
	-v $(MAKEFILE_PATH):$(MAKEFILE_PATH):rw \
	-w $(MAKEFILE_PATH)

#====================COMMON TARGETS===============================
.PHONY: help toolchain check-neorv32 sw synth build program flash sim sim-netlist term \
        clean-sw clean-project

help:
	@echo "make DEVICE=tangnano20k <target>   (board: $(BOARD_NAME), $(GOWIN_DEVICE))"
	@echo "    other boards: DEVICE=<one of: $(DEVICES)>"
	@echo ""
	@echo "  toolchain        download the xPack RISC-V GCC $(RISCV_GCC_VERSION) into tools/"
	@echo "  sw               build the NEORV32 app (SW_APP, default shell) + IMEM image"
	@echo "  synth            sw + yosys synthesis (+ utilization report)"
	@echo "  build            synth + place & route + bitstream (fails if timing is not met)"
	@echo "  program          load the bitstream into SRAM over USB-JTAG (lost at power-off)"
	@echo "  flash            write the bitstream to the on-board SPI flash (persistent)"
	@echo "  sim              system simulation (Verilator): boots the shell, types commands"
	@echo "  sim-netlist      the same on the post-synthesis netlist (checks BSRAM/DSP mapping)"
	@echo "  term             serial terminal on UART_TTY=$(UART_TTY) at $(UART_BAUD) baud (host)"
	@echo "  clean-sw         delete the software output"
	@echo "  clean            delete build/ and tmp/"
	@echo ""
	@echo "  docker-<target>  run <target> inside $(DOCKER_IMAGE)"
	@echo "                   e.g. make DEVICE=tangnano20k docker-toolchain docker-build docker-program"
	@echo "  docker-shell     interactive shell in that image, repo mounted at $(MAKEFILE_PATH)"
	@echo ""
	@echo "sources $(RTL_FILELIST) + $(NEORV32_HOME)/rtl/file_list_core.f"
	@echo "constraints $(CST_FILE)"

toolchain: $(RISCV_GCC)

$(RISCV_GCC):
	mkdir -p $(TOOLS_DIR)/dl
	cd $(TOOLS_DIR)/dl && curl -fL --retry 3 -o $(RISCV_GCC_TARBALL) $(RISCV_GCC_URL)
	cd $(TOOLS_DIR)/dl && echo "$(RISCV_GCC_SHA256)  $(RISCV_GCC_TARBALL)" | sha256sum -c
	tar -xzf $(TOOLS_DIR)/dl/$(RISCV_GCC_TARBALL) -C $(TOOLS_DIR)
	rm -f $(TOOLS_DIR)/dl/$(RISCV_GCC_TARBALL)
	touch $@

check-neorv32:
	@test -f $(NEORV32_HOME)/rtl/file_list_core.f || { \
	  echo "make: NEORV32 sources missing in $(NEORV32_HOME)."; \
	  echo "      Run 'git submodule update --init third_party/neorv32'."; exit 1; }

#====================SOFTWARE (NEORV32)===========================

sw: check-neorv32 $(RISCV_GCC)
	PATH="$(RISCV_GCC_DIR)/bin:$$PATH" $(MAKE) -C $(SW_APP_DIR) \
	  NEORV32_HOME=$(NEORV32_HOME) SW_OUT=$(SW_OUT) image asm exe

clean-sw:
	rm -rf $(BUILD_PATH)/$(DEVICE)/sw

#====================FPGA (yosys / nextpnr / gowin_pack)==========

synth: sw rev
	mkdir -p $(TOOL_LOG_DIR) $(REPORT_DIR)
	$(YOSYS) -q -l $(TOOL_LOG_DIR)/yosys.log -c $(VENDOR_SCRIPTS)/synth.tcl

build: synth
	mkdir -p $(EXPORT_DIR)
	$(NEXTPNR) --json $(SYNTH_JSON) --write $(PNR_JSON) \
	  --device $(GOWIN_DEVICE) --vopt family=$(GOWIN_CHIPDB) --vopt cst=$(CST_FILE) \
	  --freq $(CLK_MHZ) --report $(REPORT_DIR)/pnr_report.json \
	  -l $(TOOL_LOG_DIR)/nextpnr.log -q
	@grep -A20 'Device utilisation' $(TOOL_LOG_DIR)/nextpnr.log \
	  | grep -E 'LUT4|DFF|ALU|BSRAM|RAM16|MULT36|IOB' | sed 's/^Info: *//' \
	  > $(REPORT_DIR)/pnr_utilization.rpt
	@grep 'Max frequency' $(TOOL_LOG_DIR)/nextpnr.log | tail -1 | sed 's/^Info: *//' \
	  | tee $(REPORT_DIR)/pnr_timing.rpt
	$(GOWIN_PACK) -d $(GOWIN_CHIPDB) -o $(BITSTREAM) $(PNR_JSON) 2>&1 \
	  | { grep -v -e 'is not available, performance will be degraded' -e 'warnings.warn' || true; }
	@echo "bitstream: $(BITSTREAM)"

# No project files in this flow; defined so `make mrproper` works for every DEVICE.
clean-project:
	@true

program:
	$(OPENFPGALOADER) -b $(OFL_BOARD) $(BITSTREAM)

flash:
	$(OPENFPGALOADER) -b $(OFL_BOARD) -f $(BITSTREAM)

#====================SIMULATION (Verilator)=======================
#
# Both simulations run the whole board top in Verilator with
# fpga/Gowin/TangNano20K/sim/tb_tangnano20k.sv acting as the serial terminal
# (it types a few shell commands), then check the transcript for SIM_EXPECT.
#
#   sim          RTL: the NEORV32 wrapper is converted to Verilog by the GHDL
#                plugin (same files and IMEM image as synthesis).
#   sim-netlist  the post-synthesis netlist (the JSON that goes to nextpnr),
#                with yosys' Gowin cell models plus sim/gowin_prims_sim.v for
#                the block RAM and DSP cells. Checks the technology mapping,
#                e.g. the application image in the BSRAM INIT_RAM parameters.
#
SIM_DIR         := $(BUILD_PATH)/$(DEVICE)/sim
SIM_NEORV32_V   := $(SIM_DIR)/$(NEORV32_WRAPPER).v
SIM_SV_LIST     := $(SIM_DIR)/sv_files.f
SIM_TB          := $(DEVICE_DIR)/sim/tb_$(DEVICE).sv
SIMNL_DIR       := $(BUILD_PATH)/$(DEVICE)/sim-netlist
SIMNL_NETLIST   := $(SIMNL_DIR)/$(PROJECT_NAME)_netlist.v
GOWIN_CELLS_SIM ?= $(shell $(YOSYS)-config --datdir 2>/dev/null)/gowin/cells_sim.v

VERILATOR_FLAGS := --binary --timing -j 0 -O2 -Wno-fatal -Wno-lint -Wno-style \
	-Wno-MULTIDRIVEN -Wno-UNOPTFLAT --top-module tb_$(DEVICE)

# Answers the transcript must contain (grep -F, one per line).
define SIM_EXPECT
Tang Nano 20K NEORV32 shell
FPGA CRC-32 accelerator: present
crc32   0xf0000000: present
9 bytes  CRC-32 0xcbf43926
43 bytes  CRC-32 0x414fa339
memtest: PASS, 0 error(s) in 2 completed pass(es)
hw (FPGA, XBUS writes)
TB led_n[5:1] = 01010
TB DONE
endef
export SIM_EXPECT

# $(call sim_run,<dir>): run <dir>/obj/Vtb, keep the transcript, check it.
define sim_run
	cd $(1) && ./obj/Vtb | tee transcript.log
	@cd $(1); \
	printf '%s\n' "$$SIM_EXPECT" | while IFS= read -r want; do \
	  grep -qF -- "$$want" transcript.log || { echo "make: sim: missing '$$want'"; exit 1; }; \
	done && echo "SIM PASS" || { echo "SIM FAIL (transcript: $(1)/transcript.log)"; exit 1; }
endef

sim: sw
	mkdir -p $(SIM_DIR)
	$(YOSYS) -q -l $(SIM_DIR)/ghdl2v.log -c $(VENDOR_SCRIPTS)/neorv32_to_verilog.tcl
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(SIM_DIR)/obj -o Vtb \
	  $(SIM_NEORV32_V) -f $(SIM_SV_LIST) $(SIM_TB) > $(SIM_DIR)/verilator.log 2>&1 \
	  || { tail -30 $(SIM_DIR)/verilator.log; exit 1; }
	$(call sim_run,$(SIM_DIR))

sim-netlist: synth
	mkdir -p $(SIMNL_DIR)
	$(YOSYS) -q -p "read_json $(SYNTH_JSON); write_verilog -noattr $(SIMNL_NETLIST)"
	@# cells_sim.v has empty stubs for the cells gowin_prims_sim.v models; drop them.
	sed -e '/^module SP /,/^endmodule/d' -e '/^module MULT36X36 /,/^endmodule/d' \
	  $(GOWIN_CELLS_SIM) > $(SIMNL_DIR)/cells_sim.v
	$(VERILATOR) $(VERILATOR_FLAGS) -Mdir $(SIMNL_DIR)/obj -o Vtb \
	  $(SIMNL_NETLIST) $(SIMNL_DIR)/cells_sim.v $(DEVICE_DIR)/sim/gowin_prims_sim.v $(SIM_TB) \
	  > $(SIMNL_DIR)/verilator.log 2>&1 \
	  || { tail -30 $(SIMNL_DIR)/verilator.log; exit 1; }
	$(call sim_run,$(SIMNL_DIR))

#====================SERIAL TERMINAL (host)=======================
#
# Runs on the host, not in Docker. Close the terminal before `program`:
# the BL616 cannot program the FPGA while its UART port is open.
#
term:
	@if command -v picocom >/dev/null; then exec picocom -b $(UART_BAUD) $(UART_TTY); \
	elif command -v tio >/dev/null; then exec tio -b $(UART_BAUD) $(UART_TTY); \
	elif command -v screen >/dev/null; then exec screen $(UART_TTY) $(UART_BAUD); \
	else echo "make: no picocom, tio or screen found; open $(UART_TTY) at $(UART_BAUD) 8N1"; exit 1; fi
