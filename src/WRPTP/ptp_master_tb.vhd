
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_master_tb is
end entity ptp_master_tb;

architecture Simulation of ptp_master_tb is

    -- Simulation clock and reset
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';

    -- Master input signals
    signal start        : std_logic := '0';
    signal delay_req_rx : std_logic := '0';

    signal current_time : unsigned(63 downto 0)
        := (others => '0');

    -- Master message outputs
    signal sync_tx       : std_logic;
    signal follow_up_tx  : std_logic;
    signal delay_resp_tx : std_logic;

    -- Master timestamp outputs
    signal t1_out : unsigned(63 downto 0);
    signal t4_out : unsigned(63 downto 0);

    -- Exchange completion signal
    signal done : std_logic;

    -- 125 MHz clock period
    constant CLK_PERIOD : time := 8 ns;

begin

    -- Generate simulation clock
    clk <= not clk after CLK_PERIOD / 2;


    -- Instantiate the PTP master
    MASTER_INST : entity work.ptp_master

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

        -- TEST 1: Reset the master
        reset <= '0';
        wait for 16 ns;

        assert sync_tx = '0' and
               follow_up_tx = '0' and
               delay_resp_tx = '0' and
               done = '0'
            report "Test 1: Output reset failed"
            severity error;

        assert t1_out = to_unsigned(0, 64) and
               t4_out = to_unsigned(0, 64)
            report "Test 1: Timestamp reset failed"
            severity error;


        -- TEST 2: Start the PTP exchange
        reset <= '1';
        start <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        start <= '0';

        assert sync_tx = '0'
            report "Test 2: Premature Sync transmission"
            severity error;


        -- TEST 3: Send Sync and capture t1
        current_time <= to_unsigned(1000000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        assert sync_tx = '1'
            report "Test 3: Sync transmission failed"
            severity error;

        assert t1_out = to_unsigned(1000000, 64)
            report "Test 3: Incorrect t1 timestamp"
            severity error;


        -- TEST 4: Send Follow Up containing t1
        current_time <= to_unsigned(1008000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        assert follow_up_tx = '1'
            report "Test 4: Follow Up failed"
            severity error;

        assert sync_tx = '0'
            report "Test 4: Sync signal did not clear"
            severity error;

        assert t1_out = to_unsigned(1000000, 64)
            report "Test 4: Stored t1 changed"
            severity error;


        -- TEST 5: Wait for the slave's Delay Request
        for i in 1 to 5 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert sync_tx = '0' and
                   follow_up_tx = '0' and
                   delay_resp_tx = '0' and
                   done = '0'
                report "Test 5: Unexpected transmission"
                severity error;

        end loop;


        -- TEST 6: Receive Delay Request and capture t4
        current_time <= to_unsigned(2100000, 64);
        delay_req_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        delay_req_rx <= '0';

        assert t4_out = to_unsigned(2100000, 64)
            report "Test 6: Incorrect t4 timestamp"
            severity error;

        assert delay_resp_tx = '0'
            report "Test 6: Premature Delay Response"
            severity error;


        -- TEST 7: Send Delay Response containing t4
        current_time <= to_unsigned(2108000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        assert delay_resp_tx = '1'
            report "Test 7: Delay Response failed"
            severity error;

        assert t4_out = to_unsigned(2100000, 64)
            report "Test 7: Stored t4 changed"
            severity error;


        -- TEST 8: Complete the PTP exchange
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '1'
            report "Test 8: Completion signal failed"
            severity error;

        assert delay_resp_tx = '0'
            report "Test 8: Delay Response did not clear"
            severity error;


        -- TEST 9: Verify return to IDLE
        wait until rising_edge(clk);
        wait for 1 ns;

        assert done = '0' and
               sync_tx = '0' and
               follow_up_tx = '0' and
               delay_resp_tx = '0'
            report "Test 9: Return to IDLE failed"
            severity error;


        -- End simulation
        report "PTP master tests completed"
            severity note;

        std.env.stop;
        wait;

    end process;

end architecture Simulation;
