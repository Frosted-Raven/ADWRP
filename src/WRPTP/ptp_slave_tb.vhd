
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_slave_tb is
end entity ptp_slave_tb;

architecture Behavioral of ptp_slave_tb is

    -- Clock and reset signals
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';

    -- Simulated slave clock time
    signal current_time : unsigned(63 downto 0)
        := (others => '0');

    -- Incoming PTP messages
    signal sync_rx       : std_logic := '0';
    signal follow_up_rx  : std_logic := '0';
    signal delay_resp_rx : std_logic := '0';

    -- Timestamp payloads from master
    signal t1_in : unsigned(63 downto 0)
        := (others => '0');

    signal t4_in : unsigned(63 downto 0)
        := (others => '0');

    -- Outgoing Delay Request
    signal delay_req_tx : std_logic;

    -- Collected timestamps
    signal t1_out : unsigned(63 downto 0);
    signal t2_out : unsigned(63 downto 0);
    signal t3_out : unsigned(63 downto 0);
    signal t4_out : unsigned(63 downto 0);

    signal data_valid : std_logic;

begin

    -- Generate a 125 MHz clock (8 ns period)
    clk <= not clk after 4 ns;

    -- Instantiate the PTP slave
    DUT : entity work.ptp_slave
        port map (
            clk           => clk,
            reset         => reset,
            current_time  => current_time,
            sync_rx       => sync_rx,
            follow_up_rx  => follow_up_rx,
            delay_resp_rx => delay_resp_rx,
            t1_in         => t1_in,
            t4_in         => t4_in,
            delay_req_tx  => delay_req_tx,
            t1_out        => t1_out,
            t2_out        => t2_out,
            t3_out        => t3_out,
            t4_out        => t4_out,
            data_valid    => data_valid
        );

    stimulus : process
    begin

        -- Initialize the slave
        reset <= '0';
        wait for 16 ns;
        reset <= '1';

        -- Simulate receiving Sync from master
        current_time <= to_unsigned(1300000, 64);
        sync_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        sync_rx <= '0';

        -- Verify reception timestamp t2
        assert t2_out = to_unsigned(1300000, 64)
            report "Incorrect t2 timestamp"
            severity error;

        -- Simulate receiving Follow Up containing t1
        t1_in <= to_unsigned(1000000, 64);
        follow_up_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        follow_up_rx <= '0';

        -- Verify received timestamp t1
        assert t1_out = to_unsigned(1000000, 64)
            report "Incorrect t1 timestamp"
            severity error;

        -- Delay Request should be asserted before
        -- the rising edge that captures t3
        assert delay_req_tx = '1'
            report "Delay Request transmission failed"
            severity error;

        -- Supply the expected transmission timestamp
        current_time <= to_unsigned(2000000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        -- Verify transmission timestamp t3
        assert t3_out = to_unsigned(2000000, 64)
            report "Incorrect t3 timestamp"
            severity error;

        -- Verify Delay Request clears after transmission
        assert delay_req_tx = '0'
            report "Delay Request did not clear"
            severity error;

        -- Simulate waiting for Delay Response
        for i in 1 to 5 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert data_valid = '0'
                report "Premature data valid signal"
                severity error;

            assert delay_req_tx = '0'
                report "Unexpected Delay Request"
                severity error;

        end loop;

        -- Simulate receiving Delay Response containing t4
        t4_in <= to_unsigned(2100000, 64);
        delay_resp_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        delay_resp_rx <= '0';

        -- Verify received timestamp t4
        assert t4_out = to_unsigned(2100000, 64)
            report "Incorrect t4 timestamp"
            severity error;

        -- Wait for synchronization exchange completion
        wait until rising_edge(clk);
        wait for 1 ns;

        assert data_valid = '1'
            report "Data valid signal failed"
            severity error;

        -- Verify all four timestamps are retained
        assert t1_out = to_unsigned(1000000, 64)
            and t2_out = to_unsigned(1300000, 64)
            and t3_out = to_unsigned(2000000, 64)
            and t4_out = to_unsigned(2100000, 64)
            report "Incorrect final timestamp values"
            severity error;

        -- Verify data valid clears
        wait until rising_edge(clk);
        wait for 1 ns;

        assert data_valid = '0'
            report "Data valid did not clear"
            severity error;

        -- Verify slave is ready for another exchange
        current_time <= to_unsigned(3000000, 64);
        sync_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        sync_rx <= '0';

        assert t2_out = to_unsigned(3000000, 64)
            report "Slave failed to restart"
            severity error;

        report "PTP slave tests completed"
            severity note;

        std.env.stop;

        wait;

    end process;

end architecture Behavioral;
