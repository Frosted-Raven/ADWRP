
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_slave is

    port (
        clk   : in std_logic;
        reset : in std_logic;

        -- Current slave clock timestamp
        current_time : in unsigned(63 downto 0);

        -- Incoming PTP messages from master
        sync_rx       : in std_logic;
        follow_up_rx  : in std_logic;
        delay_resp_rx : in std_logic;

        -- Incoming timestamp payloads
        t1_in : in unsigned(63 downto 0);
        t4_in : in unsigned(63 downto 0);

        -- Outgoing Delay Request to master
        delay_req_tx : out std_logic;

        -- Four timestamps for PTP calculator
        t1_out : out unsigned(63 downto 0);
        t2_out : out unsigned(63 downto 0);
        t3_out : out unsigned(63 downto 0);
        t4_out : out unsigned(63 downto 0);

        -- Indicates all four timestamps are ready
        data_valid : out std_logic
    );

end entity ptp_slave;


architecture Behavioral of ptp_slave is

    -- Define the slave state machine
    type state_type is (
        WAIT_SYNC,
        WAIT_FOLLOW_UP,
        SEND_DELAY_REQ,
        WAIT_DELAY_RESP,
        COMPLETE
    );

    signal state : state_type := WAIT_SYNC;

    -- Internal timestamp registers
    signal t1_reg : unsigned(63 downto 0)
        := (others => '0');

    signal t2_reg : unsigned(63 downto 0)
        := (others => '0');

    signal t3_reg : unsigned(63 downto 0)
        := (others => '0');

    signal t4_reg : unsigned(63 downto 0)
        := (others => '0');

begin

    process(clk)
    begin

        if rising_edge(clk) then

            -- Active-low reset
            if reset = '0' then

                state <= WAIT_SYNC;

                -- Clear all timestamp registers
                t1_reg <= (others => '0');
                t2_reg <= (others => '0');
                t3_reg <= (others => '0');
                t4_reg <= (others => '0');

                delay_req_tx <= '0';
                data_valid   <= '0';

            else

                -- Default outputs create single-cycle pulses
                delay_req_tx <= '0';
                data_valid   <= '0';

                case state is

                    -- Wait for Sync from master
                    when WAIT_SYNC =>

                        if sync_rx = '1' then

                            -- Capture reception timestamp t2
                            t2_reg <= current_time;

                            state <= WAIT_FOLLOW_UP;

                        end if;


                    -- Wait for Follow Up containing t1
                    when WAIT_FOLLOW_UP =>

                        if follow_up_rx = '1' then

                            -- Store master's Sync timestamp
                            t1_reg <= t1_in;

                            state <= SEND_DELAY_REQ;

                        end if;


                    -- Send Delay Request to master
                    when SEND_DELAY_REQ =>

                        delay_req_tx <= '1';

                        -- Capture transmission timestamp t3
                        t3_reg <= current_time;

                        state <= WAIT_DELAY_RESP;


                    -- Wait for Delay Response containing t4
                    when WAIT_DELAY_RESP =>

                        if delay_resp_rx = '1' then

                            -- Store master's reception timestamp
                            t4_reg <= t4_in;

                            state <= COMPLETE;

                        end if;


                    -- All four timestamps are available
                    when COMPLETE =>

                        -- Trigger the PTP calculator
                        data_valid <= '1';

                        -- Prepare for the next exchange
                        state <= WAIT_SYNC;

                end case;

            end if;

        end if;

    end process;

    -- Connect timestamp registers to outputs
    t1_out <= t1_reg;
    t2_out <= t2_reg;
    t3_out <= t3_reg;
    t4_out <= t4_reg;

end architecture Behavioral;
