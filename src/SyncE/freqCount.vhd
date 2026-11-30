library IEEE;
   use IEEE.std_logic_1164.all;
   use IEEE.numeric_std.all;

entity freqCount is
  generic(
    bits   : natural := 13;
    window : natural := 1024
  );
  port(
    clk_meas, clk_ref, reset : in std_logic;
    count_valid : out std_logic;
    count : out unsigned(bits-1 downto 0)
  );
end freqCount;

architecture SyncE of freqCount is
  signal meas_rst, ref_rst, valid, primed : std_logic;
  signal bin_cnt, sampled, last : unsigned(bits - 1 downto 0);
  signal gray, gray_s1, gray_s2 : std_logic_vector(bits - 1 downto 0);
  signal win_cnt : natural range 0 to window - 1;
begin

  meas_reset : entity work.resetSync
    port map(
      clk       => clk_meas,
      reset     => reset,
      reset_out => meas_rst
    );

  ref_reset : entity work.resetSync
    port map(
      clk       => clk_ref,
      reset     => reset,
      reset_out => ref_rst
    );

  process(clk_meas, meas_rst)
  begin
    if(meas_rst = '0') then
      bin_cnt <= (others=>'0');
      gray <= (others=>'0');
    elsif(rising_edge(clk_meas)) then
      bin_cnt <= bin_cnt + 1;
      gray <= std_logic_vector(bin_cnt xor shift_right(bin_cnt, 1));
    end if;
  end process;

  process(gray_s2)
    variable b : std_logic_vector(bits-1 downto 0);
  begin
    b(bits-1) := gray_s2(bits-1);

    for i in bits-2 downto 0 loop
      b(i) := b(i+1) xor gray_s2(i);
    end loop;
    sampled <= unsigned(b);
  end process;

  process(clk_ref, ref_rst)
  begin
    if(ref_rst = '0') then
      gray_s1 <= (others=>'0');
      gray_s2 <= (others=>'0');
      last    <= (others=>'0');
      count   <= (others=>'0');
      win_cnt <= 0;
      valid   <= '0';
      primed  <= '0';
    elsif(rising_edge(clk_ref)) then
      gray_s1 <= gray;
      gray_s2 <= gray_s1;
      valid <= '0';
      if(win_cnt = window-1) then
        win_cnt <= 0;
        count <= sampled - last;
        last <= sampled;
        valid <= primed;
        primed <= '1';
      else
        win_cnt <= win_cnt + 1;
      end if;
    end if;
  end process;

  count_valid <= valid;
end SyncE;
