
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity network_delay_tb is
end entity network_delay_tb;

architecture Simulation of network_delay_tb is

    -- Simulation clock and reset
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';

    -- Shared input message and payload
    signal message_in : std_logic := '0';

    signal payload_in : unsigned(63 downto 0)
        := (others => '0');

    -- Outputs from five-stage pipeline
    signal message_out_5 : std_logic;
    signal payload_out_5 : unsigned(63 downto 0);

    -- Outputs from three-stage pipeline
    signal message_out_3 : std_logic;
    signal payload_out_3 : unsigned(63 downto 0);

    -- 125 MHz clock period
    constant CLK_PERIOD : time := 8 ns;

begin

    -- Generate simulation clock
    clk <= not clk after CLK_PERIOD / 2;


    -- Instantiate five-cycle network delay
    LINK_5 : entity work.network_delay

        generic map (
            DELAY_CYCLES => 5
        )

        port map (
            clk         => clk,
            reset       => reset,
            message_in  => message_in,
            payload_in  => payload_in,
            message_out => message_out_5,
            payload_out => payload_out_5
        );


    -- Instantiate three-cycle network delay
    LINK_3 : entity work.network_delay

        generic map (
            DELAY_CYCLES => 3
        )

        port map (
            clk         => clk,
            reset       => reset,
            message_in  => message_in,
            payload_in  => payload_in,
            message_out => message_out_3,
            payload_out => payload_out_3
        );


    stimulus : process
    begin

        -- TEST 1: Reset both pipelines
        reset <= '0';
        wait for 16 ns;

        assert message_out_5 = '0' and
               message_out_3 = '0'
            report "Test 1: Message reset failed"
            severity error;

        assert payload_out_5 = to_unsigned(0, 64) and
               payload_out_3 = to_unsigned(0, 64)
            report "Test 1: Payload reset failed"
            severity error;

        reset <= '1';


        -- TEST 2: Send first message
        message_in <= '1';
        payload_in <= to_unsigned(1000000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;


        -- TEST 3: Send second consecutive message
        payload_in <= to_unsigned(2100000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        message_in <= '0';
        payload_in <= (others => '0');

        assert message_out_5 = '0' and
               message_out_3 = '0'
            report "Test 3: Premature message arrival"
            severity error;


        -- TEST 4: First message exits three-stage link
        wait until rising_edge(clk);
        wait for 1 ns;

        assert message_out_3 = '1' and
               payload_out_3 = to_unsigned(1000000, 64)
            report "Test 4: First three-stage message failed"
            severity error;

        assert message_out_5 = '0'
            report "Test 4: Five-stage message arrived early"
            severity error;


        -- Second message exits three-stage link
        wait until rising_edge(clk);
        wait for 1 ns;

        assert message_out_3 = '1' and
               payload_out_3 = to_unsigned(2100000, 64)
            report "Test 4: Second three-stage message failed"
            severity error;

        assert message_out_5 = '0'
            report "Test 4: Five-stage message arrived early"
            severity error;


        -- TEST 5: First message exits five-stage link
        wait until rising_edge(clk);
        wait for 1 ns;

        assert message_out_5 = '1' and
               payload_out_5 = to_unsigned(1000000, 64)
            report "Test 5: First five-stage message failed"
            severity error;

        assert message_out_3 = '0'
            report "Test 5: Three-stage output did not clear"
            severity error;


        -- Second message exits five-stage link
        wait until rising_edge(clk);
        wait for 1 ns;

        assert message_out_5 = '1' and
               payload_out_5 = to_unsigned(2100000, 64)
            report "Test 5: Second five-stage message failed"
            severity error;


        -- TEST 6: Verify pipeline outputs clear
        wait until rising_edge(clk);
        wait for 1 ns;

        assert message_out_5 = '0' and
               message_out_3 = '0'
            report "Test 6: Message outputs did not clear"
            severity error;

        assert payload_out_5 = to_unsigned(0, 64) and
               payload_out_3 = to_unsigned(0, 64)
            report "Test 6: Payload outputs did not clear"
            severity error;


        -- TEST 7: Reset while a message is in transit
        message_in <= '1';
        payload_in <= to_unsigned(3000000, 64);

        wait until rising_edge(clk);
        wait for 1 ns;

        message_in <= '0';
        payload_in <= (others => '0');

        -- Reset before the message reaches either output
        reset <= '0';

        wait until rising_edge(clk);
        wait for 1 ns;

        assert message_out_5 = '0' and
               message_out_3 = '0'
            report "Test 7: Reset during transmission failed"
            severity error;

        reset <= '1';


        -- Verify the interrupted message never arrives
        for i in 1 to 6 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert message_out_5 = '0' and
                   message_out_3 = '0'
                report "Test 7: Old message survived reset"
                severity error;

            assert payload_out_5 = to_unsigned(0, 64) and
                   payload_out_3 = to_unsigned(0, 64)
                report "Test 7: Old payload survived reset"
                severity error;

        end loop;


        -- End simulation
        report "Network delay tests completed"
            severity note;

        std.env.stop;
        wait;

    end process;

end architecture Simulation;
