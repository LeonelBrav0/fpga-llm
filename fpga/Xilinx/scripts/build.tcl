set script_dir [file normalize [file dirname [info script]]]

set PROJECT_NAME $env(PROJECT_NAME)
set PROJECT_DIR  $env(PROJECT_DIR)
set REPORT_DIR   $env(REPORT_DIR)
set EXPORT_DIR   $env(EXPORT_DIR)
set BUILD_STEP   bitstream
if {[info exists env(BUILD_STEP)]} { set BUILD_STEP $env(BUILD_STEP) }

set PROJECT_PATH         [file join $PROJECT_DIR ${PROJECT_NAME}.xpr]
set PRE_COMPILE_TCL_PATH  "${script_dir}/pre_compile_script.tcl"
set POST_COMPILE_TCL_PATH "${script_dir}/post_compile_script.tcl"
set RUN_DIR              [file join $PROJECT_DIR ${PROJECT_NAME}.runs]

set NUM_JOBS       8
set RUN_SYNTH_NAME "synth_1"
set RUN_IMPL_NAME  "impl_1"

#------------------------------------------------------------------------------
# SETUP
#------------------------------------------------------------------------------
if {![file exists ${PROJECT_PATH}]} {
    puts "ERROR: no project at ${PROJECT_PATH} -- run `make project` first."
    exit 1
}
open_project ${PROJECT_PATH}
source ${PRE_COMPILE_TCL_PATH}
file mkdir ${REPORT_DIR}

reset_run ${RUN_SYNTH_NAME}

#------------------------------------------------------------------------------
# SYNTHESIS
#------------------------------------------------------------------------------
launch_runs ${RUN_SYNTH_NAME} -jobs ${NUM_JOBS}
wait_on_run ${RUN_SYNTH_NAME}
if {[get_property PROGRESS [get_runs ${RUN_SYNTH_NAME}]] != "100%"} {
    puts "ERROR: synthesis failed -- see ${RUN_DIR}/${RUN_SYNTH_NAME}"
    exit 1
}

open_run ${RUN_SYNTH_NAME}
report_utilization    -file [file join ${REPORT_DIR} synth_utilization.rpt]
report_timing_summary -file [file join ${REPORT_DIR} synth_timing_summary.rpt]
close_design

if {${BUILD_STEP} eq "synth"} {
    puts "INFO: synthesis done, reports in ${REPORT_DIR}"
    close_project
    exit 0
}

#------------------------------------------------------------------------------
# IMPLEMENTATION + BITSTREAM
#------------------------------------------------------------------------------
launch_runs ${RUN_IMPL_NAME} -to_step write_bitstream -jobs ${NUM_JOBS}
wait_on_run ${RUN_IMPL_NAME}
if {[get_property PROGRESS [get_runs ${RUN_IMPL_NAME}]] != "100%"} {
    puts "ERROR: implementation failed -- see ${RUN_DIR}/${RUN_IMPL_NAME}"
    exit 1
}

open_run ${RUN_IMPL_NAME}
report_utilization    -file [file join ${REPORT_DIR} impl_utilization.rpt]
report_timing_summary -file [file join ${REPORT_DIR} impl_timing_summary.rpt]
report_io             -file [file join ${REPORT_DIR} impl_io.rpt]
report_drc            -file [file join ${REPORT_DIR} impl_drc.rpt]

# Fail loudly on a timing violation rather than shipping a bad bitstream.
set wns [get_property SLACK [get_timing_paths -max_paths 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -hold]]
puts "INFO: WNS = ${wns} ns, WHS = ${whs} ns"
close_design

file mkdir ${EXPORT_DIR}
set bit_file [lindex [glob -nocomplain [file join ${RUN_DIR} ${RUN_IMPL_NAME} *.bit]] 0]
if {$bit_file eq ""} {
    puts "ERROR: no bitstream found in ${RUN_DIR}/${RUN_IMPL_NAME}"
    exit 1
}
file copy -force $bit_file [file join ${EXPORT_DIR} ${PROJECT_NAME}.bit]

# Hardware handoff for the software flow (software/): PS7 configuration
# (ps7_init), address map and bitstream in one .xsa.
write_hw_platform -fixed -include_bit -force \
    -file [file join ${EXPORT_DIR} ${PROJECT_NAME}.xsa]

source ${POST_COMPILE_TCL_PATH}

if {$wns ne "" && $wns < 0} {
    puts "ERROR: setup timing not met (WNS = ${wns} ns)"
    exit 1
}
if {$whs ne "" && $whs < 0} {
    puts "ERROR: hold timing not met (WHS = ${whs} ns)"
    exit 1
}

puts "INFO: bitstream in ${EXPORT_DIR}/${PROJECT_NAME}.bit"
close_project
