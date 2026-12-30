MAKEFILE_PATH := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
# Local tool paths (optional; see .env.example). Anything set there or on the
# command line overrides the defaults below.
-include $(MAKEFILE_PATH)/.env
export

PROJECT_NAME  := pz7020_starlite
TOP_MODULE    := board_dependent_top
REPO_ROOT     := $(MAKEFILE_PATH)

#====================TARGET DEVICE================================
#
# This project targets exactly one board: the Puzhi PZ7020-StarLite
# (Zynq-7000 XC7Z020-2CLG400I). The DEVICE plumbing of the idp4-firmware
# layout is kept so that the scripts stay the same, but only one value exists.
#
#   DEVICE=zynq7020   Puzhi PZ7020-StarLite, xc7z020clg400-2   -> Vivado
#
DEVICE  := zynq7020
DEVICES := zynq7020

VENDOR        := Xilinx
VENDOR_TAG    := xilinx
DEVICE_FAMILY := zynq
PART          := xc7z020clg400-2
DEVICE_DIR    := $(MAKEFILE_PATH)/fpga/Xilinx/Zynq7020
PROJECT_DIR   := $(DEVICE_DIR)/Vivado
# Vivado IP that has to be imported into the project (generated, not RTL).
XCI_FILES     := $(wildcard $(DEVICE_DIR)/ip/*/*.xci)

COMMON_SCRIPTS  := $(MAKEFILE_PATH)/fpga/common/scripts
VENDOR_SCRIPTS  := $(MAKEFILE_PATH)/fpga/$(VENDOR)/scripts
CONSTRAINTS_DIR := $(DEVICE_DIR)/constraints
RTL_FILELIST    := $(DEVICE_DIR)/$(DEVICE).f

BUILD_PATH      ?= $(MAKEFILE_PATH)/build
TOOL_LOG_DIR    := $(BUILD_PATH)/$(DEVICE)/log
REPORT_DIR      := $(BUILD_PATH)/$(DEVICE)/reports
EXPORT_DIR      := $(BUILD_PATH)/$(DEVICE)/export

# Zynq PS software (software/): built from the hardware handoff of `make build`.
SW_DIR          := $(MAKEFILE_PATH)/software
SW_WORKSPACE    := $(BUILD_PATH)/$(DEVICE)/sw/workspace
SW_EXPORT       := $(BUILD_PATH)/$(DEVICE)/sw/export
XSA_FILE        := $(EXPORT_DIR)/$(PROJECT_NAME).xsa
BITSTREAM       := $(EXPORT_DIR)/$(PROJECT_NAME).bit

#====================TOOLCHAIN (Docker)===========================
#
# Vivado is not installed on the host; it lives in a Docker image. Every
# Vivado target has a docker-<target> twin that runs it inside the image,
# with the repository mounted at the same absolute path so that every path
# below means the same thing inside and outside the container.
#
VIVADO        ?= /opt/Xilinx/2025.2/Vivado/bin/vivado
VITIS         ?= /opt/Xilinx/2025.2/Vitis/bin/vitis
XSDB          ?= /opt/Xilinx/2025.2/Vitis/bin/xsdb
BOOTGEN       ?= /opt/Xilinx/2025.2/Vitis/bin/bootgen
DOCKER_IMAGE  ?= xilinx-vitis-licensed:v2025.2
LICENSE_DIR   ?= $(HOME)/.Xilinx

# --privileged/--net=host/-v /dev match the image's own entry Makefile
# (`make interactive`): the Xilinx license manager enumerates devices through
# libudev and reads the host NIC, and aborts ("realloc(): invalid pointer" in
# libXil_lmgr11) at launch_runs without them. They also give `program` the
# USB JTAG cable.
DOCKER_RUN = docker run --rm \
	--privileged --net=host -v /dev:/dev \
	--user "$$(id -u):$$(id -g)" \
	-v $(LICENSE_DIR):/home/xilinx/.Xilinx:rw \
	-v $(MAKEFILE_PATH):$(MAKEFILE_PATH):rw \
	-w $(MAKEFILE_PATH)

#====================COMMON TARGETS===============================
.PHONY: help rev project build synth update-sources program clean-project

help:
	@echo "make <target>   (board: Puzhi PZ7020-StarLite, part $(PART))"
	@echo ""
	@echo "  rev              generate tmp/revision.sv (git hash + build timestamp)"
	@echo "  project          create the Vivado project in $(PROJECT_DIR)"
	@echo "  update-sources   re-read $(DEVICE).f into an existing project"
	@echo "  synth            synthesis only (+ utilization report)"
	@echo "  build            synthesis + implementation + bitstream (+ reports)"
	@echo "  program          load the bitstream over JTAG (hw_server must see the cable)"
	@echo "  sim              run the self-checking RTL testbenches in xsim"
	@echo "  sw               build PS software from the .xsa: FSBL, apps, BOOT.bin"
	@echo "  sw-run           load bitstream + ps7_init + app (SW_APP, default shell) over JTAG"
	@echo "  clean-sw         delete the generated Vitis workspace and software output"
	@echo "  clean-project    delete the generated Vivado project"
	@echo "  clean            delete build/, tmp/ and Vivado litter (keeps the project)"
	@echo "  mrproper         clean + clean-project"
	@echo ""
	@echo "  docker-<target>  run <target> inside $(DOCKER_IMAGE)"
	@echo "                   e.g. make docker-project docker-build"
	@echo "  docker-shell     interactive shell in that image, repo mounted at $(MAKEFILE_PATH)"
	@echo ""
	@echo "sources $(RTL_FILELIST)"
	@echo "constraints $(CONSTRAINTS_DIR)"

rev:
	mkdir -p $(MAKEFILE_PATH)/tmp
	$(COMMON_SCRIPTS)/find-revision.sh > $(MAKEFILE_PATH)/tmp/revision.sv

#====================VIVADO TARGETS===============================
.PHONY: check-vivado

check-vivado:
	@test -x "$(VIVADO)" || { \
	  echo "make: VIVADO='$(VIVADO)' is not executable here."; \
	  echo "      Run 'make docker-$(firstword $(MAKECMDGOALS))' to use $(DOCKER_IMAGE),"; \
	  echo "      or set VIVADO in .env."; exit 1; }

# Vivado is told where to put its log/journal so it stops littering the tree.
VIVADO_RUN = mkdir -p $(TOOL_LOG_DIR) && cd $(TOOL_LOG_DIR) && $(VIVADO) -mode batch -notrace \
	-log $(TOOL_LOG_DIR)/vivado_$(1).log -journal $(TOOL_LOG_DIR)/vivado_$(1).jou -source

project: check-vivado rev
	$(call VIVADO_RUN,project) $(VENDOR_SCRIPTS)/create_project.tcl

update-sources: check-vivado
	$(call VIVADO_RUN,update) $(VENDOR_SCRIPTS)/update_sources.tcl

synth: check-vivado rev
	$(call VIVADO_RUN,update) $(VENDOR_SCRIPTS)/update_sources.tcl
	BUILD_STEP=synth $(call VIVADO_RUN,synth) $(VENDOR_SCRIPTS)/build.tcl

build: check-vivado rev
	$(call VIVADO_RUN,update) $(VENDOR_SCRIPTS)/update_sources.tcl
	BUILD_STEP=bitstream $(call VIVADO_RUN,build) $(VENDOR_SCRIPTS)/build.tcl

program: check-vivado
	$(call VIVADO_RUN,program) $(VENDOR_SCRIPTS)/program.tcl

clean-project:
	rm -rf $(PROJECT_DIR)

#====================SIMULATION (xsim)============================
.PHONY: sim

VIVADO_BIN := $(dir $(VIVADO))
SIM_DIR    := $(BUILD_PATH)/sim
# Testbench top -> sources (beyond the testbench itself).
SIM_TBS    := tb_axil_crc32
tb_axil_crc32_SRCS := $(MAKEFILE_PATH)/hdl/axil_crc32.sv

sim: check-vivado
	@set -e; mkdir -p $(SIM_DIR); cd $(SIM_DIR); \
	for tb in $(SIM_TBS); do \
	  case $$tb in tb_axil_crc32) srcs="$(tb_axil_crc32_SRCS)";; esac; \
	  $(VIVADO_BIN)xvlog -sv $$srcs $(MAKEFILE_PATH)/hdl/tb/$$tb.sv > $$tb.xvlog.log; \
	  $(VIVADO_BIN)xelab -debug off --timescale 1ns/1ps $$tb -s $$tb > $$tb.xelab.log; \
	  $(VIVADO_BIN)xsim $$tb -R | tee $$tb.xsim.log; \
	  grep -q "TB PASS" $$tb.xsim.log || { echo "make: $$tb failed"; exit 1; }; \
	done

#====================SOFTWARE TARGETS (Vitis)=====================
.PHONY: check-vitis sw sw-run clean-sw

check-vitis:
	@test -x "$(VITIS)" || { \
	  echo "make: VITIS='$(VITIS)' is not executable here."; \
	  echo "      Run 'make docker-$(firstword $(MAKECMDGOALS))' to use $(DOCKER_IMAGE),"; \
	  echo "      or set VITIS in .env."; exit 1; }

sw: check-vitis
	mkdir -p $(TOOL_LOG_DIR) && cd $(TOOL_LOG_DIR) && $(VITIS) -s $(SW_DIR)/scripts/build_sw.py

sw-run: check-vitis
	$(XSDB) $(SW_DIR)/scripts/run_jtag.tcl

clean-sw:
	rm -rf $(BUILD_PATH)/$(DEVICE)/sw

#====================DOCKER WRAPPERS==============================
.PHONY: docker-shell

docker-shell:
	$(DOCKER_RUN) -it $(DOCKER_IMAGE) bash -l

docker-%:
	$(DOCKER_RUN) $(DOCKER_IMAGE) make $*

#====================CLEANING TARGETS=============================
TOOL_BUILD_FILES := $(BUILD_PATH) $(MAKEFILE_PATH)/tmp $(MAKEFILE_PATH)/.Xil \
	$(MAKEFILE_PATH)/*.jou $(MAKEFILE_PATH)/*.log

.PHONY: clean mrproper
clean:
	rm -rf $(TOOL_BUILD_FILES)

mrproper: clean clean-project
