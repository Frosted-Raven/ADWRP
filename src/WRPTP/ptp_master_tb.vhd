
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_master_tb is
end entity ptp_master_tb;

architecture Behavioral of ptp_master_tb is

    -- Clock and control signals
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';
    signal start : std_logic := '0';

    -- Simulated master clock time
    signal current_time : unsigned(63 downto 0)
        := (others => '0');

    -- Incoming message
    signal delay_req_rx : std_logic := '0';

    -- Outgoing messages
    signal sync_tx       : std_logic;
    signal follow_up_tx  : std_logic;
    signal delay_resp_tx : std_logic;

    -- Captured timestamps
    signal t1_out : unsigned(63 downto 0);
    signal t4_out : unsigned(63 downto 0);

    signal done : std_logic;

begin

    -- Generate a 125 MHz clock (8 ns period)
    clk <= not clk after 4 ns;

    -- Instantiate the PTP master
    DUT : entity work.ptp_master
        port map (
            clk           => clk,
            reset         => reset,
            start         => start,
            current_time  => current_time,
            delay_req_rx  => delay_req_rx,
            sync_tx       => sync_tx,
            follow_up_tx  => follow_up_tx,
            delay_resp_tx => delay_resp_tx,
            t1_out        => t1_out,
            t4_out        => t4_out,
            done          => done
        );

    stimulus : process
    begin

        -- Initialize the master
        reset <= '0';
        wait for 16 ns;

        reset <= '1';
        start <= '1';

        -- Request a synchronization exchange
        wait until rising_edge(clk);
        wait for 1 ns;

        start <= '0';

        -- Sync should be asserted before capture
        assert sync_tx = '1'
            report "Sync transmission failed"
            severity error;

        -- Supply the expected t1 timestamp
        current_time <= to_unsigned(1000000, 64);

        -- Capture t1 on the transmission edge
        wait until rising_edge(clk);
        wait for 1 ns;

        assert t1_out = to_unsigned(1000000, 64)
            report "Incorrect t1 timestamp"
            severity error;

        assert sync_tx = '0'
            report "Sync signal did not clear"
            severity error;

        assert follow_up_tx = '1'
            report "Follow Up transmission failed"
            severity error;

        -- Change current time to verify t1 is retained
        current_time <= to_unsigned(1008000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        assert follow_up_tx = '0'
            report "Follow Up signal did not clear"
            severity error;

        assert t1_out = to_unsigned(1000000, 64)
            report "Stored t1 timestamp changed"
            severity error;

        -- Simulate waiting for the slave's request
        for i in 1 to 5 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert delay_resp_tx = '0'
                report "Premature Delay Response"
                severity error;

            assert done = '0'
                report "Premature completion"
                severity error;

        end loop;

        -- Simulate receiving Delay Request
        current_time <= to_unsigned(2100000, 64);
        delay_req_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        delay_req_rx <= '0';

        -- Verify reception timestamp t4
        assert t4_out = to_unsigned(2100000, 64)
            report "Incorrect t4 timestamp"
            severity error;

        assert delay_resp_tx = '1'
            report "Delay Response transmission failed"
            severity error;

        current_time <= to_unsigned(2108000, 64);

        -- Complete Delay Response transmission
        wait until rising_edge(clk);
        wait for 1 ns;

        assert delay_resp_tx = '0'
            report "Delay Response did not clear"
            severity error;

        assert t4_out = to_unsigned(2100000, 64)
            report "Stored t4 timestamp changed"
            severity error;

        -- Verify completion signal
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '1'
            report "Completion signal failed"
            severity error;

        -- Verify completion signal clears
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '0'
            report "Completion signal did not clear"
            severity error;

        report "PTP master tests completed"
            severity note;

        std.env.stop;

        wait;

    end process;

end architecture Behavioral;
