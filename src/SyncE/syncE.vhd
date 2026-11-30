library IEEE;
   use IEEE.std_logic_1164.all;
   use IEEE.numeric_std.all;

entity syncE is
  port(
    rx_clk, reset : in std_logic;
    phase_tgt : in signed(17 downto 0) := (others=>'0');
    phase_req : in std_logic := '0';
    tx_clk, is_locked, ref_flag, holdover, phase_ack : out std_logic
  );
end syncE;

architecture SyncE of syncE is
begin
  pll : entity work.pll
    port map(
      clk_ref   => rx_clk,
      reset     => reset,
      phase_tgt => phase_tgt,
      phase_req => phase_req,
      clk_out   => tx_clk,
      is_locked => is_locked,
      ref_flag  => ref_flag,
      holdover  => holdover,
      phase_ack => phase_ack
    );
end SyncE;
