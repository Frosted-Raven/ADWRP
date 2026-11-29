set select_delay [lindex $quartus(args) 0]
set fix_len [lindex $quartus(args) 1]
set rings [lrange $quartus(args) 2 end]

project_open syncE -revision syncE
create_timing_netlist
read_sdc
update_timing_netlist

proc emax {e} {
  set a [get_edge_info $e -max -delay -rr]
  set b [get_edge_info $e -max -delay -ff]
  if {$a eq ""} { set a 0 }
  if {$b eq ""} { set b 0 }
  return [expr {max($a,$b)}]
}

proc hop {src dst} {
  set sp [get_pins -nowarn "$src|combout"]
  if {[get_collection_size $sp] == 0} { return "none" }
  foreach_in_collection s $sp {
    foreach e [get_node_info $s -fanout_edges] {
      set d [get_edge_info -dst $e]
      set dn [get_node_info -name $d]
      if {[string first "$dst|" $dn] == 0 && [string first "combout" $dn] < 0} {
        set ic [emax $e]
        foreach e2 [get_node_info $d -fanout_edges] {
          set d2 [get_edge_info -dst $e2]
          if {[get_node_info -name $d2] eq "$dst|combout"} {
            return [format "%.4f" [expr {$ic + [emax $e2]}]]
          }
        }
      }
    }
  }
  return "none"
}

foreach r $rings {
  set out "RING $r"
  for {set i 0} {$i < $select_delay - 1} {incr i} { append out " t$i=[hop $r|tap\[$i\] $r|tap\[[expr $i+1]\]]" }
  append out " tf=[hop $r|tap\[[expr $select_delay - 1]\] $r|f_tap\[0\]]"
  for {set i 0} {$i < $fix_len - 1} {incr i} { append out " f$i=[hop $r|f_tap\[$i\] $r|f_tap\[[expr $i+1]\]]" }
  append out " fl=[hop $r|f_tap\[[expr $fix_len - 1]\] $r|lpback]"
  append out " la=[hop $r|lpback $r|adjust]"
  for {set k 1} {$k < $select_delay} {incr k} { append out " a$k=[hop $r|adjust $r|tap\[$k\]]" }
  puts $out
}

delete_timing_netlist
project_close
