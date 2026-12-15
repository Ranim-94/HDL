----------------------------------------------------------------------------------
-- Test bench for the thermostat - Part 3 (registered inputs and outputs)
--
-- What changed compared to the part 2 test bench:
--   1) clk and reset signals added and connected to the UUT
--   2) a clock generator process (period 10 ns)
--   3) "wait for 10 ns" is replaced by wait_2_clk: outputs now appear
--      2 rising edges after the inputs change (input FF + output FF)
--   4) new tests for the flip-flops themselves:
--        0) reset holds everything at 0 even when the clock runs
--        1) latency: output is still OLD after 1 edge, NEW after 2 edges
--        3) asynchronous reset clears the outputs without a clock edge
----------------------------------------------------------------------------------

entity T_TEMPMUX is
end T_TEMPMUX;

architecture TEST of T_TEMPMUX is

component thermo_en
  port ( clk          : in  bit;
         reset        : in  bit;
         temp_current : in  bit_vector(6 downto 0);
         temp_desired : in  bit_vector(6 downto 0);
         select_disp  : in  bit;
         sw_cool      : in  bit;
         sw_heat      : in  bit;
         temp_disp    : out bit_vector(6 downto 0);
         ac, furnace  : out bit);
end component;

constant CLK_PERIOD : time := 10 ns;

-- NEW: clock, reset, end-of-simulation flag
signal clk   : bit := '0';
signal reset : bit := '1';      -- start IN reset
signal done  : boolean := false;

-- Inputs
signal temp_current, temp_desired : bit_vector(6 downto 0);
signal select_disp                : bit;
signal sw_cool, sw_heat           : bit;

-- Outputs
signal temp_disp                  : bit_vector(6 downto 0);
signal ac, furnace                : bit;

begin

UUT: thermo_en port map ( clk          => clk,
                          reset        => reset,
                          temp_current => temp_current,
                          temp_desired => temp_desired,
                          select_disp  => select_disp,
                          sw_cool      => sw_cool,
                          sw_heat      => sw_heat,
                          temp_disp    => temp_disp,
                          ac           => ac,
                          furnace      => furnace);

-- ===== Clock generator: rising edges at 5, 15, 25, ... ns =====
-- stops when the stimulus process sets done <= true
CLK_GEN: process
begin
  while not done loop
    clk <= '0'; wait for CLK_PERIOD/2;
    clk <= '1'; wait for CLK_PERIOD/2;
  end loop;
  wait;
end process;

-- ===== Stimulus =====
STIM: process

  -- wait for 2 rising edges (input FF, then output FF), then 1 ns
  -- so the outputs have settled before we check them
  procedure wait_2_clk is
  begin
    wait until clk = '1';
    wait until clk = '1';
    wait for 1 ns;
  end procedure;

begin

  -- ========================= 0) Reset test =========================
  -- Put inputs that WOULD turn the furnace on, but keep reset = '1'.
  -- Even with the clock running, the FFs must stay at 0.
  temp_current <= "0000000"; temp_desired <= "1111111";
  sw_heat <= '1'; sw_cool <= '0'; select_disp <= '0';

  wait_2_clk;
  assert furnace = '0' and ac = '0' and temp_disp = "0000000"
    report "0) failed: outputs must stay 0 while reset = '1'" severity error;

  -- release reset on a falling edge (far away from the rising edge)
  wait until clk = '0';
  reset <= '0';

  -- ========================= 1) FF latency test =========================
  -- Inputs still ask for furnace ON. Check edge by edge:
  wait until clk = '1'; wait for 1 ns;   -- edge 1: input FFs capture the inputs
  assert furnace = '0'
    report "1) failed: after 1 edge furnace must still be OFF (old value)" severity error;

  wait until clk = '1'; wait for 1 ns;   -- edge 2: output FF captures the result
  assert furnace = '1' and ac = '0' and temp_disp = "1111111"
    report "1) failed: after 2 edges furnace must be ON, display = desired" severity error;

  -- ========================= 1b) Display test =========================
  select_disp <= '1';
  wait_2_clk;
  assert temp_disp = "0000000"
    report "1b) failed: display should show temp_current" severity error;

  -- ========================= 2) AC and Furnace (same tests as part 2) =========================
  -- 2.1.a) Furnace ON
  temp_current <= "0000000"; temp_desired <= "1111111";
  sw_heat <= '1'; sw_cool <= '0';
  wait_2_clk;
  assert furnace = '1' and ac = '0'
    report "2.1.a) failed: furnace should be ON" severity error;

  -- 2.1.b) AC ON
  temp_current <= "1111111"; temp_desired <= "0000000";
  sw_cool <= '1'; sw_heat <= '0';
  wait_2_clk;
  assert furnace = '0' and ac = '1'
    report "2.1.b) failed: AC should be ON" severity error;

  -- 2.1.c) ON -> OFF transition
  sw_cool <= '0';
  wait_2_clk;
  assert furnace = '0' and ac = '0'
    report "2.1.c) failed: AC should be OFF" severity error;

  -- 2.2) temps true but switches OFF
  sw_heat <= '0'; sw_cool <= '0';
  temp_current <= "1111111"; temp_desired <= "0000000";       -- 2.2.a)
  wait_2_clk;
  assert furnace = '0' and ac = '0'
    report "2.2.a) failed: AC and Furnace should be OFF" severity error;

  temp_current <= "0000000"; temp_desired <= "1111111";       -- 2.2.b)
  wait_2_clk;
  assert furnace = '0' and ac = '0'
    report "2.2.b) failed: AC and Furnace should be OFF" severity error;

  -- 2.3) switches ON but temps false
  sw_cool <= '1'; sw_heat <= '0';                             -- 2.3.a)
  temp_current <= "0000000"; temp_desired <= "1111111";
  wait_2_clk;
  assert furnace = '0' and ac = '0'
    report "2.3.a) failed: AC and Furnace should be OFF" severity error;

  sw_heat <= '1'; sw_cool <= '0';                             -- 2.3.b)
  temp_current <= "1111111"; temp_desired <= "0000000";
  wait_2_clk;
  assert furnace = '0' and ac = '0'
    report "2.3.b) failed: AC and Furnace should be OFF" severity error;

  -- 2.4) equal temps
  temp_current <= "1111111"; temp_desired <= "1111111";
  wait_2_clk;
  assert furnace = '0' and ac = '0'
    report "2.4) failed: AC and Furnace should be OFF" severity error;

  -- ========================= 3) Asynchronous reset test =========================
  -- Turn the AC on, then assert reset BETWEEN clock edges:
  -- outputs must go to 0 immediately, without waiting for a rising edge.
  sw_cool <= '1'; sw_heat <= '0';
  temp_current <= "1111111"; temp_desired <= "0000000";
  wait_2_clk;
  assert ac = '1'
    report "3) failed: AC should be ON before reset" severity error;

  wait until clk = '0';      -- middle of the period, no rising edge here
  reset <= '1';
  wait for 1 ns;
  assert ac = '0' and furnace = '0' and temp_disp = "0000000"
    report "3) failed: async reset should clear outputs immediately" severity error;

  report "Simulation finished" severity note;
  done <= true;   -- stops the clock generator
  wait;

end process;

end TEST;
