library IEEE;
   use IEEE.std_logic_1164.all;
   use IEEE.numeric_std.all;

entity syncE is
  port(
    rx_clk, reset : in std_logic;
    tx_clk, is_locked, ref_flag, holdover : out std_logic
  );
end syncE;

architecture SyncE of syncE is
begin
  pll : entity work.pll
    port map(
      clk_ref   => rx_clk,
      reset     => reset,
      clk_out   => tx_clk,
      is_locked => is_locked,
      ref_flag  => ref_flag,
      holdover  => holdover
    );
end SyncE;
