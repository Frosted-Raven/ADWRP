create_clock -name clk_ref    -period 3.200 [get_ports {clk_ref}]
create_clock -name helper_clk -period 3.250 [get_nets {phase_detect|helper_pll|dco|dco_out}]
create_clock -name helper_dsm -period 3.250 [get_nets {phase_detect|helper_pll|dco|dsm_clk}]
create_clock -name main_clk   -period 3.200 [get_nets {dco|dco_out}]
create_clock -name main_dsm   -period 3.200 [get_nets {dco|dsm_clk}]

set_clock_groups -asynchronous \
  -group {clk_ref} \
  -group {helper_clk} \
  -group {helper_dsm} \
  -group {main_clk} \
  -group {main_dsm}

set_false_path -from [get_ports {reset}]

derive_clock_uncertainty
