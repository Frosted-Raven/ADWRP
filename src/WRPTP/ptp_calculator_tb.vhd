
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_calculator_tb is
end entity ptp_calculator_tb;

architecture Simulation of ptp_calculator_tb is

    signal clk        : std_logic := '0';
    signal reset      : std_logic := '0';
    signal data_valid : std_logic := '0';

    -- Input timestamps
    signal t1 : unsigned(63 downto 0) := (others => '0');
    signal t2 : unsigned(63 downto 0) := (others => '0');
    signal t3 : unsigned(63 downto 0) := (others => '0');
    signal t4 : unsigned(63 downto 0) := (others => '0');

    -- Calculator outputs
    signal delay        : signed(64 downto 0);
    signal offset       : signed(64 downto 0);
    signal result_valid : std_logic;

    -- 125 MHz clock period
    constant CLK_PERIOD : time := 8 ns;

begin

    -- Instantiate the PTP calculator
    DUT : entity work.ptp_calculator
        port map (
            clk          => clk,
            reset        => reset,
            data_valid   => data_valid,
            t1           => t1,
            t2           => t2,
            t3           => t3,
            t4           => t4,
            delay        => delay,
            offset       => offset,
            result_valid => result_valid
        );

    -- Generate the simulation clock
    clk <= not clk after CLK_PERIOD / 2;

    stimulus : process
    begin

        -- Reset the calculator
        reset <= '0';
        wait for 16 ns;
        reset <= '1';

        -- TEST 1: Slave is ahead by 100 ns
        t1 <= to_unsigned(1000000, 64);
        t2 <= to_unsigned(1300000, 64);
        t3 <= to_unsigned(2000000, 64);
        t4 <= to_unsigned(2100000, 64);

        data_valid <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        data_valid <= '0';

        assert delay = to_signed(200000, 65)
            report "Test 1: Incorrect delay"
            severity error;

        assert offset = to_signed(100000, 65)
            report "Test 1: Incorrect offset"
            severity error;

        assert result_valid = '1'
            report "Test 1: Result not valid"
            severity error;

        wait for 20 ns;


        -- TEST 2: Slave is behind by 100 ns
        t1 <= to_unsigned(1000000, 64);
        t2 <= to_unsigned(1100000, 64);
        t3 <= to_unsigned(2000000, 64);
        t4 <= to_unsigned(2300000, 64);

        data_valid <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        data_valid <= '0';

        assert delay = to_signed(200000, 65)
            report "Test 2: Incorrect delay"
            severity error;

        assert offset = to_signed(-100000, 65)
            report "Test 2: Incorrect offset"
            severity error;

        assert result_valid = '1'
            report "Test 2: Result not valid"
            severity error;

        wait for 20 ns;


        -- TEST 3: Clocks are synchronized
        t1 <= to_unsigned(1000000, 64);
        t2 <= to_unsigned(1200000, 64);
        t3 <= to_unsigned(2000000, 64);
        t4 <= to_unsigned(2200000, 64);

        data_valid <= '1';

        wait until rising_edge(clk);
        wait for 1 ns;

        data_valid <= '0';

        assert delay = to_signed(200000, 65)
            report "Test 3: Incorrect delay"
            severity error;

        assert offset = to_signed(0, 65)
            report "Test 3: Incorrect offset"
            severity error;

        assert result_valid = '1'
            report "Test 3: Result not valid"
            severity error;

        wait for 20 ns;

        -- End simulation
        report "PTP calculator tests completed"
            severity note;

        std.env.stop;
        wait;

    end process;

end architecture Simulation;
