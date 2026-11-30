
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity timestamp_unit_tb is
end entity timestamp_unit_tb;

architecture Simulation of timestamp_unit_tb is

    -- Simulation clock and reset
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';

    -- Timestamp capture signals
    signal capture       : std_logic := '0';
    signal current_time  : unsigned(63 downto 0);
    signal captured_time : unsigned(63 downto 0);
    signal valid         : std_logic;

    -- 125 MHz clock period
    constant CLK_PERIOD : time := 8 ns;

begin

    -- Generate simulation clock
    clk <= not clk after CLK_PERIOD / 2;


    -- Instantiate our previously verified local clock
    LOCAL_CLOCK_INST : entity work.local_clock

        generic map (
            TICK_PS         => 8000,
            INITIAL_TIME_PS => 0
        )

        port map (
            clk          => clk,
            reset        => reset,
            adjust_valid => '0',
            offset       => (others => '0'),
            timestamp    => current_time
        );


    -- Instantiate the timestamp capture unit
    TIMESTAMP_INST : entity work.timestamp_unit

        port map (
            clk           => clk,
            reset         => reset,
            capture       => capture,
            current_time  => current_time,
            captured_time => captured_time,
            valid         => valid
        );


    stimulus : process

        -- Store the expected timestamp for comparison
        variable expected_time : unsigned(63 downto 0);

    begin

        -- TEST 1: Reset both modules
        reset <= '0';
        wait for 16 ns;

        assert captured_time = to_unsigned(0, 64)
            report "Test 1: Timestamp reset failed"
            severity error;

        assert valid = '0'
            report "Test 1: Valid reset failed"
            severity error;


        -- Release reset
        reset <= '1';

        -- Allow the local clock to increment
        for i in 1 to 3 loop

            wait until rising_edge(clk);
            wait for 1 ns;

        end loop;


        -- TEST 2: Capture the first timestamp
        expected_time := current_time;
        capture <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        capture <= '0';

        assert captured_time = expected_time
            report "Test 2: First capture failed"
            severity error;

        assert valid = '1'
            report "Test 2: Valid flag failed"
            severity error;


        -- TEST 3: Verify timestamp retention
        for i in 1 to 5 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert captured_time = expected_time
                report "Test 3: Stored timestamp changed"
                severity error;

            assert valid = '0'
                report "Test 3: Valid flag did not clear"
                severity error;

        end loop;


        -- TEST 4: Capture a second timestamp
        expected_time := current_time;
        capture <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        capture <= '0';

        assert captured_time = expected_time
            report "Test 4: Second capture failed"
            severity error;

        assert valid = '1'
            report "Test 4: Valid flag failed"
            severity error;


        -- TEST 5: Verify reset operation
        reset <= '0';

        wait until rising_edge(clk);
        wait for 1 ns;

        assert captured_time = to_unsigned(0, 64)
            report "Test 5: Final reset failed"
            severity error;

        assert valid = '0'
            report "Test 5: Valid reset failed"
            severity error;


        -- End simulation
        report "Timestamp unit tests completed"
            severity note;

        std.env.stop;
        wait;

    end process;

end architecture Simulation;
