
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity local_clock is

    generic (
        -- Time increment per clock cycle in picoseconds
        TICK_PS : positive := 8000;

        -- Initial timestamp after reset
        INITIAL_TIME_PS : natural := 0
    );

    port (
        clk          : in  std_logic;
        reset        : in  std_logic;

        -- Clock correction inputs
        adjust_valid : in  std_logic;
        offset       : in  signed(64 downto 0);

        -- Current local time
        timestamp    : out unsigned(63 downto 0)
    );

end entity local_clock;


architecture Behavioral of local_clock is

    -- Internal 64-bit time counter
    signal time_counter : unsigned(63 downto 0)
        := to_unsigned(INITIAL_TIME_PS, 64);

    -- Maximum representable timestamp
    constant MAX_TIME : unsigned(63 downto 0)
        := (others => '1');

begin

    process(clk)

        -- Extended signed variable for safe arithmetic
        variable next_time : signed(66 downto 0);

    begin

        if rising_edge(clk) then

            -- Active-low reset
            if reset = '0' then

                time_counter <=
                    to_unsigned(INITIAL_TIME_PS, 64);

            else

                -- Normal clock increment
                next_time :=
                    signed(resize(time_counter, 67))
                    + to_signed(TICK_PS, 67);

                -- Apply PTP correction if available
                if adjust_valid = '1' then

                    next_time := next_time
                                 - resize(offset, 67);

                end if;

                -- Prevent negative timestamps
                if next_time < 0 then

                    time_counter <= (others => '0');

                -- Prevent counter overflow
                elsif next_time >
                      signed(resize(MAX_TIME, 67)) then

                    time_counter <= MAX_TIME;

                else

                    -- Store the updated timestamp
                    time_counter <=
                        resize(unsigned(next_time), 64);

                end if;

            end if;

        end if;

    end process;

    -- Continuously output the current time
    timestamp <= time_counter;

end architecture Behavioral;
