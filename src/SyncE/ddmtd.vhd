library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity ddmtd is
  generic(
    N            : natural := 64;
    helper_b     : integer := -56;
    helper_g     : natural := 64;
    helper_shift : natural := 4;
    stage_delay  : time    := 575 ps;
    max_cycles   : natural := 1;
    good_beats   : natural := 16
  );
  port(
    clk_ref, dco_clk, reset, cyc_clr : in std_logic;
    error_valid, pll_clk_out, pll_rst_out, lock_flg, ref_flag : out std_logic;
    time_diff : out signed(17 downto 0);
    seed_data : out unsigned(10 downto 0)
  );
end ddmtd;

architecture SyncE of ddmtd is
  signal reg1, reg2, pll_clk   : std_logic;
  signal pll_rst, valid, d1    : std_logic;
  signal reg1s, reg2s          : std_logic;
  signal degreg1, degreg2, d2  : std_logic;
  signal is_locked, lost_ref   : std_logic;
  signal phase, phase_prv, step: signed(17 downto 0);
  signal phase_r, diff_now, diff_reg : signed(17 downto 0);
  signal valid_d, valid_dd     : std_logic;
  signal deglitch1, deglitch2  : integer range (-N/16) to (N/16);
  signal tag_count, tag1, tag2 : unsigned(14 downto 0);
  signal ref_checker           : integer range 0 to good_beats;
  signal beat_cnt              : integer range 0 to 2*N;
  signal diff_raw              : integer;
  signal cycles, cycles_in     : integer range -max_cycles to max_cycles;
begin

  helper_pll : entity work.microPll
    generic map(
      N           => N,
      b_coef      => helper_b,
      g_coef      => helper_g,
      g_shift     => helper_shift,
      stage_delay => stage_delay
    )
    port map(
      clk_ref  => clk_ref,
      reset    => reset,
      ref_lost => lost_ref,
      clk_out  => pll_clk,
      lock_flg => is_locked,
      seed_data=> seed_data
    );

  pll_reset : entity work.resetSync
    port map(
      clk       => pll_clk,
      reset     => reset,
      reset_out => pll_rst
    );

  process(pll_clk, pll_rst)
  begin
    if(pll_rst = '0') then
      reg1 <= '0';
      reg2 <= '0';
      reg1s <= '0';
      reg2s <= '0';
      deglitch1 <= 0;
      deglitch2 <= 0;
      tag_count <= (others=>'0');
      tag1 <= (others=>'0');
      tag2 <= (others=>'0');
      degreg1 <= '0';
      degreg2 <= '0';
      d1 <= '0';
      d2 <= '0';
      valid <= '0';
      valid_d <= '0';
      valid_dd <= '0';
      phase_r <= (others=>'0');
      diff_reg <= (others=>'0');
      phase_prv <= (others=>'0');
      cycles <= 0;
      lost_ref <= '1';
      ref_checker <= 0;
      beat_cnt <= 0;
    elsif(rising_edge(pll_clk)) then
      reg1 <= clk_ref;
      reg2 <= dco_clk;

      reg1s <= reg1;
      reg2s <= reg2;

      if(tag_count = N-1) then
        tag_count <= (others=>'0');
      else
        tag_count <= tag_count + 1;
      end if;

      d1 <= degreg1;
      d2 <= degreg2;
      valid <= degreg2 and not d2;
      valid_d <= valid;
      valid_dd <= valid_d;
      phase_r <= phase;
      diff_reg <= diff_now;

      if(lost_ref = '1' or cyc_clr = '1') then
        phase_prv <= phase_r;
        cycles <= 0;
      elsif(valid_d = '1') then
        phase_prv <= phase_r;
        cycles <= cycles_in;
      end if;

      if(degreg1 = '1' and d1 = '0') then
        beat_cnt <= 0;
        tag1 <= tag_count;
        if(ref_checker = good_beats) then
          lost_ref <='0';
        else
          ref_checker <= ref_checker + 1;
        end if;
      elsif(beat_cnt = 2*N) then
        lost_ref <= '1';
        ref_checker <= 0;
      else
        beat_cnt <= beat_cnt + 1;
      end if;

      if(degreg2 = '1' and d2 = '0') then
        tag2 <= tag_count;
      end if;

      if(reg1s = '1') then
        if(deglitch1 = (N/16)) then
          degreg1 <= '1';
        else
          deglitch1 <= deglitch1 + 1;
        end if;
      else
        if(deglitch1 = (-N/16)) then
          degreg1 <= '0';
        else
          deglitch1 <= deglitch1 - 1;
        end if;
      end if;

      if(reg2s = '1') then
        if(deglitch2 = (N/16)) then
          degreg2 <= '1';
        else
          deglitch2 <= deglitch2 + 1;
        end if;
      else
        if(deglitch2 = (-N/16)) then
          degreg2 <= '0';
        else
          deglitch2 <= deglitch2 - 1;
        end if;
      end if;
    end if;
  end process;

  error_valid <= valid_dd;
  pll_clk_out <= pll_clk;
  pll_rst_out <= pll_rst;
  diff_raw <= (to_integer(tag2)-to_integer(tag1)) mod (N);

  phase <= to_signed(diff_raw - N, 18) when(diff_raw >= N/2) else
           to_signed(diff_raw, 18);
  step <= phase_r - phase_prv;

  cycles_in <= cycles + 1 when((step<(-N/2)) and (cycles < max_cycles)) else
               cycles - 1 when((step> (N/2)) and (cycles >-max_cycles)) else
               cycles;

  diff_now <= phase_r when((lost_ref = '1') or (cyc_clr = '1')) else
              phase_r + to_signed(cycles_in * N, 18);
  time_diff <= diff_reg;
  lock_flg <= is_locked;
  ref_flag <= lost_ref;
end SyncE;
