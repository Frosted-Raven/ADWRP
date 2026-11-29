-- Fast behavioral model of ringDCO for simulation
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use ieee.math_real.all;
architecture fast of ringDCO is
  signal code : real := 8.0;
begin
  process(ctrl_tog, reset) begin
    if reset = '0' then code <= 8.0;
    elsif ctrl_tog'event then
      code <= real(to_integer(CNT_int)) + real(to_integer(unsigned(CNT_frac))) / 2.0**cnt_input;
    end if;
  end process;
  process variable T : time; begin
    if reset = '0' then clk_out <= '0'; wait until reset = '1'; end if;
    T := integer(2.0 * real(stage_delay / 1 fs) * (real(2*select_delay + 3 + reg_margin) - code)) * 1 fs;
    clk_out <= '1'; wait for T/2;
    clk_out <= '0'; wait for T/2;
  end process;
end;
