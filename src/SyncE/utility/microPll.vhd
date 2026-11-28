library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity microPll is
   port (
    clk_ref, reset : in  std_logic;
    clk_out : out std_logic
   );
end microPll;

architecture SyncE of microPll is
  constant N : natural := 64;
  signal dco_clk, div_clk, cnt_tog : std_logic;
  signal cnt_word : unsigned(10 downto 0);
  signal div_cnt : natural range 0 to N-1 := 0;
begin

  process(dco_clk, reset)
  begin
    if (reset = '0') then
      div_cnt <= 0;
      div_clk <= '0';
    elsif (rising_edge(dco_clk)) then
      if (div_cnt = (N-1)) then
        div_cnt <= 0;
      else
        div_cnt <= div_cnt + 1;
      end if;

      if (div_cnt < N/2) then
        div_clk <= '1';
      else
        div_clk <= '0';
      end if;
    end if;
  end process;

  micro_pfd : entity work.pfd
    port map(
      clk_ref  => clk_ref,
      clk_div  => div_clk,
      clk_dco  => dco_clk,
      reset    => reset,
      b_coef   => to_signed(0,7),
      g_coef   => to_unsigned(16,7),
      CNT_word => cnt_word,
      CNT_tog  => cnt_tog
    );

  dco : entity work.ringDCO
    generic map(cnt_input => 7)
    port map(
      delay_adj => "00",
      CNT_int   => cnt_word(10 downto 7),
      CNT_frac  => std_logic_vector(cnt_word(6 downto 0)),
      ctrl_tog  => cnt_tog,
      reset     => reset,
      clk_out   => dco_clk
    );

  clk_out <= dco_clk;
end SyncE;
