set REPO_ROOT       $env(REPO_ROOT)
set PROJECT_NAME    $env(PROJECT_NAME)
set PROJECT_DIR     $env(PROJECT_DIR)
set PART            $env(PART)
set RTL_FILELIST    $env(RTL_FILELIST)
set CONSTRAINTS_DIR $env(CONSTRAINTS_DIR)
set XCI_FILES       $env(XCI_FILES)
set TOP_MODULE      $env(TOP_MODULE)

source [file join $REPO_ROOT fpga common scripts filelist.tcl]

if {[file exists [file join $PROJECT_DIR ${PROJECT_NAME}.xpr]]} {
    puts "ERROR: ${PROJECT_DIR}/${PROJECT_NAME}.xpr already exists."
    puts "       Use `make update-sources` to refresh it, or `make clean-project`"
    puts "       to delete it and start over."
    exit 1
}

create_project ${PROJECT_NAME} ${PROJECT_DIR} -part ${PART}

set_property "default_lib"        "xil_defaultlib" [current_project]
set_property "simulator_language" "Mixed"          [current_project]
set_property "target_language"    "Verilog"        [current_project]

if {[string equal [get_filesets -quiet sources_1] ""]} {
    create_fileset -srcset sources_1
}
if {[string equal [get_filesets -quiet constrs_1] ""]} {
    create_fileset -constrset constrs_1
}

# HDL sources come from the filelist, constraints from this device's
# constraints directory.
add_files -fileset sources_1 [filelist::sources ${RTL_FILELIST} ${REPO_ROOT}]
set_property top ${TOP_MODULE} [get_filesets sources_1]

set constraint_files [lsort [glob -nocomplain -type f -directory ${CONSTRAINTS_DIR} *.xdc]]
if {[llength $constraint_files] == 0} {
    puts "ERROR: no *.xdc found in ${CONSTRAINTS_DIR}"
    exit 1
}
add_files -fileset constrs_1 $constraint_files
# Unlike idp4-firmware, the XDCs are left enabled for synthesis: the design is
# small and timing-driven synthesis needs the clock definition.

foreach xci ${XCI_FILES} {
    import_ip $xci
}
if {[llength [get_ips -quiet]] != 0} {
    generate_target all [get_ips]
}

# Zynq processing system: block design `zynq_ps` holding only the PS7 IP,
# configured for the board and instantiated by hand in board_dependent_top.sv.
# Created after the XCI import so that the generate_target above only sees
# stand-alone IP.
source [file join $REPO_ROOT fpga Xilinx scripts create_ps7_ip.tcl]

puts "INFO: created ${PROJECT_DIR}/${PROJECT_NAME}.xpr"
puts "INFO: END of [info script]"
