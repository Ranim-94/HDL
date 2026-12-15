----------------------------------------------------------------------------------
-- Test bench for the thermostat system (Report_HDL, section 2.7, fig 2.37)
--
-- Component and port names are adapted to the design in thermostat_src.vhd:
--   TEMP_MUX       -> thermo_en
--   CURRENT_TEMP   -> temp_current
--   DESIRED_TEMP   -> temp_desired
--   DISPLAY_SELECT -> select_disp
--   TEMP_DISPLAY   -> temp_disp
----------------------------------------------------------------------------------

-- Entity has no port map
entity T_TEMPMUX is

end T_TEMPMUX;

architecture TEST of T_TEMPMUX is

-- Design to be tested is declared as a component
component thermo_en
  port ( clk          : in  bit;
         reset        : in  bit; 
         temp_current : in  bit_vector(6 downto 0);
         temp_desired : in  bit_vector(6 downto 0);
         select_disp  : in  bit;
         sw_cool      : in bit;
         sw_heat      : in bit; 
         temp_disp    : out bit_vector(6 downto 0);
         ac, furnace  : out bit);
end component;

-- ============= Declare stimulus as internal signals =============

constant CLK_PERIOD : time := 10 ns;

-- NEW: clock, reset, end-of-simulation flag
signal clk   : bit := '0'; -- := '0' gives an initial value of 0
signal reset : bit := '1';      -- start IN reset
signal done  : boolean := false;


-- Inputs
signal temp_current, temp_desired : bit_vector(6 downto 0);
signal select_disp                : bit;
signal sw_cool,sw_heat            : bit;

-- Output port 
signal temp_disp                  : bit_vector(6 downto 0);
signal ac,furnace                 : bit;

begin -- start of architecture 'TEST' for entity 'T_TEMPMUX'

-- Design is instantiated
UUT: thermo_en port map ( clk          => clk,
                          reset        => reset,
                          temp_current => temp_current,
                          temp_desired => temp_desired,
                          select_disp  => select_disp,
                          sw_cool      => sw_cool,
                          sw_heat      =>  sw_heat,
                          temp_disp    => temp_disp,
                          ac           => ac,
                          furnace      => furnace);


-- ===== Clock generator: rising edges at 5, 15, 25, ... ns =====
-- stops when the stimulus process sets done <= true
CLK_GEN: process
begin
  while not done loop
    clk <= '0'; wait for CLK_PERIOD/2; -- CLK_PERIOD = 10 ns
    clk <= '1'; wait for CLK_PERIOD/2;
  end loop;
  wait;
end process; -- end CLK_GEN                         

-- Stimulus is applied
STIM: process

            -- wait for 2 rising edges (input FF, then output FF), then 1 ns
            -- so the outputs have settled before we check them
            
            -- define 'wait_2_clk'
            procedure wait_2_clk is
            begin
              wait until clk = '1';
              wait until clk = '1';
              wait for 1 ns;
          end procedure; -- end 'wait_2_clk'

      begin -- start STIM

  -- ========================= 0.1) Reset test =========================
  -- Put inputs that WOULD turn the furnace on, but keep reset = '1'.
  -- Even with the clock running, the FFs must stay at 0.

  -- in the .vhd src file, we are checking if 
  -- "OUTPUT_REG"(process) , its reset case work fine
  -- if it is, it should gives 0 for all output     

  temp_current <= "0000000"; temp_desired <= "1111111";
  sw_heat <= '1'; sw_cool <= '0'; select_disp <= '0';

  -- signal reset = 1 from internal signal declration above

  wait_2_clk;
  -- after this wait: we are at 16 ns
  assert furnace = '0' and ac = '0' and temp_disp = "0000000"
    report "0) failed: outputs must stay 0 while reset = '1'" severity error;

  -- release reset on a falling edge (far away from the rising edge)
  wait until clk = '0';
  -- we are at 20 ns
  reset <= '0';

  -- Question to Claude: what happen if we directly
  -- say: reset <= '0'; 
  -- do we need to wait till clk = 0 event ?
  

  -- ========================= 0.2) FF latency test =========================
  -- Inputs still ask for furnace ON. Check edge by edge:
  
  wait until clk = '1'; wait for 1 ns;   -- edge 1: input FFs capture the inputs
  -- we are at 25 ns / 26 ns      

  assert furnace = '0'
    report "1) failed: after 1 edge furnace must still be OFF (old value)" severity error;

  wait until clk = '1'; wait for 1 ns;   -- edge 2: output FF captures the result
  -- we are at 35 ns
  assert furnace = '1' and ac = '0' and temp_disp = "1111111"
    report "1) failed: after 2 edges furnace must be ON, display = desired" severity error;

-- ========================= 1) Testing display functionality =========================

  temp_current <= "0000000";
  temp_desired <= "1111111";
  
  select_disp  <= '0';
  -- temp_disp = temp_desired
  -- = 7F

  wait_2_clk;
  select_disp  <= '1';
  -- temp_disp = temp_current
  -- = 00
  wait_2_clk;

  -- ========================= 2) Testing AC and Furnace functionalities =========================
  
  -- 2.1) Start when output (AC and Furnace) is "ON"
  -- is "ON" when conditions are met; that is switch and temp conditions are respected

  -- 2.1.a) start with Furnance mode:  cold mode -> turn on the heater
  
  -- (temp_current < temp_desired)
  temp_current <= "0000000"; temp_desired <= "1111111";
  sw_heat <= '1'; -- switch Frunace ON
  
  wait_2_clk;

  assert furnace = '1' and ac = '0'
    report "2.1.a) failed: furnace should be ON" severity error;

  -- 2.1.b) test if AC is ON  when conditions are met : temp and switch
  
  -- AC <=>(temp_current > temp_desired)
  temp_current <= "1111111"; temp_desired <= "0000000";
  
  sw_cool <= '1'; -- switch for AC is ON
  sw_heat <= '0'; -- turn off back the heat switch 
  -- because in 2.1.a) it was ON

  wait_2_clk;

    assert furnace = '0' and ac = '1'
      report "2.1.b) failed: AC should be ON" severity error;

    -- 2.1.c) ON to OFF transition test
    -- while the AC is ON from 2.1.b) , suppose I slide sw_cool to off
    -- AC should turn OFF even if the temp conditions are true
    -- !!! This test is important, since it hilight my implementation
    -- mistake why (ifs) alone without else or some default assignment is not enough

    sw_cool <= '0'; -- turn OFF the AC

    wait_2_clk;
    assert furnace = '0' and ac = '0'
      report "2.1.c) failed: AC should be Off" severity error;

  -- 2.2) Testing OFF output: temp true but switches are off
  -- Description: suppose that temp conditions are met, 
  -- but swithes are not pressed ON, 'AC' or 'Furnace' should not trun ON by themeselve 
  -- except if I press the switches
  
  -- for all 2.2.x) cases, switches are off 
  sw_heat <= '0'; sw_cool <= '0';

  -- start changing the temp 

  -- 2.2.a) AC (temp_curr > temp_desired)
  temp_current <= "1111111"; temp_desired <= "0000000";

  wait_2_clk;

  assert furnace = '0' and ac = '0'
      report "2.2.a) failed: AC and Furnace should be off" severity error;

  -- 2.2.b) Furnace (temp_curr < temp_desired)
  temp_current <= "0000000"; temp_desired <= "1111111";

  wait_2_clk;

  assert furnace = '0' and ac = '0'
      report "2.2.b) failed: AC and Furnace should be off" severity error;

  
  -- 2.3) Testing OFF output (2nd combination): switches are true but temp off
  -- Description: suppose temp conditions are not met, but
  -- we start sliding the switches, AC or Furnace should not turn ON
  -- even if we press the switches

  --2.3.a) AC case
  sw_cool <= '1'; -- we slide the AC switch

  sw_heat <= '0'; -- make sure that furnace is off

  -- temp conditions (false one => temp_curr < temp_desired)
  temp_current <= "0000000"; temp_desired <= "1111111";

  wait_2_clk;

  assert furnace = '0' and ac = '0'
      report "2.3.a) failed: AC and Furnace should be off" severity error;

  -- 2.3.b) Furnace case
  sw_heat <= '1'; -- slide on the Furnace switch
  sw_cool <= '0'; -- make sure that AC is off

  -- temp coditions (false one => temp_curr > temp_desired)
  temp_current <= "1111111"; temp_desired <= "0000000";

  wait_2_clk;

  assert furnace = '0' and ac = '0'
      report "2.3.b) failed: AC and Furnace should be off" severity error;


  -- 2.4) Edge case: both temp are equal;
  temp_current <= "1111111"; temp_desired <= "1111111";

  wait_2_clk;
  assert furnace = '0' and ac = '0'
    report "2.4) failed: AC and Furnace should be OFF" severity error;


 -- ========================= 3) Asynchronous reset test =========================
  -- Turn the AC on, then assert reset BETWEEN clock edges:
  -- outputs must go to 0 immediately, without waiting for a rising edge.
  
  -- step: we trun ON some output, the AC for example
  sw_cool <= '1'; sw_heat <= '0';
  temp_current <= "1111111"; temp_desired <= "0000000";
  wait_2_clk;
  assert ac = '1'
    report "3) failed: AC should be ON before reset" severity error;

  -- wait till next falling edge
  wait until clk = '0';  
  
  -- Question to claude: so again why wait until clk = '0';  ?
  --      what happen if we directly typed  reset <= '1' ?           

  -- since the clock has 50% duty cycle, falling edge is in the 
  -- middle of the period => no rising edge here

  reset <= '1'; -- set up reset button
  wait for 1 ns;
  assert ac = '0' and furnace = '0' and temp_disp = "0000000"
    report "3) failed: async reset should clear outputs immediately" severity error;

  report "Simulation finished" severity note;
  done <= true;   -- stops the clock generator

  wait; -- End testing 
  -- our process 'STIM' has no sensivity list, so when we reach final test 
  --  it will loop back to top and start over
  -- 'wait' (without condtion or time) suspend the process forever
  --    <-> our process 'STIM' run exactly 1 time

end process; -- end 'STIM' 

end TEST;-- end architecture 'TEST'
