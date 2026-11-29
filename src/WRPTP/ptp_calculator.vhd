
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_calculator is
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        data_valid   : in  std_logic;

        -- Four 64-bit timestamps in picoseconds
        t1           : in  unsigned(63 downto 0);
        t2           : in  unsigned(63 downto 0);
        t3           : in  unsigned(63 downto 0);
        t4           : in  unsigned(63 downto 0);

        -- Calculated network delay and clock offset
        delay        : out signed(64 downto 0);
        offset       : out signed(64 downto 0);

        -- Indicates that the results are ready
        result_valid : out std_logic
    );
end entity ptp_calculator;


architecture Behavioral of ptp_calculator is
begin

    process(clk)

        -- Intermediate timestamp differences
        variable diff1 : signed(65 downto 0);
        variable diff2 : signed(65 downto 0);

        -- Intermediate calculation results
        variable delay_calc  : signed(65 downto 0);
        variable offset_calc : signed(65 downto 0);

    begin

        if rising_edge(clk) then

            -- Active-low reset
            if reset = '0' then

                delay        <= (others => '0');
                offset       <= (others => '0');
                result_valid <= '0';

            else

                -- Default: no new result
                result_valid <= '0';

                -- Calculate when all timestamps are ready
                if data_valid = '1' then

                    -- Calculate t2 - t1
                    diff1 := signed(resize(t2, 66))
                           - signed(resize(t1, 66));

                    -- Calculate t4 - t3
                    diff2 := signed(resize(t4, 66))
                           - signed(resize(t3, 66));

                    -- Calculate mean network delay
                    delay_calc := (diff1 + diff2) / 2;

                    -- Calculate slave clock offset
                    offset_calc := (diff1 - diff2) / 2;

                    -- Store calculated results
                    delay  <= resize(delay_calc, 65);
                    offset <= resize(offset_calc, 65);

                    -- Indicate calculation is complete
                    result_valid <= '1';

                end if;

            end if;

        end if;

    end process;

end architecture Behavioral;
