
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_slave is

    port (
        clk          : in std_logic;
        reset        : in std_logic;

        -- Current slave clock timestamp
        current_time : in unsigned(63 downto 0);

        -- Incoming PTP messages
        sync_rx       : in std_logic;
        follow_up_rx  : in std_logic;
        delay_resp_rx : in std_logic;

        -- Timestamps received from the master
        t1_in : in unsigned(63 downto 0);
        t4_in : in unsigned(63 downto 0);

        -- Outgoing Delay Request
        delay_req_tx : out std_logic;

        -- Collected timestamps for PTP calculator
        t1_out : out unsigned(63 downto 0);
        t2_out : out unsigned(63 downto 0);
        t3_out : out unsigned(63 downto 0);
        t4_out : out unsigned(63 downto 0);

        -- Indicates all timestamps are ready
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

    -- Assert Delay Request before the rising edge that captures t3 and transfers the message
    delay_req_tx <= '1'
        when state = SEND_DELAY_REQ and reset = '1'
        else '0';


    process(clk)
    begin

        if rising_edge(clk) then

            -- Active-low reset
            if reset = '0' then

                state <= WAIT_SYNC;

                t1_reg <= (others => '0');
                t2_reg <= (others => '0');
                t3_reg <= (others => '0');
                t4_reg <= (others => '0');

                data_valid <= '0';

            else

                -- Default data valid signal
                data_valid <= '0';

                case state is

                    -- Wait for Sync from the master
                    when WAIT_SYNC =>

                        if sync_rx = '1' then

                            -- Capture reception timestamp t2
                            t2_reg <= current_time;

                            state <= WAIT_FOLLOW_UP;

                        end if;


                    -- Receive timestamp t1 from master
                    when WAIT_FOLLOW_UP =>

                        if follow_up_rx = '1' then

                            t1_reg <= t1_in;

                            state <= SEND_DELAY_REQ;

                        end if;


                    -- Capture t3 when the network
                    -- accepts the Delay Request
                    when SEND_DELAY_REQ =>

                        t3_reg <= current_time;

                        state <= WAIT_DELAY_RESP;


                    -- Wait for timestamp t4 from master
                    when WAIT_DELAY_RESP =>

                        if delay_resp_rx = '1' then

                            t4_reg <= t4_in;

                            state <= COMPLETE;

                        end if;


                    -- All four timestamps are available
                    when COMPLETE =>

                        data_valid <= '1';

                        state <= WAIT_SYNC;

                end case;

            end if;

        end if;

    end process;

    -- Send stored timestamps to the PTP calculator
    t1_out <= t1_reg;
    t2_out <= t2_reg;
    t3_out <= t3_reg;
    t4_out <= t4_reg;

end architecture Behavioral;
