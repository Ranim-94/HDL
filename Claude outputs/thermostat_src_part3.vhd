----------------------------------------------------------------------------------
-- Thermostat - Part 3: registered inputs and registered outputs
--
--   ports --> [INPUT_REG] --> *_r signals --> [DISPLAY + TEMPRATURE] --> *_c signals --> [OUTPUT_REG] --> ports
--               (FFs)                         (same logic as Part 2)                       (FFs)
--
-- Naming convention used for the internal signals:
--   *_r : "registered"    = Q output of an input flip-flop
--   *_c : "combinational" = result of the logic, D input of an output flip-flop
----------------------------------------------------------------------------------

entity thermo_en is

port(
-- NEW in part 3: clock and reset are just 2 more input ports
clk   : in bit;
reset : in bit;   -- active high, asynchronous

-- Inputs (unchanged from part 2)
temp_current,temp_desired: in bit_vector(6 downto 0);
select_disp: in bit;
sw_cool,sw_heat: in bit;

-- Outputs (unchanged from part 2)
temp_disp: out bit_vector(6 downto 0);
ac, furnace: out bit

); -- End port

end thermo_en; -- End entity

architecture behav_thermo of thermo_en is

    -- ===== internal signals =====
    -- Q side of the INPUT flip-flops (registered copies of the input ports)
    signal temp_current_r, temp_desired_r : bit_vector(6 downto 0);
    signal select_disp_r                  : bit;
    signal sw_cool_r, sw_heat_r           : bit;

    -- D side of the OUTPUT flip-flops (what the combinational logic computes)
    signal temp_disp_c : bit_vector(6 downto 0);
    signal ac_c, furnace_c : bit;

begin -- start of architecture "behav_thermo"

    -- ====================== Part 3: input registers ======================
    -- One clocked process = one D-FF per input bit (7+7+1+1+1 = 17 FFs)
    -- Same template as the Johnson counter JCNT_CLOCK process in the report
INPUT_REG: process(clk, reset)
    begin
        if reset = '1' then                    -- reset has priority (1st in the if chain)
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
    end process; -- END process INPUT_REG


    -- ====================== Part 1 + 2 logic (unchanged) ======================
    -- Only 2 things changed compared to part 2:
    --   1) it READS the registered signals (*_r) instead of the ports
    --   2) it WRITES the internal signals (*_c) instead of the output ports

DISPLAY: process(select_disp_r, temp_current_r, temp_desired_r)
    begin
        if select_disp_r = '1' then
            temp_disp_c <= temp_current_r;
        else
            temp_disp_c <= temp_desired_r;
        end if;
    end process; -- END process DISPLAY

TEMPRATURE: process(sw_cool_r, sw_heat_r, temp_current_r, temp_desired_r)
    begin
        -- default values (see Thermo_Part_2_Notes.md)
        ac_c      <= '0';
        furnace_c <= '0';

        -- AC mode
        if sw_cool_r = '1' and temp_current_r > temp_desired_r then
            ac_c <= '1';
        end if;

        -- Furnace mode
        if sw_heat_r = '1' and temp_current_r < temp_desired_r then
            furnace_c <= '1';
        end if;
    end process; -- END process TEMPRATURE


    -- ====================== Part 3: output registers ======================
    -- One D-FF per output bit (7+1+1 = 9 FFs)
OUTPUT_REG: process(clk, reset)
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

end behav_thermo;
