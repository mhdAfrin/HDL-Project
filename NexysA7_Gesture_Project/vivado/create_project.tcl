# Run from the Vivado Tcl console:  source <path>/vivado/create_project.tcl
set PROJECT_NAME "NexysA7_Gesture_Project"
set PART "xc7a100tcsg324-1"   ;# Nexys A7-100T. Check your board's FPGA marking.
set ROOT [file normalize [file join [file dirname [info script]] ..]]
set PROJDIR [file join $ROOT "vivado_project"]
create_project $PROJECT_NAME $PROJDIR -part $PART -force
add_files [glob [file join $ROOT "vivado" "src" "*.v"]]
add_files -fileset constrs_1 [file join $ROOT "vivado" "constraints" "nexys_a7.xdc"]
add_files -fileset sim_1 [glob [file join $ROOT "vivado" "sim" "tb_*.v"]]
set_property top top_module [get_filesets sources_1]
set_property top tb_sensor_uart [get_filesets sim_1]
update_compile_order -fileset sources_1
puts "Project created. Run behavioural simulation first (tb_spi_byte_master, tb_sensor_uart)."
