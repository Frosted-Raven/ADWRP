library ieee;
   use ieee.std_logic_1164.all;

entity resetSync is
  generic(stages : natural := 2);
  port(
    clk, reset : in std_logic;
    reset_out : out std_logic
  );
end resetSync;

architecture SyncE of resetSync is
  signal sync : std_logic_vector(stages-1 downto 0);
begin

  process(clk, reset)
  begin
    if(reset = '0') then
      sync <= (others=>'0');
    elsif(rising_edge(clk)) then
      sync <= sync(stages-2 downto 0) & '1';
    end if;
  end process;

  reset_out <= sync(stages-1);

end SyncE;
