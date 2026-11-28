library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity pll is
  generic(N : natural := 64);
  port(
     clk_ref, reset : in std_logic;
     clk_out : out std_logic
  );
end pll;

architecture SyncE of pll is
  signal dco_clk, cnt_tog, toggle : std_logic;
  signal pll_clk_out, pll_rst, error_valid : std_logic;
  signal time_diff : signed(17 downto 0);
  signal transfer_reg1, transfer_reg2, transfer_func_in, transfer_func_out : signed(17 downto 0);
  signal cnt_word : unsigned(19 downto 0);
  signal mult : signed(25 downto 0);
  signal fcw_s : signed(29 downto 0);
  signal CNT_word_in, CNT_word_reg : unsigned(19 downto 0);
  constant b_coef : signed(6 downto 0) := to_signed(-63, 7);
  constant g_coef : unsigned(6 downto 0) := to_unsigned(16, 7);
begin
  phase_detect : entity work.ddmtd
    generic map(N => N)
    port map(
      clk_ref     => clk_ref,
      dco_clk     => dco_clk,
      reset       => reset,
      time_diff   => time_diff,
      error_valid => error_valid,
      pll_clk_out => pll_clk_out,
      pll_rst_out => pll_rst
    );

  dco : entity work.ringDCO
    generic map(cnt_input => 16)
    port map(
      delay_adj => "00",
      CNT_int   => cnt_word(19 downto 16),
      CNT_frac  => std_logic_vector(cnt_word(15 downto 0)),
      ctrl_tog  => cnt_tog,
      reset     => reset,
      clk_out   => dco_clk
    );

-- L(z) function to filter time_diff to cnt_word
  transfer_func_in <= to_signed(131071, 18) when ((resize(transfer_reg1, 19)+time_diff) > 131071) else
                      to_signed(-131072,18) when ((resize(transfer_reg1, 19)+time_diff) <-131072) else
                      resize(time_diff + transfer_reg1, 18);

  process(pll_clk_out, pll_rst)
  begin
    if(pll_rst = '0') then
      transfer_reg1 <= (others=>'0');
      transfer_reg2 <= (others=>'0');
      CNT_word_reg  <= to_unsigned(458752, 20);
      toggle <= '0';
    elsif(rising_edge(pll_clk_out)) then
      if(error_valid = '1') then
         transfer_reg2 <= transfer_reg1;
         transfer_reg1 <= transfer_func_in;
         CNT_word_reg <= CNT_word_in;
         toggle <= not toggle;
      end if;
    end if;
  end process;

  transfer_func_out <= resize(shift_right((transfer_reg2 * b_coef), 6), 18) + resize(transfer_reg1, 18);

  mult <= transfer_func_out * signed('0' & g_coef);
  fcw_s <= shift_left(resize(mult, 30), 3) + to_signed(458752, 30);

  CNT_word_in <= (others=>'0') when (fcw_s < 0)    else
                 (others=>'1') when (fcw_s > 1048575) else
                 unsigned(fcw_s(19 downto 0));
  cnt_word <= CNT_word_reg;
  cnt_tog  <= toggle;
  clk_out <= dco_clk;

end SyncE;
