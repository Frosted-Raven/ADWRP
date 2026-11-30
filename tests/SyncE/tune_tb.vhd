library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity tune_tb is
  generic(
    N            : natural := 64;
    Tref_fs      : natural := 8000000;
    stage_fs     : natural := 575000;
    mismatch_ppm : integer := 0;
    b_coef       : integer := -63;
    g_coef       : natural := 16;
    g_shift      : natural := 3;
    helper_b     : integer := -56;
    helper_g     : natural := 64;
    helper_shift : natural := 4;
    sim_us       : natural := 500;
    lock_thr     : natural := 4;
    helper_thr   : natural := 2;
    lock_cnt     : natural := 64;
    drop_us      : natural := 0;
    drop_len_us  : natural := 0);
end;

architecture t of tune_tb is
  constant t_end : time := sim_us * 1 us;
  constant t_win : time := t_end - t_end/4;

  constant t_drop : time := drop_us * 1 us;
  constant t_back : time := (drop_us + drop_len_us) * 1 us;

  signal ref, ref_gen, o, rst, lck, lost, hold : std_logic := '0';
  signal d_detect, d_relock : real := -1.0;
  signal d_drift, d_step : real := 0.0;
  signal m_lock, m_rms, m_peak, m_slips : real := -1.0;
  signal m_drops : real := -1.0;
  signal h_lock, h_rms, h_peak : real := -1.0;
  signal m_ppm, h_ppm : real := 0.0;

begin
  dut: entity work.pll
    generic map(
      N            => N,
      b_coef       => b_coef,
      g_coef       => g_coef,
      g_shift      => g_shift,
      helper_b     => helper_b,
      helper_g     => helper_g,
      helper_shift => helper_shift,
      helper_delay => stage_fs * 1 fs,
      main_delay   => integer(real(stage_fs) * (1.0 + real(mismatch_ppm) / 1.0e6)) * 1 fs)
    port map(
      clk_ref=>ref,
      reset=>rst,
      clk_out=>o,
      is_locked=>lck,
      ref_flag=>lost,
      holdover=>hold);

  rst <= '1' after 20 ns;
  ref_gen <= not ref_gen after (Tref_fs/2) * 1 fs;
  ref <= '0' when (drop_len_us > 0 and now >= t_drop and now < t_back) else ref_gen;

  process
    alias ev   is <<signal dut.error_valid : std_logic>>;
    alias diff is <<signal dut.phase_err_r : signed(17 downto 0)>>;
    alias pclk is <<signal dut.pll_clk_out : std_logic>>;
    variable d, prev, streak, cnt, slips, peak : integer := 0;
    variable start : time := 0 ns;
    variable sq : real := 0.0;
  begin
    wait until rst = '1';
    while now < t_end loop
      wait until rising_edge(pclk) and ev = '1';
      d := to_integer(diff);
      if(abs(d) <= lock_thr) then
        if(streak = 0) then start := now; end if;
        streak := streak + 1;
      else
        streak := 0;
      end if;
      if(now >= t_win) then
        cnt := cnt + 1;
        sq := sq + real(d*d);
        if(abs(d) > peak) then peak := abs(d); end if;
        if(abs(d - prev) > N/2) then slips := slips + 1; end if;
      end if;
      prev := d;
    end loop;
    if(streak >= lock_cnt) then m_lock <= real(start / 1 ns) / 1000.0; end if;
    m_rms   <= sqrt(sq / real(cnt));
    m_peak  <= real(peak);
    m_slips <= real(slips);
    wait;
  end process;

  process
    alias pclk is <<signal dut.pll_clk_out : std_logic>>;
    alias hstb is <<signal dut.phase_detect.helper_pll.micro_pfd.strobe : std_logic>>;
    alias herr is <<signal dut.phase_detect.helper_pll.micro_pfd.reg2 : signed(12 downto 0)>>;
    variable d, streak, cnt, peak : integer := 0;
    variable start : time := 0 ns;
    variable sq : real := 0.0;
  begin
    wait until rst = '1';
    while now < t_end loop
      wait until rising_edge(pclk) and hstb = '1';
      d := to_integer(herr);
      if(abs(d) <= helper_thr) then
        if(streak = 0) then start := now; end if;
        streak := streak + 1;
      else
        streak := 0;
      end if;
      if(now >= t_win) then
        cnt := cnt + 1;
        sq := sq + real(d*d);
        if(abs(d) > peak) then peak := abs(d); end if;
      end if;
    end loop;
    if(streak >= lock_cnt) then h_lock <= real(start / 1 ns) / 1000.0; end if;
    h_rms  <= sqrt(sq / real(cnt));
    h_peak <= real(peak);
    wait;
  end process;

  process
    variable cnt : natural := 0;
    variable t0, t1 : time;
  begin
    wait for t_win;
    while now < t_end loop
      wait until rising_edge(o);
      if(cnt = 0) then t0 := now; end if;
      t1 := now;
      cnt := cnt + 1;
    end loop;
    m_ppm <= (real((t1 - t0) / 1 ps) * 1000.0 / real(cnt - 1) - real(Tref_fs)) / real(Tref_fs) * 1.0e6;
    wait;
  end process;

  process
    alias pclk is <<signal dut.pll_clk_out : std_logic>>;
    variable cnt : natural := 0;
    variable t0, t1 : time;
    variable target : real := real(Tref_fs) * real(N + 1) / real(N);
  begin
    wait for t_win;
    while now < t_end loop
      wait until rising_edge(pclk);
      if(cnt = 0) then t0 := now; end if;
      t1 := now;
      cnt := cnt + 1;
    end loop;
    h_ppm <= (real((t1 - t0) / 1 ps) * 1000.0 / real(cnt - 1) - target) / target * 1.0e6;
    wait;
  end process;

  process
    variable drops : natural := 0;
  begin
    wait for t_win;
    if(lck = '0') then drops := 1; end if;
    while now < t_end loop
      if(lck = '0') then
        wait until lck = '1' for t_end - now;
      else
        wait until lck = '0' for t_end - now;
        if(lck = '0' and now < t_end) then drops := drops + 1; end if;
      end if;
    end loop;
    m_drops <= real(drops);
    wait;
  end process;

  process
    variable t0, t_before, t_during, t_after : real;
    variable cnt : natural;
  begin
    if(drop_len_us = 0) then wait; end if;
    wait for t_drop - 40 us;
    wait until rising_edge(o);
    t0 := real(now / 1 ps);
    cnt := 0;
    while now < t_drop loop
      wait until rising_edge(o);
      cnt := cnt + 1;
    end loop;
    t_before := (real(now / 1 ps) - t0) * 1000.0 / real(cnt);
    wait until hold = '1' for 50 us;
    if(hold = '1') then d_detect <= real((now - t_drop) / 1 ns) / 1000.0; end if;
    if(now < t_drop + 2 us) then wait for t_drop + 2 us - now; end if;
    wait until rising_edge(o);
    t0 := real(now / 1 ps);
    cnt := 0;
    while now < t_back loop
      wait until rising_edge(o);
      cnt := cnt + 1;
    end loop;
    t_during := (real(now / 1 ps) - t0) * 1000.0 / real(cnt);
    t0 := real(now / 1 ps);
    cnt := 0;
    while now < t_back + 10 us loop
      wait until rising_edge(o);
      cnt := cnt + 1;
    end loop;
    t_after := (real(now / 1 ps) - t0) * 1000.0 / real(cnt);
    d_drift <= (t_during - t_before) / t_before * 1.0e6;
    d_step  <= (t_after - t_during) / t_during * 1.0e6;
    if(lck = '0' and now < t_end) then wait until lck = '1' for t_end - now; end if;
    if(lck = '1') then d_relock <= real((now - t_back) / 1 ns) / 1000.0; end if;
    wait;
  end process;

  process begin
    wait for t_end + 2 us;
    report "RESULT"
      & " m_lock_us=" & real'image(m_lock)
      & " m_rms=" & real'image(m_rms)
      & " m_peak=" & real'image(m_peak)
      & " m_slips=" & real'image(m_slips)
      & " m_ppm=" & real'image(m_ppm)
      & " m_drops=" & real'image(m_drops)
      & " h_lock_us=" & real'image(h_lock)
      & " h_rms=" & real'image(h_rms)
      & " h_peak=" & real'image(h_peak)
      & " h_ppm=" & real'image(h_ppm)
      & " d_detect_us=" & real'image(d_detect)
      & " d_drift_ppm=" & real'image(d_drift)
      & " d_step_ppm=" & real'image(d_step)
      & " d_relock_us=" & real'image(d_relock);
    std.env.finish;
  end process;
end;
