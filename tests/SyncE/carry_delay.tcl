set taps [lindex $quartus(args) 0]

project_open carryProbe -revision carryProbe
create_timing_netlist
read_sdc
update_timing_netlist

proc arrival {paths} {
  set t "none"
  foreach_in_collection p $paths { set t [format "%.4f" [get_path_info $p -arrival_time]] }
  return $t
}

for {set i 0} {$i < $taps} {incr i} {
  set direct [arrival [get_timing_paths -from [get_registers {start_r}] -to [get_registers "tap_q\[$i\]"] -setup -npaths 1]]
  set via [arrival [get_timing_paths -from [get_registers {start_r}] -through [get_nets "sum\[$i\]"] -to [get_registers {mux_q}] -setup -npaths 1]]
  puts "TAP $i $direct $via"
}

delete_timing_netlist
project_close
