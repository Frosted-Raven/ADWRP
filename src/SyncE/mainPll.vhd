library ieee;
   use ieee.std_logic_1164.all;
   use ieee.numeric_std.all;

entity pll is
  generic(
    N            : natural := 64;
    b_coef       : integer := -60;
    g_coef       : natural := 7;
    g_shift      : natural := 3;
    helper_b     : integer := -56;
    helper_g     : natural := 32;
    helper_shift : natural := 4;
    helper_delay : time    := 575 ps;
    main_delay   : time    := 575 ps;
    seed_bias    : natural := 0;
    lck_thresh   : natural := 16;
    unlck_thresh : natural := 32;
    hold_k       : natural := 6
  );
  port(
     clk_ref, reset : in std_logic;
     phase_tgt : in signed(17 downto 0) := (others=>'0');
     phase_req : in std_logic := '0';
     clk_out, is_locked, ref_flag, holdover, phase_ack : out std_logic
  );
end pll;

architecture SyncE of pll is
  constant b_coef_s : signed(6 downto 0) := to_signed(b_coef, 7);
  constant g_coef_u : unsigned(6 downto 0) := to_unsigned(g_coef, 7);
  constant start : natural := 458752;
  constant ring_k : natural := 18;
  constant f_window : natural := 1024;
  constant f_target : natural := f_window * (N+1) / N;
  constant acq_shift : natural := 7;
  constant acq_thresh : natural := 2;
  constant acq_hits : natural := 2;

  signal dco_clk, cnt_tog, toggle, lock,  h_lock_flg : std_logic;
  signal seeded, hold, ref_lost : std_logic;
  signal pll_clk_out, pll_rst, error_valid : std_logic;
  signal time_diff, phase_off, phase_err, phase_err_r : signed(17 downto 0);
  signal transfer_reg1, transfer_reg2, transfer_func_in, transfer_func_out, func_out_r : signed(17 downto 0);
  signal cnt_word : unsigned(19 downto 0);
  signal mult, mult_r : signed(25 downto 0);
  signal fcw_s : signed(29 downto 0);
  signal CNT_word_in, CNT_word_p, CNT_word_reg : unsigned(19 downto 0);
  signal ev_d, avg_upd : std_logic;
  signal pipe_ok : std_logic_vector(2 downto 0);
  signal seed_data : unsigned(10 downto 0);
  signal modifier, seed_calc, avg : unsigned(19 downto 0);
  signal avg_acc : unsigned(19 + hold_k downto 0);
  signal lock_state : integer range 0 to 64;
  signal f_valid, f_valid_d, acq, cyc_clr : std_logic;
  signal f_count : unsigned(12 downto 0);
  signal f_err, f_err_r : signed(13 downto 0);
  signal acq_calc : signed(23 downto 0);
  signal acq_next : unsigned(19 downto 0);
  signal acq_good : integer range 0 to acq_hits;
  signal phase_cur, phase_h : signed(17 downto 0);
  signal req_s : std_logic_vector(2 downto 0);
  signal ack, loaded : std_logic;

begin
  phase_detect : entity work.ddmtd
    generic map(
      N            => N,
      helper_b     => helper_b,
      helper_g     => helper_g,
      helper_shift => helper_shift,
      stage_delay  => helper_delay
    )
    port map(
      clk_ref     => clk_ref,
      dco_clk     => dco_clk,
      cyc_clr     => cyc_clr,
      reset       => reset,
      time_diff   => time_diff,
      error_valid => error_valid,
      pll_clk_out => pll_clk_out,
      pll_rst_out => pll_rst,
      lock_flg    => h_lock_flg,
      ref_flag    => ref_lost,
      seed_data   => seed_data
    );

  dco : entity work.ringDCO
    generic map(
      cnt_input   => 16,
      stage_delay => main_delay
    )
    port map(
      CNT_int   => cnt_word(19 downto 16),
      CNT_frac  => std_logic_vector(cnt_word(15 downto 0)),
      ctrl_tog  => cnt_tog,
      reset     => reset,
      clk_out   => dco_clk
    );

  freq_count : entity work.freqCount
    generic map(
      bits   => 13,
      window => f_window
    )
    port map(
      clk_meas    => dco_clk,
      clk_ref     => pll_clk_out,
      reset       => reset,
      count_valid => f_valid,
      count       => f_count
    );

-- L(z) function to filter time_diff to cnt_word
  phase_err <= time_diff - phase_off;

  transfer_func_in <= to_signed(131071, 18) when ((resize(transfer_reg1, 19)+phase_err_r) > 131071) else
                      to_signed(-131072,18) when ((resize(transfer_reg1, 19)+phase_err_r) <-131072) else
                      resize(phase_err_r + transfer_reg1, 18);

  f_err <= signed(resize(f_count, 14)) - to_signed(f_target, 14);
  acq_calc <= signed(resize(CNT_word_reg, 24)) - shift_left(resize(f_err_r, 24), acq_shift);
  acq_next <= (others=>'0') when (acq_calc < 0) else
              (others=>'1') when (acq_calc > 1048575) else
              unsigned(acq_calc(19 downto 0));
  process(pll_clk_out, pll_rst)
  begin
    if(pll_rst = '0') then
      transfer_reg1 <= (others=>'0');
      transfer_reg2 <= (others=>'0');
      CNT_word_reg  <= to_unsigned(start, 20);
      toggle <= '0';
      lock <= '0';
      lock_state <= 0;
      modifier <= to_unsigned(start, 20);
      avg_acc <= shift_left(to_unsigned(start, 20 + hold_k), hold_k);
      seeded <= '0';
      hold <= '0';
      phase_off <= (others=>'0');
      phase_err_r <= (others=>'0');
      func_out_r <= (others=>'0');
      mult_r <= (others=>'0');
      CNT_word_p <= to_unsigned(start, 20);
      ev_d <= '0';
      avg_upd <= '0';
      pipe_ok <= (others=>'0');
      acq <= '0';
      acq_good <= 0;
      f_valid_d <= '0';
      f_err_r <= (others=>'0');
      phase_cur <= (others=>'0');
      phase_h <= (others=>'0');
      req_s <= (others=>'0');
      ack <= '0';
      loaded <= '0';
    elsif(rising_edge(pll_clk_out)) then
      phase_err_r <= phase_err;
      func_out_r <= transfer_func_out;
      mult_r <= mult;
      CNT_word_p <= CNT_word_in;
      ev_d <= error_valid;
      pipe_ok <= pipe_ok(1 downto 0) & '1';
      avg_upd <= '0';
      f_err_r <= f_err;
      f_valid_d <= f_valid;
      req_s <= req_s(1 downto 0) & phase_req;
      if(loaded = '0' and req_s(2) /= ack) then
        phase_h <= phase_tgt;
        loaded <= '1';
      elsif(loaded = '1' and phase_cur = phase_h) then
        ack <= req_s(2);
        loaded <= '0';
      end if;
      if(avg_upd = '1') then
        avg_acc <= avg_acc - shift_right(avg_acc, hold_k) + resize(CNT_word_reg, 20 + hold_k);
      end if;

      if(seeded = '0') then
        if(h_lock_flg = '0') then
          acq <= '0';
          acq_good <= 0;
        elsif(acq = '0') then
          CNT_word_reg <= seed_calc;
          toggle <= not toggle;
          acq <= '1';
          acq_good <= 0;
        elsif(f_valid_d = '1') then
          CNT_word_reg <= acq_next;
          toggle <= not toggle;
          if(abs(f_err_r) <= acq_thresh) then
            if(acq_good = acq_hits) then
              modifier <= acq_next;
              phase_off <= time_diff;
              avg_acc <= shift_left(resize(acq_next, 20 + hold_k), hold_k);
              seeded <= '1';
              pipe_ok <= (others=>'0');
            else
              acq_good <= acq_good + 1;
            end if;
          else
            acq_good <= 0;
          end if;
        end if;
      elsif(ref_lost = '1' or h_lock_flg = '0') then
        if(hold = '0') then
          CNT_word_reg <= avg;
          toggle <= not toggle;
          hold <= '1';
        end if;
        lock <= '0';
        lock_state <= 0;
      elsif(hold = '1') then
        phase_off <= time_diff;
        modifier <= avg;
        transfer_reg1 <= (others=>'0');
        transfer_reg2 <= (others=>'0');
        hold <= '0';
        pipe_ok <= (others=>'0');
      elsif(ev_d = '1' and pipe_ok(2) = '1') then
         transfer_reg2 <= transfer_reg1;
         transfer_reg1 <= transfer_func_in;
         CNT_word_reg <= CNT_word_p;
         avg_upd <= '1';
         toggle <= not toggle;
         pipe_ok <= (others=>'0');
         if(phase_cur < phase_h) then
           phase_cur <= phase_cur + 1;
           phase_off <= phase_off + 1;
         elsif(phase_cur > phase_h) then
           phase_cur <= phase_cur - 1;
           phase_off <= phase_off - 1;
         end if;

         if(abs(phase_err_r) <= lck_thresh) then
           if(lock_state = 64) then
             lock <= '1';
           else
             lock_state <= lock_state + 1;
           end if;
         elsif(lock = '0' or abs(phase_err_r) > unlck_thresh) then
           lock <= '0';
           lock_state <= 0;
         end if;
      end if;
    end if;
  end process;

  seed_calc <= shift_left(resize(seed_data, 20), 9) +
               shift_left(to_unsigned(ring_k*128, 20) -
                          resize(seed_data, 20), 3) +
               to_unsigned(seed_bias, 20);

  transfer_func_out <= resize(shift_right((transfer_reg2 * b_coef_s), 6), 18) + resize(transfer_reg1, 18);

  mult <= func_out_r * signed('0' & g_coef_u);
  fcw_s <= shift_left(resize(mult_r, 30), g_shift) + signed(resize(modifier, 30));

  CNT_word_in <= (others=>'0') when (fcw_s < 0)    else
                 (others=>'1') when (fcw_s > 1048575) else
                 unsigned(fcw_s(19 downto 0));
  cyc_clr <= not seeded;
  cnt_word <= CNT_word_reg;
  cnt_tog  <= toggle;
  clk_out <= dco_clk;
  avg <= avg_acc(19 + hold_k downto hold_k);
  is_locked <= lock;
  ref_flag <= ref_lost;
  holdover <= hold;
  phase_ack <= ack;
end SyncE;
