
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity local_clock_tb is
end entity local_clock_tb;

architecture Simulation of local_clock_tb is

    -- Simulation clock and reset
    signal clk   : std_logic := '0';
    signal reset : std_logic := '0';

    -- Master and slave timestamps
    signal master_time : unsigned(63 downto 0);
    signal slave_time  : unsigned(63 downto 0);

    -- Slave clock correction signals
    signal adjust_valid : std_logic := '0';
    signal offset : signed(64 downto 0)
        := (others => '0');

    -- Difference between slave and master
    signal clock_error : signed(64 downto 0);

    -- 125 MHz clock period
    constant CLK_PERIOD : time := 8 ns;

begin

    -- Generate simulation clock
    clk <= not clk after CLK_PERIOD / 2;


    -- Instantiate the master clock
    MASTER_CLOCK : entity work.local_clock

        generic map (
            TICK_PS         => 8000,
            INITIAL_TIME_PS => 0
        )

        port map (
            clk          => clk,
            reset        => reset,
            adjust_valid => '0',
            offset       => (others => '0'),
            timestamp    => master_time
        );


    -- Instantiate the slave clock
    SLAVE_CLOCK : entity work.local_clock

        generic map (
            TICK_PS         => 8000,
            INITIAL_TIME_PS => 100000
        )

        port map (
            clk          => clk,
            reset        => reset,
            adjust_valid => adjust_valid,
            offset       => offset,
            timestamp    => slave_time
        );


    -- Calculate the difference between clocks
    clock_error <= signed(resize(slave_time, 65))
                 - signed(resize(master_time, 65));


    stimulus : process
    begin

        -- Reset both clocks
        reset <= '0';
        wait for 16 ns;


        -- TEST 1: Verify initial timestamps
        assert master_time = to_unsigned(0, 64)
            report "Test 1: Master reset failed"
            severity error;

        assert slave_time = to_unsigned(100000, 64)
            report "Test 1: Slave reset failed"
            severity error;


        -- Release reset
        reset <= '1';


        -- Allow both clocks to increment
        for i in 1 to 5 loop

            wait until rising_edge(clk);
            wait for 1 ns;

        end loop;


        -- TEST 2: Verify normal clock operation
        assert master_time = to_unsigned(40000, 64)
            report "Test 2: Master increment failed"
            severity error;

        assert slave_time = to_unsigned(140000, 64)
            report "Test 2: Slave increment failed"
            severity error;

        assert clock_error = to_signed(100000, 65)
            report "Test 2: Incorrect clock error"
            severity error;


        -- TEST 3: Apply clock correction
        offset <= to_signed(100000, 65);
        adjust_valid <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        adjust_valid <= '0';


        -- Verify synchronization
        assert master_time = slave_time
            report "Test 3: Synchronization failed"
            severity error;

        assert clock_error = to_signed(0, 65)
            report "Test 3: Clock error is not zero"
            severity error;


        -- TEST 4: Verify clocks remain synchronized
        for i in 1 to 5 loop

            wait until rising_edge(clk);
            wait for 1 ns;

            assert master_time = slave_time
                report "Test 4: Synchronization lost"
                severity error;

        end loop;


        -- End simulation
        report "Local clock tests completed"
            severity note;

        std.env.stop;
        wait;

    end process;

end architecture Simulation;
