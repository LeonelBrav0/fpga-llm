#
# update_sources.tcl -- refresh the source and constraint lists of an existing
# Vivado project from the device filelist, without recreating it.
#
# Run through the top-level Makefile: `make update-sources`.
# See create_project.tcl for the environment contract.
#

set REPO_ROOT       $env(REPO_ROOT)
set PROJECT_NAME    $env(PROJECT_NAME)
set PROJECT_DIR     $env(PROJECT_DIR)
set RTL_FILELIST    $env(RTL_FILELIST)
set CONSTRAINTS_DIR $env(CONSTRAINTS_DIR)

source [file join $REPO_ROOT fpga common scripts filelist.tcl]

set project_path [file join $PROJECT_DIR ${PROJECT_NAME}.xpr]
if {![file exists $project_path]} {
    puts "ERROR: no project at $project_path -- run `make project` first."
    exit 1
}
open_project $project_path

add_files -quiet -fileset sources_1 [filelist::sources ${RTL_FILELIST} ${REPO_ROOT}]

set constraint_files [glob -nocomplain -type f -directory ${CONSTRAINTS_DIR} *.xdc]
if {[llength $constraint_files] != 0} {
    add_files -quiet -fileset constrs_1 $constraint_files
}

puts "INFO: Source list updated successfully."
close_project
