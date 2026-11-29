library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity microPll is
   generic(
     N           : natural := 64;
     b_coef      : integer := -56;
     g_coef      : natural := 64;
     g_shift     : natural := 4;
     stage_delay : time    := 125 ps
   );
   port (
    clk_ref, reset, ref_lost : in  std_logic;
    clk_out, lock_flg : out std_logic;
    seed_data : out unsigned(10 downto 0)
   );
end microPll;

architecture SyncE of microPll is
  signal dco_clk, div_clk, cnt_tog, ref_div : std_logic;
  signal dco_rst, ref_rst, is_locked, ref_pulse : std_logic;
  signal cnt_word : unsigned(10 downto 0);
  signal div_cnt : natural range 0 to N-1 := 0;
  signal ref_cnt : natural range 0 to N   := 0;
begin

  dco_reset : entity work.resetSync
    port map(
      clk       => dco_clk,
      reset     => reset,
      reset_out => dco_rst
    );

  ref_reset : entity work.resetSync
    port map(
      clk       => clk_ref,
      reset     => reset,
      reset_out => ref_rst
    );

  process(dco_clk, dco_rst)
  begin
    if (dco_rst = '0') then
      div_cnt <= 0;
      div_clk <= '0';

    elsif (rising_edge(dco_clk)) then
      if ((ref_lost = '1') and (is_locked = '1') and (ref_pulse = '1')) then
        div_cnt <= 0;
      elsif (div_cnt = (N-1)) then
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

  process(clk_ref, ref_rst)
  begin
    if (ref_rst = '0') then
      ref_cnt <= 0;
      ref_div <= '0';

    elsif(rising_edge(clk_ref)) then
      if(ref_cnt = N) then
        ref_cnt <= 0;
      else
        ref_cnt <= ref_cnt + 1;
      end if;

      if(ref_cnt < (N+1)/2) then
        ref_div <= '1';
      else
        ref_div <= '0';
      end if;

    end if;
  end process;


  micro_pfd : entity work.pfd
    generic map(g_shift => g_shift)
    port map(
      clk_ref  => ref_div,
      clk_div  => div_clk,
      clk_dco  => dco_clk,
      reset    => dco_rst,
      ref_lost => ref_lost,
      b_coef   => to_signed(b_coef,7),
      g_coef   => to_unsigned(g_coef,7),
      CNT_word => cnt_word,
      CNT_tog  => cnt_tog,
      lock_flg => is_locked,
      ref_pulse=> ref_pulse
    );

  dco : entity work.ringDCO
    generic map(
      cnt_input   => 7,
      stage_delay => stage_delay
    )
    port map(
      delay_adj => "00",
      CNT_int   => cnt_word(10 downto 7),
      CNT_frac  => std_logic_vector(cnt_word(6 downto 0)),
      ctrl_tog  => cnt_tog,
      reset     => reset,
      clk_out   => dco_clk
    );

  lock_flg <= is_locked;
  clk_out <= dco_clk;
  seed_data <= cnt_word;
end SyncE;
