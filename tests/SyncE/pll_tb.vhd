-- Main PLL testbench
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity pll_tb is
  generic(
    N : natural := 64;
    Tref_ps : natural
    := 8000);
end;

architecture t of pll_tb is
  signal ref, o, rst : std_logic := '0';
begin
  dut: entity work.pll
    generic map(N=>N)
    port map(
      clk_ref=>ref,
      reset=>rst,
      clk_out=>o);

  rst <= '1' after 20 ns;
  ref <= not ref after (Tref_ps/2) * 1 ps;
  process variable t0 : time; begin
    wait until rst = '1';
    for k in 1 to 20 loop
      wait for 25 us;
      wait until rising_edge(o); t0 := now;
      for j in 1 to N loop wait until rising_edge(o); end loop;
      report "t=" & integer'image(k*25) & "us  word=" & integer'image(to_integer(<<signal dut.cnt_word : unsigned(19 downto 0)>>))
        & "  period_fs=" & integer'image((now-t0)/1 fs / N) & "  target_fs=" & integer'image(Tref_ps*1000)
        & "  diff=" & integer'image(to_integer(<<signal dut.time_diff : signed(17 downto 0)>>));
    end loop;
    std.env.finish;
  end process;
end;
