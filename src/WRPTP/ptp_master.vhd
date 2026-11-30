
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity ptp_master is

    port (
        clk          : in std_logic;
        reset        : in std_logic;

        -- Begin a new PTP synchronization exchange
        start        : in std_logic;

        -- Current master clock timestamp
        current_time : in unsigned(63 downto 0);

        -- Incoming Delay Request from slave
        delay_req_rx : in std_logic;

        -- Outgoing PTP message signals
        sync_tx       : out std_logic;
        follow_up_tx  : out std_logic;
        delay_resp_tx : out std_logic;

        -- Timestamp payloads
        t1_out : out unsigned(63 downto 0);
        t4_out : out unsigned(63 downto 0);

        -- Indicates completion of the exchange
        done : out std_logic
    );

end entity ptp_master;


architecture Behavioral of ptp_master is

    -- Define the master state machine
    type state_type is (
        IDLE,
        SEND_SYNC,
        SEND_FOLLOW_UP,
        WAIT_DELAY_REQ,
        SEND_DELAY_RESP,
        COMPLETE
    );

    signal state : state_type := IDLE;

    -- Internal timestamp registers
    signal t1_reg : unsigned(63 downto 0)
        := (others => '0');

    signal t4_reg : unsigned(63 downto 0)
        := (others => '0');

begin

    process(clk)
    begin

        if rising_edge(clk) then

            -- Active-low reset
            if reset = '0' then

                state <= IDLE;

                t1_reg <= (others => '0');
                t4_reg <= (others => '0');

                sync_tx       <= '0';
                follow_up_tx  <= '0';
                delay_resp_tx <= '0';
                done          <= '0';

            else

                -- Default outputs prevent continuous
                -- transmission of the same message
                sync_tx       <= '0';
                follow_up_tx  <= '0';
                delay_resp_tx <= '0';
                done          <= '0';

                case state is

                    -- Wait for a synchronization request
                    when IDLE =>

                        if start = '1' then

                            state <= SEND_SYNC;

                        end if;


                    -- Send Sync and record timestamp t1
                    when SEND_SYNC =>

                        sync_tx <= '1';
                        t1_reg <= current_time;

                        state <= SEND_FOLLOW_UP;


                    -- Send Follow Up containing t1
                    when SEND_FOLLOW_UP =>

                        follow_up_tx <= '1';

                        state <= WAIT_DELAY_REQ;


                    -- Wait for the slave's Delay Request
                    when WAIT_DELAY_REQ =>

                        if delay_req_rx = '1' then

                            -- Record reception timestamp t4
                            t4_reg <= current_time;

                            state <= SEND_DELAY_RESP;

                        end if;


                    -- Send Delay Response containing t4
                    when SEND_DELAY_RESP =>

                        delay_resp_tx <= '1';

                        state <= COMPLETE;


                    -- Indicate successful completion
                    when COMPLETE =>

                        done <= '1';

                        state <= IDLE;

                end case;

            end if;

        end if;

    end process;

    -- Output the stored timestamp values
    t1_out <= t1_reg;
    t4_out <= t4_reg;

end architecture Behavioral;
