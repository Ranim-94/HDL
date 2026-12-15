----------------------------------------------------------------------------------

-- Naming convention used for the internal signals:
--   *_r : "registered"    = Q output of an input flip-flop
--   *_c : "combinational" = result of the logic, D input of an output flip-flop

----------------------------------------------------------------------------------

entity thermo_en is

port(

-- NEW in part 3: clock and reset are just 2 more input ports
clk   : in bit;
reset : in bit;   -- active high, asynchron

-- Input : 3 input in total
--  - 2 (7 bit vec) 
--  - and 1 bit
temp_current,temp_desired: in bit_vector(6 downto 0);
select_disp: in bit;
sw_cool,sw_heat: in bit; -- sw for switches

-- output
temp_disp: out bit_vector(6 downto 0);
ac, furnace: out bit

); -- End port

end thermo_en; -- End entity

architecture behav_thermo of thermo_en is

-- Rule: the architecture "Behavioral" must be assoicated to some entity
    -- in this case the entity is "thermo_en"

 -- ===== Internal Signals =====

    -- Q side of the INPUT flip-flops (registered copies of the input ports)
    signal temp_current_r, temp_desired_r : bit_vector(6 downto 0);
    signal select_disp_r                  : bit;
    signal sw_cool_r, sw_heat_r           : bit;

    -- D side of the OUTPUT flip-flops (what the combinational logic computes)
    signal temp_disp_c : bit_vector(6 downto 0);
    signal ac_c, furnace_c : bit;


begin -- start of architecture "behav_thermo"


-- ======================  Input Registers ======================
    -- One clocked process = one D-FF per input bit (7+7+1+1+1 = 17 FFs)
    -- Same template as the Johnson counter JCNT_CLOCK process in the report

INPUT_REG: process(clk, reset) 
-- Here I read my inputs ports to input registers
-- We do this so we can use our registers, otherwise
-- synthesis will remove them
    begin
        if reset = '1' then -- reset has priority (1st in the if chain)

            temp_current_r <= (others => '0');
            temp_desired_r <= (others => '0');
            select_disp_r  <= '0';
            sw_cool_r      <= '0';
            sw_heat_r      <= '0';
        
        elsif clk'event and clk = '1' then     -- rising edge: sample the ports
            temp_current_r <= temp_current;
            temp_desired_r <= temp_desired;
            select_disp_r  <= select_disp;
            sw_cool_r      <= sw_cool;
            sw_heat_r      <= sw_heat;

        end if;

    end process; -- END process "INPUT_REG"

-- Working with our logic blocks: "DISPLAY" and "TEMPRATURE"
-- We keep the logic the same, only 2 things changed since we are working with registers:
    --   1) it READS the registered signals (*_r) instead of the ports
    --   2) it WRITES the internal signals (*_c) instead of the output ports

DISPLAY: process(select_disp_r,
            temp_current_r,temp_desired_r)

            begin 

                if select_disp_r = '1' then
                    temp_disp_c <= temp_current_r;

                else
                    temp_disp_c <= temp_desired_r;
                end if;

            end process; -- END process DISPLAY    


-- ====================== Part 2: AC and Furnace ======================

    -- Adding 'AC' and 'Furnace' functionality according to conditions

TEMPRATURE: process(sw_cool_r,sw_heat_r,
            temp_current_r,temp_desired_r)

        begin

        -- set default values: AC and Furnace in OFF state (must come BEFORE the ifs)
        -- !!! must be INSIDE the process: outside it, they become concurrent
        -- assignments = a 2nd driver for 'ac' and 'furnace' -> "multiply driven" error
        ac_c      <= '0';
        furnace_c <= '0';
        -- Note: read 'Thermo_Part_2_Notes.md' why using default values is necessary
        -- and why the [ifs] alone are not enough

        -- AC mode
        if sw_cool_r = '1' and temp_current_r > temp_desired_r then
            ac_c <= '1';
        end if;  -- End AC mode
        
        -- Furnace mode    
        if sw_heat_r = '1' and temp_current_r < temp_desired_r then
            furnace_c <= '1';
        end if; -- End Furnace mode

        -- Note: special case (edge case): when temparatures are equal
        -- when temp_current = temp_desired, both '>' and '<' are false,
        -- so ac and furnace are already '0' (no special case needed)
        -- that is no extra [if temp_current = temp_desired then ...] is needed
        

        -- end process TEMPRATURE
        end process;

  -- ====================== Part 3: output registers ======================
    -- One D-FF per output bit (7+1+1 = 9 FFs)
    

OUTPUT_REG: process(clk, reset)
-- "OUTPUT_REG" function:
--      -Process copies signal '*_c' to the output ports on the clock edge

    begin
        if reset = '1' then

            temp_disp <= (others => '0');

            ac        <= '0';   -- safe state: AC and furnace OFF during reset
            furnace   <= '0';

        elsif clk'event and clk = '1' then

            temp_disp <= temp_disp_c;
            ac        <= ac_c;
            furnace   <= furnace_c;

        end if;
    end process; -- END process OUTPUT_REG


end behav_thermo; -- end architecture
