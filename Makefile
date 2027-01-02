MAKEFILE_PATH := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
# Local tool paths (optional; see .env.example). Anything set there or on the
# command line overrides the defaults below.
-include $(MAKEFILE_PATH)/.env
export

TOP_MODULE    := board_dependent_top
REPO_ROOT     := $(MAKEFILE_PATH)

#====================TARGET DEVICE================================
#
# Two boards, selected with DEVICE (command line or .env):
#
#   DEVICE=zynq7020     Puzhi PZ7020-StarLite, xc7z020clg400-2
#                       -> Vivado + Vitis (fpga/Xilinx/xilinx.mk)      [default]
#   DEVICE=tangnano20k  Sipeed Tang Nano 20K, GW2AR-LV18QN88C8/I7, NEORV32 SoC
#                       -> GHDL/yosys, nextpnr-himbaechel, gowin_pack
#                          (fpga/Gowin/gowin.mk)
#
# Each vendor makefile defines the same target names (help, synth, build,
# program, sim, sw, clean-sw, clean-project) plus DOCKER_IMAGE/DOCKER_RUN for
# the docker-<target> wrappers below.
#
DEVICE  ?= zynq7020
DEVICES := zynq7020 tangnano20k

COMMON_SCRIPTS  := $(MAKEFILE_PATH)/fpga/common/scripts

BUILD_PATH      ?= $(MAKEFILE_PATH)/build
TOOL_LOG_DIR    := $(BUILD_PATH)/$(DEVICE)/log
REPORT_DIR      := $(BUILD_PATH)/$(DEVICE)/reports
EXPORT_DIR      := $(BUILD_PATH)/$(DEVICE)/export

ifeq ($(DEVICE),zynq7020)
include $(MAKEFILE_PATH)/fpga/Xilinx/xilinx.mk
else ifeq ($(DEVICE),tangnano20k)
include $(MAKEFILE_PATH)/fpga/Gowin/gowin.mk
else
$(error DEVICE='$(DEVICE)' is not one of: $(DEVICES))
endif

.DEFAULT_GOAL := help

#====================COMMON TARGETS===============================
.PHONY: rev

rev:
	mkdir -p $(MAKEFILE_PATH)/tmp
	$(COMMON_SCRIPTS)/find-revision.sh > $(MAKEFILE_PATH)/tmp/revision.sv

#====================DOCKER WRAPPERS==============================
.PHONY: docker-shell

docker-shell:
	$(DOCKER_RUN) -it $(DOCKER_IMAGE) bash -l

docker-%:
	$(DOCKER_RUN) $(DOCKER_IMAGE) make DEVICE=$(DEVICE) $*

#====================CLEANING TARGETS=============================
TOOL_BUILD_FILES := $(BUILD_PATH) $(MAKEFILE_PATH)/tmp $(MAKEFILE_PATH)/.Xil \
	$(MAKEFILE_PATH)/*.jou $(MAKEFILE_PATH)/*.log

.PHONY: clean mrproper
clean:
	rm -rf $(TOOL_BUILD_FILES)

mrproper: clean clean-project
