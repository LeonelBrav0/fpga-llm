# NEORV32 shell for the Tang Nano 20K.
#
# Normally run by the top-level `make DEVICE=tangnano20k sw`, which passes
# SW_OUT and puts the xPack toolchain on PATH. Uses the NEORV32 software
# framework (third_party/neorv32/sw/common/common.mk); every output goes to
# SW_OUT so the submodule stays clean.
#
#   make image   shell.elf + neorv32_imem_image.vhd (IMEM ROM, used by synthesis)
#   make exe     neorv32_exe.bin (for the NEORV32 UART bootloader, if used)
#   make asm     shell.asm listing

APP_DIR      := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))
REPO_ROOT    ?= $(abspath $(APP_DIR)/../../../..)
NEORV32_HOME ?= $(REPO_ROOT)/third_party/neorv32
SW_OUT       ?= $(REPO_ROOT)/build/tangnano20k/sw/shell

APP_SRC := $(wildcard $(APP_DIR)/src/*.c)
APP_INC := -I $(APP_DIR)/src

# Must match neorv32_tangnano20k.vhd (ISA) and board_dependent_top.sv (sizes).
MARCH  := rv32imc_zicsr_zifencei
MABI   := ilp32
EFFORT := -Os
USER_FLAGS += -Wl,--defsym,__neorv32_rom_size=32k
USER_FLAGS += -Wl,--defsym,__neorv32_ram_size=16k

BUILD_DIR := $(SW_OUT)/obj
APP_ELF   := $(SW_OUT)/shell.elf
APP_FLT   := $(SW_OUT)/shell.flat.bin
APP_ASM   := $(SW_OUT)/shell.asm
APP_EXE   := $(SW_OUT)/neorv32_exe.bin
APP_VHD   := $(SW_OUT)/neorv32_imem_image.vhd
APP_BIN   := $(SW_OUT)/neorv32_raw_exe.bin
APP_HEX   := $(SW_OUT)/neorv32_raw_exe.hex
APP_COE   := $(SW_OUT)/neorv32_raw_exe.coe
APP_MEM   := $(SW_OUT)/neorv32_raw_exe.mem
APP_MIF   := $(SW_OUT)/neorv32_raw_exe.mif

# common.mk builds its image generator inside NEORV32_HOME; keep it out of the
# submodule. `override` wins over the plain assignment in common.mk.
override IMAGE_GEN = $(SW_OUT)/../image_gen

include $(NEORV32_HOME)/sw/common/common.mk

# Output directory must exist before the image generator and the linker run.
$(IMAGE_GEN) $(APP_ELF): | $(BUILD_DIR)
