set top [lindex $quartus(args) 0]
set start [lindex $quartus(args) 1]
set corner [lindex $quartus(args) 2]

project_open $top -revision $top
create_timing_netlist
if {$corner ne ""} { set_operating_conditions $corner }
read_sdc
update_timing_netlist

proc dly {e kind} {
  set v [get_edge_info $e -max -delay -$kind]
  if {$v eq ""} { return 0 }
  return $v
}

set first [get_pins -nowarn $start]
if {[get_collection_size $first] == 0} { puts "NOSTART"; exit }
set queue {}
foreach_in_collection p $first { lappend queue $p }
array set seen {}
while {[llength $queue] > 0} {
  set n [lindex $queue 0]
  set queue [lrange $queue 1 end]
  if {[info exists seen($n)]} { continue }
  set seen($n) 1
  set nn [get_node_info -name $n]
  foreach e [get_node_info $n -fanout_edges] {
    set d [get_edge_info -dst $e]
    set dn [get_node_info -name $d]
    puts "EDGE $nn $dn [dly $e rr] [dly $e ff] [dly $e rf] [dly $e fr]"
    if {$dn ne $start && ![info exists seen($d)]} { lappend queue $d }
  }
}

delete_timing_netlist
project_close
