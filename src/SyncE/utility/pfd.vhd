library IEEE;
   use IEEE.std_logic_1164.all;
   use IEEE.numeric_std.all;

entity pfd is
   port (
    clk_ref  : in std_logic;
    clk_div  : in std_logic;
    clk_dco  : in std_logic;
    reset    : in std_logic;
    b_coef   : in signed(6 downto 0);
    g_coef   : in unsigned(6 downto 0);
    CNT_word : out unsigned(10 downto 0);
    CNT_tog  : out std_logic
   );
end pfd;

architecture SyncE of pfd is
  signal Qref, Qdiv, rst, toggle : std_logic;
  signal Qre_vec, Qdi_vec : std_logic_vector(1 downto 0);
  signal pfd_to_cont : signed(1 downto 0);
  signal reg1in, reg1 : signed(13 downto 0);
  signal reg2in, reg2 : signed(12 downto 0);
  signal transfer_func_in, transfer_reg1, transfer_reg2 : signed(16 downto 0);
  signal transfer_func_out : signed(16 downto 0);
  signal mult : signed(24 downto 0);
  signal fcw_s : signed(15 downto 0);
  signal word_out : std_logic_vector(10 downto 0);
  signal CNT_word_in, CNT_word_reg : unsigned(10 downto 0);
begin

-- PFD Section
process(clk_ref, reset, rst)
begin
   if(reset = '0') then
     Qref <= '0';
   elsif(rst = '1') then
     Qref <= '0';
   elsif(rising_edge(clk_ref)) then
     Qref <= '1';
   end if;
end process;

process(clk_div, reset, rst)
begin
  if(reset = '0' or rst = '1') then
    Qdiv <= '0';
  elsif(rising_edge(clk_div)) then
    Qdiv <= '1';
  end if;
end process;

rst <= Qref and Qdiv;
Qre_vec <= '0' & Qref;
Qdi_vec <= Qdiv & Qdiv;

pfd_to_cont <= signed(Qre_vec) + signed(Qdi_vec);

-- Controller Section
process(clk_dco, reset, rst)
begin
   if(reset = '0' or rst = '1') then
     reg1 <= (others => '0');
   elsif(rising_edge(clk_dco)) then
     reg1 <= reg1in;
   end if;
end process;

reg1in <= reg1 when (((reg1 = "01111111111111") and (pfd_to_cont = "01"))
                     or((reg1 = "10000000000000") and (pfd_to_cont = "11"))) else
          reg1 + pfd_to_cont;

process(rst, reset)
begin
   if(reset = '0') then
    reg2 <= (others => '0');
   elsif(rising_edge(rst)) then
    reg2 <= reg2in;
   end if;
end process;

reg2in <= "0111111111111" when(reg1 > 4095)  else
          "1000000000000" when(reg1 < -4096) else
          resize(reg1, 13);

process(clk_ref, reset)
begin
  if(reset = '0') then
    transfer_reg1 <= (others => '0');
    transfer_reg2 <= (others => '0');
    CNT_word_reg <= to_unsigned(1024, 11);
    toggle <= '0';
  elsif(rising_edge(clk_ref)) then
    transfer_reg2 <= transfer_reg1;
    transfer_reg1 <= transfer_func_in;
    CNT_word_reg <= CNT_word_in;
    toggle <= not toggle;
  end if;
end process;

transfer_func_in <= to_signed(65535,17)  when ((resize(transfer_reg1, 18)+reg2) > 65535) else
                    to_signed(-65536,17) when ((resize(transfer_reg1, 18)+reg2) <-65536) else
                    resize(transfer_reg1 + reg2, 17);

transfer_func_out <= resize(shift_right((transfer_reg2 * b_coef), 6), 17) + resize(transfer_reg1, 17);

mult <= transfer_func_out * signed('0' & g_coef);
fcw_s <= resize(shift_right(mult, 10), 16) + to_signed(1024, 16);

CNT_word_in <= "00000000000" when (fcw_s < 0)    else
               "11111111111" when (fcw_s > 2047) else
               unsigned(fcw_s(10 downto 0));

-- Output
CNT_word <= CNT_word_reg;
CNT_tog <= toggle;

end SyncE;
