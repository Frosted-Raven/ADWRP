
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_slave_tb is
end entity ptp_slave_tb;

architecture Simulation of ptp_slave_tb is

    -- Simulation clock and reset
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';

    -- Simulated slave clock timestamp
    signal current_time : unsigned(63 downto 0)
        := (others => '0');

    -- Incoming messages from simulated master
    signal sync_rx       : std_logic := '0';
    signal follow_up_rx  : std_logic := '0';
    signal delay_resp_rx : std_logic := '0';

    -- Incoming timestamp payloads
    signal t1_in : unsigned(63 downto 0)
        := (others => '0');

    signal t4_in : unsigned(63 downto 0)
        := (others => '0');

    -- Outgoing Delay Request
    signal delay_req_tx : std_logic;

    -- Timestamp outputs for PTP calculator
    signal t1_out : unsigned(63 downto 0);
    signal t2_out : unsigned(63 downto 0);
    signal t3_out : unsigned(63 downto 0);
    signal t4_out : unsigned(63 downto 0);

    -- Indicates all timestamps are ready
    signal data_valid : std_logic;

    -- 125 MHz clock period
    constant CLK_PERIOD : time := 8 ns;

begin

    -- Generate simulation clock
    clk <= not clk after CLK_PERIOD / 2;


    -- Instantiate the PTP slave
    SLAVE_INST : entity work.ptp_slave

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

        -- TEST 1: Reset the slave
        reset <= '0';
        wait for 16 ns;

        assert delay_req_tx = '0' and
               data_valid = '0'
            report "Test 1: Output reset failed"
            severity error;

        assert t1_out = to_unsigned(0, 64) and
               t2_out = to_unsigned(0, 64) and
               t3_out = to_unsigned(0, 64) and
               t4_out = to_unsigned(0, 64)
            report "Test 1: Timestamp reset failed"
            severity error;

        reset <= '1';


        -- TEST 2: Receive Sync and capture t2
        current_time <= to_unsigned(1300000, 64);
        sync_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        sync_rx <= '0';

        assert t2_out = to_unsigned(1300000, 64)
            report "Test 2: Incorrect t2 timestamp"
            severity error;

        assert delay_req_tx = '0' and
               data_valid = '0'
            report "Test 2: Premature output"
            severity error;


        -- TEST 3: Receive Follow Up containing t1
        t1_in <= to_unsigned(1000000, 64);
        follow_up_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        follow_up_rx <= '0';

        assert t1_out = to_unsigned(1000000, 64)
            report "Test 3: Incorrect t1 timestamp"
            severity error;

        assert delay_req_tx = '0' and
               data_valid = '0'
            report "Test 3: Premature output"
            severity error;


        -- TEST 4: Send Delay Request and capture t3
        current_time <= to_unsigned(2000000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        assert delay_req_tx = '1'
            report "Test 4: Delay Request failed"
            severity error;

        assert t3_out = to_unsigned(2000000, 64)
            report "Test 4: Incorrect t3 timestamp"
            severity error;


        -- TEST 5: Wait for master's Delay Response
        for i in 1 to 5 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert delay_req_tx = '0' and
                   data_valid = '0'
                report "Test 5: Unexpected output"
                severity error;

        end loop;


        -- TEST 6: Receive Delay Response containing t4
        t4_in <= to_unsigned(2100000, 64);
        delay_resp_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        delay_resp_rx <= '0';

        assert t4_out = to_unsigned(2100000, 64)
            report "Test 6: Incorrect t4 timestamp"
            severity error;

        assert data_valid = '0'
            report "Test 6: Premature data_valid"
            severity error;


        -- TEST 7: Verify completion of exchange
        wait until rising_edge(clk);
        wait for 1 ns;

        assert data_valid = '1'
            report "Test 7: data_valid failed"
            severity error;

        -- Verify all four timestamps were retained
        assert t1_out = to_unsigned(1000000, 64) and
               t2_out = to_unsigned(1300000, 64) and
               t3_out = to_unsigned(2000000, 64) and
               t4_out = to_unsigned(2100000, 64)
            report "Test 7: Final timestamps incorrect"
            severity error;


        -- TEST 8: Verify return to waiting state
        wait until rising_edge(clk);
        wait for 1 ns;

        assert data_valid = '0' and
               delay_req_tx = '0'
            report "Test 8: Outputs did not clear"
            severity error;

        -- Send another Sync to verify readiness
        current_time <= to_unsigned(3000000, 64);
        sync_rx <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        sync_rx <= '0';

        assert t2_out = to_unsigned(3000000, 64)
            report "Test 8: New Sync was not accepted"
            severity error;


        -- End simulation
        report "PTP slave tests completed"
            severity note;

        std.env.stop;
        wait;

    end process;

end architecture Simulation;
