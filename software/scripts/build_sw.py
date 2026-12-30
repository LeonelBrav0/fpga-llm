#
# build_sw.py -- build the Zynq-7000 PS software for the PZ7020-StarLite.
#
# Run through the top-level Makefile: `make sw` (or `make docker-sw`), which
# executes `vitis -s software/scripts/build_sw.py` with the environment below.
#
# Inputs (environment):
#   XSA_FILE      hardware handoff written by `make build`
#   SW_WORKSPACE  Vitis workspace (generated, under build/)
#   SW_DIR        this software/ directory (application sources)
#   SW_EXPORT     where fsbl.elf, the application .elf and BOOT.bin are copied
#   BITSTREAM     PL bitstream to put into BOOT.bin
#   BOOTGEN       bootgen executable
#
# Output: a platform component (standalone BSP on ps7_cortexa9_0 + the
# zynq_fsbl boot component), one application component per directory in
# software/apps/, and a BOOT.bin (FSBL + bitstream + first application) for
# SD-card or QSPI boot.
#
import glob
import os
import shutil
import subprocess
import sys

import vitis


def env(name):
    value = os.environ.get(name)
    if not value:
        sys.exit(f"build_sw.py: environment variable {name} is not set "
                 "(run through `make sw`)")
    return value


XSA_FILE = env("XSA_FILE")
SW_WORKSPACE = env("SW_WORKSPACE")
SW_DIR = env("SW_DIR")
SW_EXPORT = env("SW_EXPORT")
BITSTREAM = env("BITSTREAM")
BOOTGEN = env("BOOTGEN")

PLATFORM = "pz7020_platform"
DOMAIN = "standalone_a9_0"
CPU = "ps7_cortexa9_0"
# First entry is the one that goes into BOOT.bin.
APPS = ["shell"]

if not os.path.isfile(XSA_FILE):
    sys.exit(f"build_sw.py: no hardware handoff at {XSA_FILE} -- "
             "run `make build` first")

# The workspace is fully generated from the XSA and software/apps, so it is
# rebuilt from scratch every time.
if os.path.isdir(SW_WORKSPACE):
    shutil.rmtree(SW_WORKSPACE)
os.makedirs(SW_WORKSPACE)
if os.path.isdir(SW_EXPORT):
    shutil.rmtree(SW_EXPORT)
os.makedirs(SW_EXPORT)

client = vitis.create_client()
try:
    client.set_workspace(path=SW_WORKSPACE)

    # Platform: standalone BSP for CPU0 plus the zynq_fsbl boot component,
    # both generated from the PS7 configuration in the XSA (ps7_init).
    platform = client.create_platform_component(
        name=PLATFORM,
        hw_design=XSA_FILE,
        os="standalone",
        cpu=CPU,
        domain_name=DOMAIN,
    )
    platform.build()
    platform_xpfm = client.find_platform_in_repos(PLATFORM)

    elfs = {}
    for app in APPS:
        src_dir = os.path.join(SW_DIR, "apps", app, "src")
        sources = sorted(f for f in os.listdir(src_dir)
                         if os.path.isfile(os.path.join(src_dir, f)))
        comp = client.create_app_component(name=app, platform=platform_xpfm,
                                           domain=DOMAIN)
        comp.import_files(from_loc=src_dir, files=sources, dest_dir_in_cmp="src")
        comp.build()
        found = glob.glob(os.path.join(SW_WORKSPACE, app, "build", f"{app}.elf"))
        if not found:
            sys.exit(f"build_sw.py: {app}.elf not found after build")
        elfs[app] = found[0]
        shutil.copy(found[0], SW_EXPORT)
finally:
    vitis.dispose()

# FSBL built as part of the platform.
fsbl = sorted(glob.glob(os.path.join(SW_WORKSPACE, PLATFORM, "**", "fsbl.elf"),
                        recursive=True))
if not fsbl:
    sys.exit("build_sw.py: fsbl.elf not found in the platform build")
shutil.copy(fsbl[0], SW_EXPORT)

# ps7_init.tcl for JTAG runs (software/scripts/run_jtag.tcl).
ps7_init = sorted(glob.glob(os.path.join(SW_WORKSPACE, PLATFORM, "**", "ps7_init.tcl"),
                            recursive=True))
if ps7_init:
    shutil.copy(ps7_init[0], SW_EXPORT)

# BOOT.bin: FSBL -> PL bitstream -> application.
bif = os.path.join(SW_EXPORT, "boot.bif")
with open(bif, "w") as f:
    f.write("the_ROM_image:\n{\n")
    f.write(f"  [bootloader] {os.path.join(SW_EXPORT, 'fsbl.elf')}\n")
    f.write(f"  {BITSTREAM}\n")
    f.write(f"  {os.path.join(SW_EXPORT, APPS[0] + '.elf')}\n")
    f.write("}\n")
subprocess.run([BOOTGEN, "-arch", "zynq", "-image", bif,
                "-o", os.path.join(SW_EXPORT, "BOOT.bin"), "-w", "on"],
               check=True)

print(f"INFO: software in {SW_EXPORT}")
