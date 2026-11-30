create_clock -name clk_ref    -period 8.000 [get_ports {rx_clk}]
create_clock -name helper_clk -period 8.125 [get_nets {pll|phase_detect|helper_pll|dco|dco_out}]
create_clock -name helper_dsm -period 8.125 [get_nets {pll|phase_detect|helper_pll|dco|dsm_clk}]
create_clock -name main_clk   -period 8.000 [get_nets {pll|dco|dco_out}]
create_clock -name main_dsm   -period 8.000 [get_nets {pll|dco|dsm_clk}]

set_clock_groups -asynchronous \
  -group {clk_ref} \
  -group {helper_clk} \
  -group {helper_dsm} \
  -group {main_clk} \
  -group {main_dsm}

set_false_path -from [get_ports {reset}]

set_net_delay -max 2.000 -from [get_registers {pll|freq_count|gray[*] pll|freq_count|bin_cnt[*]}] -to [get_registers {pll|freq_count|gray_s1[*]}]

derive_clock_uncertainty
