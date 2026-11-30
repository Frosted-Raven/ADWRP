
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity network_delay is

    generic (

        -- Number of clock cycles to delay a message
        DELAY_CYCLES : positive := 25

    );

    port (

        clk   : in std_logic;
        reset : in std_logic;

        -- Incoming message and timestamp payload
        message_in : in std_logic;
        payload_in : in unsigned(63 downto 0);

        -- Delayed message and timestamp payload
        message_out : out std_logic;
        payload_out : out unsigned(63 downto 0)

    );

end entity network_delay;


architecture Behavioral of network_delay is

    -- Define an array for timestamp payloads
    type payload_array is array (natural range <>)
        of unsigned(63 downto 0);

    -- Shift register for message signals
    signal message_pipe :
        std_logic_vector(0 to DELAY_CYCLES - 1)
        := (others => '0');

    -- Shift register for timestamp payloads
    signal payload_pipe :
        payload_array(0 to DELAY_CYCLES - 1)
        := (others => (others => '0'));

begin

    process(clk)
    begin

        if rising_edge(clk) then

            -- Active-low reset
            if reset = '0' then

                -- Clear both shift registers
                message_pipe <= (others => '0');

                payload_pipe <=
                    (others => (others => '0'));

            else

                -- Load incoming message into first stage
                message_pipe(0) <= message_in;

                -- Load corresponding timestamp payload
                payload_pipe(0) <= payload_in;


                -- Shift data through remaining stages
                for i in 1 to DELAY_CYCLES - 1 loop

                    message_pipe(i) <= message_pipe(i - 1);

                    payload_pipe(i) <= payload_pipe(i - 1);

                end loop;

            end if;

        end if;

    end process;


    -- Output message from final pipeline stage
    message_out <= message_pipe(DELAY_CYCLES - 1);

    -- Output corresponding timestamp payload
    payload_out <= payload_pipe(DELAY_CYCLES - 1);

end architecture Behavioral;
