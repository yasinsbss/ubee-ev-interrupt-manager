# Run in Vivado Tcl Console. Creates a separate, catalog-IP-free HW3 project.
set hw3_root [file normalize [file join [file dirname [info script]] ..]]
if {![info exists hw3_mode] || $hw3_mode ni {smoke full frontend faults}} {error "Choose smoke, full, frontend or faults"}
set hw3_part xc7a100tcsg324-1
set hw3_project [file join $hw3_root vivado_hw3 hw3_interrupts.xpr]
set hw3_current [current_project -quiet]
if {$hw3_current ne ""} {
  set hw3_part [get_property PART $hw3_current]
  catch {close_sim -force}
  close_project
}
file mkdir [file join $hw3_root evidence]
set hw3_status [file join $hw3_root evidence ${hw3_mode}_status.txt]
if {[file exists $hw3_status]} {file delete $hw3_status}
set hw3_f [open [file join $hw3_root RTL_files sim_1 hw3_paths.svh] w]
puts $hw3_f "`define HW3_SMOKE [expr {$hw3_mode eq {smoke} ? 1 : 0}]"
foreach {hw3_macro hw3_path} [list HW3_IMEM [file join $hw3_root compiled_assembly_files imem.hex] HW3_DMEM [file join $hw3_root compiled_assembly_files dmem.hex] HW3_STATUS $hw3_status HW3_CSV [file join $hw3_root evidence ${hw3_mode}_events.csv] HW3_UART [file join $hw3_root evidence ${hw3_mode}_uart.txt]] {
  puts $hw3_f "`define $hw3_macro \"[string map {\\ /} $hw3_path]\""
}
close $hw3_f
if {[file exists $hw3_project]} {
  open_project $hw3_project
} else {
  create_project hw3_interrupts [file dirname $hw3_project] -part $hw3_part
  set_property target_language Verilog [current_project]
  add_files -norecurse [glob [file join $hw3_root IP uBee_soc src *.sv]]
  add_files -norecurse [glob [file join $hw3_root RTL_files sources_1 *.sv]]
  add_files -fileset sim_1 -norecurse [glob [file join $hw3_root RTL_files sim_1 tb_hw3_*.sv]]
}
set hw3_inc [list [file join $hw3_root IP uBee_soc src] [file join $hw3_root RTL_files sim_1]]
set_property include_dirs $hw3_inc [get_filesets sources_1]
set_property include_dirs $hw3_inc [get_filesets sim_1]
set_property top ev_interrupt_system [get_filesets sources_1]
set hw3_top [expr {$hw3_mode eq {frontend} ? {tb_hw3_frontend} : {tb_hw3_interrupts}}]
if {$hw3_mode eq {faults}} {set hw3_top tb_hw3_faults}
set_property top $hw3_top [get_filesets sim_1]
set_property xsim.simulate.runtime {0ns} [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
catch {reset_simulation}
launch_simulation
if {$hw3_mode eq {frontend}} {
  add_wave /tb_hw3_frontend/clk /tb_hw3_frontend/sensors /tb_hw3_frontend/pending /tb_hw3_frontend/irq /tb_hw3_frontend/overflow
} elseif {$hw3_mode eq {faults}} {
  add_wave /tb_hw3_faults/clk /tb_hw3_faults/sensors /tb_hw3_faults/pending /tb_hw3_faults/stop_request /tb_hw3_faults/ack_count
} else {
  add_wave /tb_hw3_interrupts/clk /tb_hw3_interrupts/rst_n /tb_hw3_interrupts/sensors /tb_hw3_interrupts/irqs /tb_hw3_interrupts/pending /tb_hw3_interrupts/tx /tb_hw3_interrupts/stop_request /tb_hw3_interrupts/isolate /tb_hw3_interrupts/reverse_window /tb_hw3_interrupts/pc /tb_hw3_interrupts/mcause
}
run all
save_wave_config [file join $hw3_root evidence ${hw3_mode}_waves.wcfg]
if {![file exists $hw3_status]} {error "No status file: inspect compilation and simulation logs"}
set hw3_f [open $hw3_status r]
set hw3_result [read $hw3_f]
close $hw3_f
puts "HW3_RESULT $hw3_mode: $hw3_result"
puts "Evidence directory: [file join $hw3_root evidence]"
if {![string match "PASS*" $hw3_result]} {error "HW3 test failed; send status and Tcl Console output"}
