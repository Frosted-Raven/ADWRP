library IEEE;
   use IEEE.std_logic_1164.all;
   use IEEE.numeric_std.all;

entity pfd is
   generic(
     g_shift : natural := 4;
     lck_thresh : natural := 2);
   port (
    clk_ref  : in std_logic;
    clk_div  : in std_logic;
    clk_dco  : in std_logic;
    reset    : in std_logic;
    ref_lost : in std_logic;
    b_coef   : in signed(6 downto 0);
    g_coef   : in unsigned(6 downto 0);
    CNT_word : out unsigned(10 downto 0);
    CNT_tog, lock_flg, ref_pulse : out std_logic
   );
end pfd;

architecture SyncE of pfd is
  signal Qref, Qdiv, toggle, locked : std_logic;
  signal ref_s : std_logic_vector(2 downto 0);
  signal div_d, ref_edge, div_edge, done, strobe : std_logic;
  signal Qre_vec, Qdi_vec : std_logic_vector(1 downto 0);
  signal pfd_to_cont : signed(1 downto 0);
  signal reg1in, reg1 : signed(13 downto 0);
  signal reg2in, reg2 : signed(12 downto 0);
  signal transfer_func_in, transfer_reg1, transfer_reg2 : signed(16 downto 0);
  signal transfer_func_out, func_out_r : signed(16 downto 0);
  signal mult, mult_r : signed(24 downto 0);
  signal fcw_s : signed(15 downto 0);
  signal CNT_word_in, CNT_word_p, CNT_word_reg : unsigned(10 downto 0);
  signal lock_status : integer range 0 to 64;
  constant start: natural := 1024;
begin

-- PFD Section
process(clk_dco, reset)
begin
   if(reset = '0') then
     ref_s <= (others => '0');
     div_d <= '0';
   elsif(rising_edge(clk_dco)) then
     ref_s <= ref_s(1 downto 0) & clk_ref;
     div_d <= clk_div;
   end if;
end process;

ref_edge <= ref_s(1) and not ref_s(2);
div_edge <= clk_div and not div_d;
done <= (Qref or ref_edge) and (Qdiv or div_edge);

Qre_vec <= '0' & Qref;
Qdi_vec <= Qdiv & Qdiv;

pfd_to_cont <= signed(Qre_vec) + signed(Qdi_vec);

-- Controller Section
process(clk_dco, reset)
begin
   if(reset = '0') then
     Qref <= '0';
     Qdiv <= '0';
     reg1 <= (others => '0');
     reg2 <= (others => '0');
     strobe <= '0';
     lock_status <= 0;
     locked <= '0';
   elsif(rising_edge(clk_dco)) then
     strobe <= done and not (ref_lost and locked);
     if(ref_lost = '1' and locked = '1') then
       Qref <= '0';
       Qdiv <= '0';
       reg1 <= (others=>'0');
     elsif(done = '1') then
       Qref <= '0';
       Qdiv <= '0';
       reg1 <= (others => '0');
       reg2 <= reg2in;

       if(abs(reg2in) <= lck_thresh) then
         if(lock_status = 64) then
           locked <= '1';
         else
           lock_status <= lock_status + 1;
         end if;
       else
         locked <= '0';
         lock_status <= 0;
       end if;
     else
       Qref <= Qref or ref_edge;
       Qdiv <= Qdiv or div_edge;
       reg1 <= reg1in;
     end if;
   end if;
end process;

reg1in <= reg1 when (((reg1 = "01111111111111") and (pfd_to_cont = "01"))
                     or((reg1 = "10000000000000") and (pfd_to_cont = "11"))) else
          reg1 + pfd_to_cont;

reg2in <= "0111111111111" when(reg1 > 4095)  else
          "1000000000000" when(reg1 < -4096) else
          resize(reg1, 13);

process(clk_dco, reset)
begin
  if(reset = '0') then
    transfer_reg1 <= (others => '0');
    transfer_reg2 <= (others => '0');
    CNT_word_reg <= to_unsigned(start, 11);
    toggle <= '0';
    func_out_r <= (others => '0');
    mult_r <= (others => '0');
    CNT_word_p <= to_unsigned(start, 11);
  elsif(rising_edge(clk_dco)) then
    func_out_r <= transfer_func_out;
    mult_r <= mult;
    CNT_word_p <= CNT_word_in;
    if(strobe = '1') then
      transfer_reg2 <= transfer_reg1;
      transfer_reg1 <= transfer_func_in;
      CNT_word_reg <= CNT_word_p;
      toggle <= not toggle;
    end if;
  end if;
end process;

transfer_func_in <= to_signed(65535,17)  when ((resize(transfer_reg1, 18)+reg2) > 65535) else
                    to_signed(-65536,17) when ((resize(transfer_reg1, 18)+reg2) <-65536) else
                    resize(transfer_reg1 + reg2, 17);

transfer_func_out <= resize(shift_right((transfer_reg2 * b_coef), 6), 17) + resize(transfer_reg1, 17);

mult <= func_out_r * signed('0' & g_coef);
fcw_s <= resize(shift_right(mult_r, g_shift), 16) + to_signed(start, 16);

CNT_word_in <= "00000000000" when (fcw_s < 0)    else
               "11111111111" when (fcw_s > 2047) else
               unsigned(fcw_s(10 downto 0));

-- Output
CNT_word <= CNT_word_reg;
CNT_tog <= toggle;
lock_flg <= locked;
ref_pulse <= ref_edge;
end SyncE;
