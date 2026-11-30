
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity timestamp_unit is

    port (
        clk           : in  std_logic;
        reset         : in  std_logic;

        -- Indicates a PTP transmission or reception
        capture       : in  std_logic;

        -- Current timestamp from the local clock
        current_time  : in  unsigned(63 downto 0);

        -- Stored timestamp from the capture event
        captured_time : out unsigned(63 downto 0);

        -- Indicates a successful timestamp capture
        valid         : out std_logic
    );

end entity timestamp_unit;


architecture Behavioral of timestamp_unit is

    -- Internal register for storing a timestamp
    signal timestamp_reg : unsigned(63 downto 0)
        := (others => '0');

begin

    process(clk)
    begin

        if rising_edge(clk) then

            -- Active-low reset
            if reset = '0' then

                timestamp_reg <= (others => '0');
                valid <= '0';

            else

                -- Default: no new timestamp
                valid <= '0';

                -- Capture the current local time
                if capture = '1' then

                    timestamp_reg <= current_time;
                    valid <= '1';

                end if;

            end if;

        end if;

    end process;

    -- Output the most recently captured timestamp
    captured_time <= timestamp_reg;

end architecture Behavioral;
