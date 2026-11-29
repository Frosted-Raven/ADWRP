library IEEE;
  use IEEE.std_logic_1164.all;
  use IEEE.numeric_std.all;
  use IEEE.math_real.all;

entity ringDCO is
   generic(
     select_delay : natural := 16;
     decoder_paths : natural := 4;
     cnt_input    : natural := 16;
     lfsr_start : std_logic_vector(15 downto 0) := x"A72D";
     stage_delay : time := 125 ps;
     reg_margin : natural := 4
   );
   port (
    delay_adj : in std_logic_vector (1 downto 0);
    CNT_int : in unsigned(3 downto 0);
    CNT_frac : in std_logic_vector(cnt_input-1 downto 0);
    ctrl_tog : in std_logic;
    reset : in std_logic;
    clk_out   : out std_logic
   );
end ringDCO;


architecture SyncE of ringDCO is
   constant v_settle : natural := select_delay + 3;
   constant clk_tap  : natural := v_settle - 1;
   constant fix_len  : natural := clk_tap + 1 + reg_margin;

   signal lpback, bypass, adjust, dco_out, dsm_clk: std_logic;
   signal fix : std_logic_vector(1 downto 0);
   signal tap : std_logic_vector(select_delay-1 downto 0);
   signal f_tap : std_logic_vector(fix_len-1 downto 0);
   signal sel_r, sel_d : std_logic_vector(select_delay-2 downto 0);
   signal s1 : std_logic;
   signal s2 : std_logic_vector(1 downto 0);
   signal s3 : std_logic_vector(2 downto 0);
   signal s_out : signed(3 downto 0);
   signal uncaped_val : signed(5 downto 0);
   signal encoded_val : std_logic_vector(3 downto 0);
   signal sum1, sum2, sum3, sum_reg1, sum_reg2, sum_reg3 : unsigned(cnt_input downto 0);
   signal lfsr : std_logic_vector(15 downto 0);
   signal cnt_int_sync : unsigned(3 downto 0);
   signal cnt_frac_sync : std_logic_vector(cnt_input-1 downto 0);
   signal tog_s : std_logic_vector(2 downto 0);
   signal dsm_clk_n, dsm_rst : std_logic;

   attribute keep : boolean;
   attribute keep of lpback, bypass, adjust, dco_out, dsm_clk : signal is true;
   attribute keep of fix, tap, f_tap : signal is true;

   constant prop_delay : time := stage_delay;
begin
-- Adjustable Delay
   bypass <= lpback after prop_delay when(TRUE) else
             lpback after prop_delay;

   fix(0) <= bypass after prop_delay when (TRUE) else
             '0'    after prop_delay;

   fix(1) <= fix(0) after prop_delay when (TRUE) else
             '0'    after prop_delay;

   tap(0) <= fix(1) after prop_delay when (TRUE) else
             '0'    after prop_delay;

   adjust <= lpback when(delay_adj = "00") else
             bypass when(delay_adj = "01") else
             fix(0) when(delay_adj = "10") else
             fix(1);

-- Selectable Delay
   Selectable_Delay: for n in 0 to (select_delay - 2) generate
    tap(n+1) <= adjust after prop_delay when(sel_r(n) = '1') else
                tap(n) after prop_delay;
   end generate Selectable_Delay;

-- Fixed Delay (F)
   f_tap(0) <= tap(select_delay-1) after prop_delay;
   Fixed_Delay: for n in 1 to (fix_len - 1) generate
    f_tap(n) <= f_tap(n-1) after prop_delay;
   end generate Fixed_Delay;

   dsm_clk <= f_tap(clk_tap);

-- Inverter Section
   lpback <= '0' after prop_delay when(f_tap(fix_len-1) = '1') else
             '1' after prop_delay;

   dco_out <= lpback after prop_delay when(TRUE) else
              '0'    after prop_delay;

-- Delta Sigma Modulator with Dither
   dsm_clk_n <= not dsm_clk;

   dsm_reset : entity work.resetSync
     port map(
       clk       => dsm_clk_n,
       reset     => reset,
       reset_out => dsm_rst
     );

   sum1 <= ('0' & sum_reg1(cnt_input-1 downto 0)) + ('0' & unsigned(cnt_frac_sync)) + ('0' & unsigned(lfsr(9 downto 9)));

   sum2 <= ('0' & sum_reg2(cnt_input-1 downto 0)) + ('0' & sum1(cnt_input-1 downto 0));

   sum3 <= ('0' & sum_reg3(cnt_input-1 downto 0)) + ('0' & sum2(cnt_input-1 downto 0));

   process(dsm_clk, dsm_rst)
      variable lfsr_var : std_logic_vector(15 downto 0) := lfsr_start;
      variable s_calc : signed (4 downto 0);
      begin
      if(dsm_rst = '0') then
        lfsr_var := lfsr_start;
        lfsr <= lfsr_start;
        sum_reg1 <= (others => '0');
        sum_reg2 <= (others => '0');
        sum_reg3 <= (others => '0');
        s1 <= '0';
        s2 <= (others => '0');
        s3 <= (others => '0');
        s_out <= (others => '0');
        tog_s <= (others => '0');
        cnt_int_sync <= (others => '0');
        cnt_frac_sync <= (others => '0');
        sel_r <= (others => '0');
        sel_r(0) <= '1';

      elsif(falling_edge(dsm_clk)) then
        -- Sync Controls
         tog_s <= tog_s(1 downto 0) & ctrl_tog;
         if(tog_s(2) /= tog_s(1)) then
           cnt_int_sync <= CNT_int;
           cnt_frac_sync <= CNT_frac;
         end if;

        -- Sum Registers
         sum_reg1 <= sum1;
         sum_reg2 <= sum2;
         sum_reg3 <= sum3;
        -- Delta Sigma
         s1 <= std_logic(sum_reg1(cnt_input));
         s2 <= s2(0) & std_logic(sum_reg2(cnt_input));
         s3 <= s3(1 downto 0) & std_logic(sum_reg3(cnt_input));

         s_calc := resize(signed'('0' & s1), 5) +
                   resize(signed'('0' & s2(0)), 5) - resize(signed'('0' & s2(1)), 5) +
                   resize(signed'('0' & s3(0)), 5) - shift_left(resize(signed'('0' & s3(1)), 5), 1) + resize(signed'('0' & s3(2)), 5);

         s_out <= resize(s_calc, 4);

        -- Register the decoded select so it changes in one step
         sel_r <= sel_d;

        --Psuedo Random
         lfsr_var := lfsr_var xor std_logic_vector(shift_right(unsigned(lfsr_var), 7));
         lfsr_var := lfsr_var xor std_logic_vector(shift_left(unsigned(lfsr_var), 9));
         lfsr_var := lfsr_var xor std_logic_vector(shift_right(unsigned(lfsr_var), 13));
         lfsr <= lfsr_var;


      end if;
   end process;

-- Decoder
   uncaped_val <= resize(s_out, 6) + signed(resize(cnt_int_sync, 6));
   encoded_val <= "1110" when(uncaped_val>14)  else
                  "0000" when(uncaped_val<0) else
                  std_logic_vector(uncaped_val(3 downto 0));

   Phase_Control: for n in 0 to (select_delay - 2) generate
     sel_d(n) <= '1' when (n = unsigned(encoded_val)) else
                 '0';
   end generate Phase_Control;
-- Output
   clk_out <= dco_out;
end SyncE;
