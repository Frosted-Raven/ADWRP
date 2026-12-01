
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_top_tb is
end entity ptp_top_tb;


architecture Behavioral of ptp_top_tb is

    -- Clock and control signals
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';
    signal start : std_logic := '0';

    -- Local clock timestamps
    signal master_time : unsigned(63 downto 0);
    signal slave_time  : unsigned(63 downto 0);

    -- Calculated PTP results
    signal delay  : signed(64 downto 0);
    signal offset : signed(64 downto 0);

    -- Actual difference between the clocks
    signal clock_error : signed(64 downto 0);

    -- Indicates calculation is complete
    signal result_valid : std_logic;

begin

    -- Generate a 125 MHz clock (8 ns period)
    clk <= not clk after 4 ns;


    --------------------------------------------------
    -- INSTANTIATE COMPLETE PTP SYSTEM
    --------------------------------------------------

    DUT : entity work.ptp_top

        generic map (
            TICK_PS => 8000,

            MASTER_INITIAL_TIME_PS => 0,
            SLAVE_INITIAL_TIME_PS  => 100000,

            FORWARD_DELAY_CYCLES => 25,
            REVERSE_DELAY_CYCLES => 25
        )

        port map (
            clk          => clk,
            reset        => reset,
            start        => start,

            master_time  => master_time,
            slave_time   => slave_time,

            delay        => delay,
            offset       => offset,
            clock_error  => clock_error,

            result_valid => result_valid
        );


    stimulus : process
    begin

        --------------------------------------------------
        -- INITIALIZE SYSTEM
        --------------------------------------------------

        reset <= '0';
        wait for 16 ns;

        reset <= '1';

        -- Allow both clocks to begin counting
        for i in 1 to 5 loop
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;

        -- Verify initial clock difference
        assert clock_error = to_signed(100000, 65)
            report "Incorrect initial clock offset"
            severity error;


        --------------------------------------------------
        -- FIRST SYNCHRONIZATION EXCHANGE
        --------------------------------------------------

        report "Starting first PTP exchange"
            severity note;

        -- Request synchronization
        start <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        start <= '0';

        -- Wait for the calculator to produce results
        -- Timeout prevents waiting indefinitely
        wait until result_valid = '1' for 1500 ns;

        assert result_valid = '1'
            report "First PTP exchange timed out"
            severity failure;

        wait for 1 ns;

        -- Verify calculated network delay
        assert delay = to_signed(200000, 65)
            report "Incorrect calculated network delay"
            severity error;

        -- Verify calculated clock offset
        assert offset = to_signed(100000, 65)
            report "Incorrect calculated clock offset"
            severity error;

        -- Allow slave clock to apply the correction
        wait until rising_edge(clk);
        wait for 1 ns;

        -- Verify clocks are synchronized
        assert master_time = slave_time
            report "Clock synchronization failed"
            severity error;

        assert clock_error = to_signed(0, 65)
            report "Clock error was not eliminated"
            severity error;

        report "First synchronization exchange completed"
            severity note;


        --------------------------------------------------
        -- VERIFY CLOCKS REMAIN SYNCHRONIZED
        --------------------------------------------------

        for i in 1 to 10 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert master_time = slave_time
                report "Clocks lost synchronization"
                severity error;

        end loop;


        --------------------------------------------------
        -- SECOND SYNCHRONIZATION EXCHANGE
        --------------------------------------------------

        report "Starting second PTP exchange"
            severity note;

        start <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        start <= '0';

        -- Wait for another valid calculation
        wait until result_valid = '1' for 1500 ns;

        assert result_valid = '1'
            report "Second PTP exchange timed out"
            severity failure;

        wait for 1 ns;

        -- Network delay should remain unchanged
        assert delay = to_signed(200000, 65)
            report "Incorrect second network delay"
            severity error;

        -- Clocks should already be synchronized
        assert offset = to_signed(0, 65)
            report "Second exchange detected clock offset"
            severity error;

        -- Allow the second correction to occur
        wait until rising_edge(clk);
        wait for 1 ns;

        assert clock_error = to_signed(0, 65)
            report "Second correction introduced error"
            severity error;


        --------------------------------------------------
        -- FINAL SYNCHRONIZATION CHECK
        --------------------------------------------------

        for i in 1 to 10 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert master_time = slave_time
                report "Final synchronization check failed"
                severity error;

        end loop;

        report "Integrated PTP system tests completed"
            severity note;

        std.env.stop;

        wait;

    end process;

end architecture Behavioral;
