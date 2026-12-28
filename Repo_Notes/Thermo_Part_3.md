

# Thermostat part 3: Adding registers

## Table of Contents

- [Thermostat part 3: Adding registers](#thermostat-part-3-adding-registers)
  - [Table of Contents](#table-of-contents)
  - [1. Recap: what part 3 asks](#1-recap-what-part-3-asks)
    - [General Recap](#general-recap)
    - [Sequential Part: registers layer](#sequential-part-registers-layer)
  - [2. Changes to the source file (`thermostat_src.vhd`)](#2-changes-to-the-source-file-thermostat_srcvhd)
    - [2.1 New ports: `clk` and `reset`](#21-new-ports-clk-and-reset)
    - [2.2 Internal signals: `*_r` and `*_c`](#22-internal-signals-_r-and-_c)
    - [2.3 Process `INPUT_REG`](#23-process-input_reg)
    - [2.4 Logic processes: read `*_r`, write `*_c`](#24-logic-processes-read-_r-write-_c)
    - [2.5 Process `OUTPUT_REG`](#25-process-output_reg)
    - [2.6 Sketch: end-to-end system and timing](#26-sketch-end-to-end-system-and-timing)
    - [2.7 Consequences of adding registers](#27-consequences-of-adding-registers)
  - [3. Changes to the test bench (`test_theromstat.vhd`)](#3-changes-to-the-test-bench-test_theromstatvhd)
    - [3.1 Clock generator: `CLK_GEN`](#31-clock-generator-clk_gen)
    - [3.2 Procedure `wait_2_clk`](#32-procedure-wait_2_clk)
    - [3.3 Testing the flip-flops](#33-testing-the-flip-flops)
    - [3.4 Combinational tests from part 2](#34-combinational-tests-from-part-2)
  - [More about Latency](#more-about-latency)
    - [What question latency answers](#what-question-latency-answers)
    - [Why the arrow in Figure 3 starts at 20 ns, not 25 ns](#why-the-arrow-in-figure-3-starts-at-20-ns-not-25-ns)
    - [`furnace_c` in simulation: delta cycles](#furnace_c-in-simulation-delta-cycles)
    - [`furnace_c` in hardware: propagation delay and critical path](#furnace_c-in-hardware-propagation-delay-and-critical-path)
    - [Latency vs throughput](#latency-vs-throughput)
    - [Key points on latency](#key-points-on-latency)
  - [4. Summary](#4-summary)
  - [Skeleton of this .md](#skeleton-of-this-md)
  - [TODO by Me](#todo-by-me)

## 1. Recap: what part 3 asks

### General Recap

1st let's do a general recap of the thermo lab system: [Figure 1](#fig1) shows the logic of the 2 processes from parts 1 and 2.

<div id="fig1">
<img src="Figures_VsCode/thermo_recap_logic.svg"
alt="Thermostat logic recap: DISPLAY and TEMPRATURE processes" width="800">
<p><strong>Figure 1:</strong> Recap of the thermostat logic: the DISPLAY process is a multiplexer driven by select_disp (top); in the TEMPRATURE process, each output turns ON only when its switch AND its temperature comparison are true, otherwise it keeps its default value '0' (bottom)</p>
</div>

- **`DISPLAY`:** `select_disp = '1'` → show `temp_current`; `select_disp = '0'` → show `temp_desired`.
- **`TEMPRATURE`, AC:** `sw_cool = '1'` **and** `temp_current > temp_desired` (too hot) → `ac <= '1'`.
- **`TEMPRATURE`, furnace:** `sw_heat = '1'` **and** `temp_current < temp_desired` (too cold) → `furnace <= '1'`.
- In every other case, the default values at the top of the process keep `ac` and `furnace` at `'0'`.

In part 2, the thermostat was a **purely combinational** system: the outputs (`temp_disp`, `ac`, `furnace`) followed the inputs immediately.

### Sequential Part: registers layer

In part 3, we **add registers (D flip-flops)** on both sides of that logic, as shown in Figure 7 of `Thermostat_Lab.md`:

- every **input** is captured by a flip-flop before it reaches the logic
- every **output** is captured by a flip-flop before it leaves the system
- the design gets 2 new inputs: `clk` and `reset`

The author's steps:

1. add registers to the inputs (with internal signals for the registered values)
2. register the outputs
3. modify the test bench to validate the behaviour of the flip-flops

The new system, that is with the FF layer, is shown in [Figure 2](#fig2).

<div id="fig2">
<img src="Figures_VsCode/thermo_part3_block.svg"
alt="Registered thermostat: block diagram" width="800">
<p><strong>Figure 2:</strong> Registered thermostat: the input ports go through INPUT_REG (17 D-FF) to the *_r signals, the unchanged combinational logic produces the *_c signals, and OUTPUT_REG (9 D-FF) drives the output ports. clk and reset go to both register layers.</p>
</div>

> [!IMPORTANT]
> The combinational logic itself (`DISPLAY` and `TEMPRATURE`) is **not changed**. We only add a register layer before and after it. This is the same pattern as the 2nd Johnson counter implementation in the report (combinational process + clocked process), applied on both sides.

## 2. Changes to the source file (`thermostat_src.vhd`)

We start by the changes in `src` file. The changes can be divide into 3 parts:

1. input/output and signal
2. FF for the **input layer**, handled by `INPUT_REG` process
3. FF for the **output layer**, handled by `OUTPUT_REG` process

### 2.1 New ports: `clk` and `reset`

The clock and the reset are simply 2 more input ports. The clock is **not** generated inside the design: on a board it comes from an oscillator, in simulation it comes from the test bench.

```vhdl
port(
  clk   : in bit;
  reset : in bit;   -- active high, asynchronous
  -- ... inputs and outputs from part 2 unchanged
);
```

### 2.2 Internal signals: `*_r` and `*_c`

Declared after `architecture ... is`, before `begin`:

```vhdl
-- Q side of the INPUT flip-flops (registered copies of the input ports)
signal temp_current_r, temp_desired_r : bit_vector(6 downto 0);
signal select_disp_r                  : bit;
signal sw_cool_r, sw_heat_r           : bit;

-- D side of the OUTPUT flip-flops (what the combinational logic computes)
signal temp_disp_c : bit_vector(6 downto 0);
signal ac_c, furnace_c : bit;
```

| suffix | meaning | where it sits |
|---|---|---|
| `*_r` | **registered** | Q output of an input FF → input of the logic |
| `*_c` | **combinational** | output of the logic → D input of an output FF |

### 2.3 Process `INPUT_REG`

**Function:** at each rising edge of `clk`, copy every input port into its `*_r` signal. While `reset = '1'`, force all `*_r` to 0.

```vhdl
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
end process;
```

- Every bit assigned under `clk'event` becomes one D-FF: 7 + 7 + 1 + 1 + 1 = **17 flip-flops**.
- `reset` is in the sensitivity list and checked **before** the clock → **asynchronous** reset.

### 2.4 Logic processes: read `*_r`, write `*_c`

`DISPLAY` and `TEMPRATURE` keep exactly the part 2 logic. Only 2 things change:

1. they **read** the registered signals `*_r` instead of the ports
2. they **write** the internal signals `*_c` instead of the output ports

```vhdl
DISPLAY: process(select_disp_r, temp_current_r, temp_desired_r)
begin
    if select_disp_r = '1' then
        temp_disp_c <= temp_current_r;
    else
        temp_disp_c <= temp_desired_r;
    end if;
end process;

TEMPRATURE: process(sw_cool_r, sw_heat_r, temp_current_r, temp_desired_r)
begin
    ac_c      <= '0';   -- default values (see Thermo_Part_2_Notes.md)
    furnace_c <= '0';
    if sw_cool_r = '1' and temp_current_r > temp_desired_r then
        ac_c <= '1';
    end if;
    if sw_heat_r = '1' and temp_current_r < temp_desired_r then
        furnace_c <= '1';
    end if;
end process;
```

> [!WARNING]
> If the logic keeps reading the ports (`temp_current`) instead of `temp_current_r`, the input registers exist in the code but nothing uses them, and synthesis simply removes them.

### 2.5 Process `OUTPUT_REG`

**Function:** at each rising edge of `clk`, copy the `*_c` signals to the output ports. While `reset = '1'`, force the outputs to 0 (AC and furnace OFF = safe state).

```vhdl
OUTPUT_REG: process(clk, reset)
begin
    if reset = '1' then
        temp_disp <= (others => '0');
        ac        <= '0';
        furnace   <= '0';
    elsif clk'event and clk = '1' then
        temp_disp <= temp_disp_c;
        ac        <= ac_c;
        furnace   <= furnace_c;
    end if;
end process;
```

This is **9 flip-flops** (7 + 1 + 1), and it is the same idea as `JCNTR <= NEXT_JCNTR` in the Johnson counter.

### 2.6 Sketch: end-to-end system and timing

[Figure 3](#fig3) shows the complete registered system (top) and the timing of tests 0.1 and 0.2 of the test bench (bottom).

<div id="fig3">
<img src="Figures_VsCode/thermo_part3_registers.svg"
alt="Registered thermostat: block diagram and timing" width="850">
<p><strong>Figure 3:</strong> Registered thermostat: data flow through INPUT_REG, the combinational logic and OUTPUT_REG (top), and timing after reset is released (bottom)</p>
</div>

How to read the timing part:

- **5 ns and 15 ns:** rising edges, but `reset = '1'` → the flip-flops ignore them, everything stays 0
- **20 ns:** reset is released (on a falling edge)
- **25 ns, edge 1:** `INPUT_REG` captures the ports → `sw_heat_r` becomes 1; the logic then settles → `furnace_c` becomes 1
- **35 ns, edge 2:** `OUTPUT_REG` captures `furnace_c` → the port `furnace` becomes 1

> The figure source is `Figures_VsCode/thermo_part3_registers.tex` (TikZ), so it can be reused in the report.

### 2.7 Consequences of adding registers

**a) The function stays the same, the timing changes (latency)**

The combinational logic between the registers does not change: same `if` statements, same default values. It only reads stable, registered copies of the inputs. So **which output goes with which input** is identical to part 2.

> [!IMPORTANT]
> What changes is the **timing**: each result now appears **2 rising edges later**.

1. At edge 1, the input flip-flops capture the new input.
2. Between the edges, the logic computes the result.
3. At edge 2, the output flip-flop captures that result.

Why doesn't the output FF already catch the new result at edge 1? Because at a rising edge **every** flip-flop copies the value from **before** the edge (same rule as `JCNTR(0) <= not JCNTR(4)` in the Johnson counter). At edge 1, `furnace_c` is still the old value.

> **Rule:** latency (in clock cycles) = number of flip-flop stages between input and output.
> Part 2: 0 stages → 0 cycles. Johnson counter: 1 stage. Part 3: 2 stages → 2 cycles.

This 2-cycle delay is the price for these benefits:

- The switch inputs are sampled at a known moment (ties to the metastability section of the report). A real synchronizer for asynchronous switches uses 2 flip-flops; 1 is the lab's simplified version.
- The outputs are clean, with no glitches while the comparators settle.
- Timing at the pins becomes predictable (`timing_in_out_pins` figure in the report).

**b) Reset**

- `reset` has priority over the clock (first case of the `if` chain).
- It is **asynchronous**: it acts immediately, without waiting for a clock edge.
- It puts the system in a **safe state**: `ac` and `furnace` OFF.

**c) New hardware = new tests**

The design now contains flip-flops, so the test bench must verify them too, not only the logic: **reset** and **latency** (section [3.3](#33-testing-the-flip-flops)).

## 3. Changes to the test bench (`test_theromstat.vhd`)

Summary of the changes compared to part 2:

- add `clk`, `reset` (and a `done` flag) and connect `clk`, `reset` to the UUT
- add a clock generator process
- replace `wait for 10 ns` with `wait_2_clk` (because of the latency; with the old waits the asserts fail even though the design is correct)
- add tests for the flip-flops

```vhdl
constant CLK_PERIOD : time := 10 ns;

signal clk   : bit := '0';      -- initial value 0
signal reset : bit := '1';      -- start IN reset
signal done  : boolean := false;
```

### 3.1 Clock generator: `CLK_GEN`

```vhdl
CLK_GEN: process
begin
  while not done loop
    clk <= '0'; wait for CLK_PERIOD/2;
    clk <= '1'; wait for CLK_PERIOD/2;
  end loop;
  wait;
end process;
```

- The clock starts at 0 and toggles every 5 ns → period 10 ns, 50 % duty cycle.
- Rising edges at **5, 15, 25, 35, … ns**; falling edges at 10, 20, 30, … ns.
- When the stimulus process sets `done <= true`, the loop ends and `wait;` stops the clock, so the simulation ends cleanly.

### 3.2 Procedure `wait_2_clk`

`wait_2_clk` is a **procedure** (not a process), declared in the declarative part of `STIM` (between `process` and `begin`):

```vhdl
procedure wait_2_clk is
begin
  wait until clk = '1';   -- edge 1: input FFs capture the inputs
  wait until clk = '1';   -- edge 2: output FFs capture the result
  wait for 1 ns;          -- let the outputs settle before the assert
end procedure;
```

- `wait until clk = '1'` waits for an **event** on `clk` that makes it 1, i.e. the next **rising edge** (even if `clk` is already 1 when the line runs).
- 2 edges = the latency of the design.
- The extra `1 ns` lets the flip-flop processes update (delta cycles) before the `assert` reads the outputs.

### 3.3 Testing the flip-flops

**Reset test at the beginning (test 0.1)**

> Key idea: while `reset = '1'`, the outputs stay at 0 **even with the clock running**.

```vhdl
temp_current <= "0000000"; temp_desired <= "1111111";   -- cold
sw_heat <= '1'; sw_cool <= '0'; select_disp <= '0';     -- would turn the furnace ON
wait_2_clk;                                             -- edges at 5 and 15 ns, now at 16 ns
assert furnace = '0' and ac = '0' and temp_disp = "0000000"
  report "0) failed: outputs must stay 0 while reset = '1'" severity error;

wait until clk = '0';    -- falling edge at 20 ns
reset <= '0';
```

Reset is released on a **falling edge**, i.e. in the middle of the period, as far as possible from a rising edge. In simulation, releasing it at 16 ns would also work (no rising edge at 16 ns). The falling edge is a clean habit: in real hardware, a reset released too close to a rising edge violates the flip-flop's timing (recovery/removal time) and its state becomes unpredictable.

**Latency test (test 0.2)**

> Key idea: we have 2 FF stages (input and output), so the output must show the **old** value after 1 edge and the **new** value after 2 edges.

```vhdl
wait until clk = '1'; wait for 1 ns;   -- edge 1 (25 ns), now at 26 ns
assert furnace = '0'
  report "1) failed: after 1 edge furnace must still be OFF (old value)" severity error;

wait until clk = '1'; wait for 1 ns;   -- edge 2 (35 ns), now at 36 ns
assert furnace = '1' and ac = '0' and temp_disp = "1111111"
  report "1) failed: after 2 edges furnace must be ON, display = desired" severity error;
```

These are exactly the 2 asserts of the timing part of [Figure 3](#fig3).

**Asynchronous reset test at the end (test 3)**

> Key idea: whenever we press reset, the outputs must go to 0 **instantly**, without waiting for a rising edge.

```vhdl
sw_cool <= '1'; sw_heat <= '0';
temp_current <= "1111111"; temp_desired <= "0000000";   -- hot + AC switch
wait_2_clk;
assert ac = '1' report "3) failed: AC should be ON before reset" severity error;

wait until clk = '0';    -- falling edge: middle of the period, no rising edge here
reset <= '1';
wait for 1 ns;           -- still 4 ns before the next rising edge
assert ac = '0' and furnace = '0' and temp_disp = "0000000"
  report "3) failed: async reset should clear outputs immediately" severity error;
```

- First turn an output ON (the AC), otherwise "output = 0" proves nothing.
- Between `reset <= '1'` and the `assert` there is **no rising edge**, so if the outputs are 0, the only possible cause is the asynchronous reset branch.
- The wait after reset must stay **shorter than the time to the next rising edge**. With a longer wait (e.g. 6 ns), a *synchronous* reset would also pass, and the test would prove nothing.
- Asserting reset on the falling edge gives the maximum margin. Asserting it 1 ns after the previous wait (no falling edge wait) would still work here, as long as the assert comes before the next rising edge.

### 3.4 Combinational tests from part 2

Tests 1 (display) and 2.1 → 2.4 (AC / furnace) are the same as in part 2. The only change: `wait for 10 ns` → `wait_2_clk`.

The test bench ends with a single `wait;`: `STIM` has no sensitivity list, so without it the process would loop back to the top and run all tests again. `wait;` suspends it forever → `STIM` runs exactly once.

## More about Latency

Before finishing the report, let's explain more the latency idea.

### What question latency answers

> **Latency answers:** "once a new input is present, how many **rising edges** until the output shows the result?"

It is counted in **clock edges (cycles)**, not in nanoseconds:

> **Rule:** latency (in cycles) = number of flip-flop stages between input and output → here 2 (`INPUT_REG` + `OUTPUT_REG`).

[Figure 4](#fig4) shows why nanoseconds are not a good unit: the same design, with the input changing at 3 different moments.

<div id="fig4">
<img src="Figures_VsCode/thermo_latency.svg"
alt="Latency: three input change times, same output edge" width="850">
<p><strong>Figure 4:</strong> Latency of the registered thermostat. Wherever the input changes inside the period, the result appears at the 2nd rising edge: a variable wait for edge 1 (green), then a fixed edge 1 → edge 2 step (orange).</p>
</div>

| input changes at | edge 1 (input FF) | edge 2 (output FF) | delay in ns |
|---|---|---|---|
| 16 ns (just after an edge) | 25 ns | 35 ns | 19 ns ≈ 2 periods |
| 20 ns (our test 0.2) | 25 ns | 35 ns | 15 ns |
| 24 ns (just before an edge) | 25 ns | 35 ns | 11 ns ≈ 1 period |

- The delay has 2 parts:
  - **variable**: from the input change to edge 1 (between 0 and 1 period), depends on *when* the input arrives
  - **fixed**: edge 1 → edge 2, always exactly 1 period
- In ns the delay varies (between 1 and 2 periods); in edges it is **always 2**. That's why designers say "latency = 2 cycles", never "latency = 15 ns".

> In DSP terms: each register layer is a $z^{-1}$.
> $x_r[n] = x[n-1]$ (input FF), then $\text{furnace}[n] = f\big(x_r[n-1]\big) = f\big(x[n-2]\big)$ (output FF).
> The thermostat is the Part 2 function $f$ followed by a delay of $z^{-2}$.

### Why the arrow in Figure 3 starts at 20 ns, not 25 ns

In test 0.2 the input is "new" for the system at **20 ns**: before that, `reset = '1'` was hiding it. From 20 ns, the result needs the edge at 25 ns **and** the edge at 35 ns, so the arrow starts at 20 ns and spans **2 rising edges**.

An arrow from 25 ns to 35 ns would only show the output FF step (1 period) and suggest a latency of 1 cycle. It would hide the first stage: at 25 ns, `INPUT_REG` has *already* captured the input, and that capture is the first of the 2 edges.

### `furnace_c` in simulation: delta cycles

In simulation, `furnace_c` changes **instantly**: at 25 ns exactly, in zero simulated time. The 1 ns gap drawn in [Figure 3](#fig3) is only there so the eye can see that it happens *after* the edge.

What happens inside the simulator at t = 25 ns, delta cycle by delta cycle:

| step (t = 25 ns) | what happens |
|---|---|
| δ0 | `clk` goes 0 → 1. `INPUT_REG` and `OUTPUT_REG` wake up (`clk` is in their sensitivity list). Both read the **current** values: `sw_heat = '1'` and `furnace_c = '0'`. They schedule `sw_heat_r <= '1'` and `furnace <= '0'`. |
| δ1 | `sw_heat_r` (and the other `*_r`) take their new values; `furnace` stays `'0'`. `TEMPRATURE` wakes up (`sw_heat_r` is in its sensitivity list) and schedules `furnace_c <= '1'`. |
| δ2 | `furnace_c` becomes `'1'`. `OUTPUT_REG` does **not** wake up: it is only sensitive to `clk` and `reset`, and `clk` has no new event. The value waits for the next rising edge (35 ns). |

- All 3 steps happen at **25.000 ns**: in the Vivado waveform, `sw_heat_r` and `furnace_c` both change exactly at 25 ns.
- This is how the simulator implements the rule "at an edge, every FF reads the value from **before** the edge": both register processes read their inputs at δ0, before any `<=` takes effect.
- That's also why the output FF can't "catch" `furnace_c` at 25 ns: when `OUTPUT_REG` read it (δ0), it was still `'0'`.

### `furnace_c` in hardware: propagation delay and critical path

On real hardware nothing is instant. After edge 1:

1. the input FF needs a little time to update its Q output: $t_{clk \to Q}$
2. the comparator and the logic need time to compute `furnace_c`: $t_{logic}$ (propagation delay)
3. the output FF needs `furnace_c` to be stable a little time **before** edge 2: $t_{setup}$

So the design only works if everything fits in one clock period:

$$t_{clk \to Q} + t_{logic} + t_{setup} \le T_{clk}$$

- The slowest register-to-register path is the **critical path** (see the RTL chapter of the report). Here it is likely the 7-bit comparator path `temp_*_r` → `furnace_c` / `ac_c`.
- It sets the maximum clock frequency: $f_{max} = 1 / (t_{clk \to Q} + t_{logic,max} + t_{setup})$.
- If $t_{logic}$ is too long, `OUTPUT_REG` captures `furnace_c` **before it is ready**: the output is wrong, even though the behavioural simulation passed.
- Behavioural simulation (what we run) has no delays, so it cannot see this. Vivado checks it after synthesis/implementation in the **timing report**: a positive WNS (Worst Negative Slack) means every path fits in the period.

> [!NOTE]
> The registers are what make this check possible: they cut the design into short, well-defined register-to-register paths, each of which must fit in one period.

### Latency vs throughput

Latency is the delay for **one** result. It does not mean the system is busy for 2 cycles:

- at every rising edge, `INPUT_REG` can capture a **new** input while `OUTPUT_REG` outputs the result of the **previous** one
- so 2 values are "in flight" at the same time, and the system still delivers **1 new result per cycle** (throughput)

This is the idea of **pipelining**: adding register layers increases latency, but it shortens the combinational paths between registers, so the clock can be faster.

| | more register layers | fewer register layers |
|---|---|---|
| latency (cycles) | higher | lower |
| logic between registers | shorter | longer |
| max clock frequency | higher | lower |
| throughput | 1 result / cycle | 1 result / cycle |

### Key points on latency

- Latency is counted in **rising edges**: number of FF stages on the path → **2** for our thermostat.
- In ns, the delay depends on when the input arrives: between 1 and 2 periods here.
- In simulation, combinational signals like `furnace_c` change in **zero time** (delta cycles); the register processes read their inputs before any update, which is why the result waits for the next edge.
- In hardware, `furnace_c` needs real time to settle; it must be ready (setup time) before the next edge → critical path and $f_{max}$.
- Latency ≠ throughput: a new input can enter at every edge.

## 4. Summary

- **Registers wrap the logic:** `INPUT_REG` (17 D-FF) → combinational logic (unchanged) → `OUTPUT_REG` (9 D-FF). Same pattern as the Johnson counter: combinational process + clocked process.
- **Naming:** `*_r` = registered input (Q of input FF), `*_c` = combinational result (D of output FF). The logic must read `*_r`, otherwise the input registers are removed by synthesis.
- **Same function, new timing:** latency = number of FF stages on the path → 2 rising edges here.
- **Reset:** asynchronous, highest priority, puts the outputs in a safe state (AC and furnace OFF).
- **Test bench:** a clock generator, `wait_2_clk` instead of fixed waits, and dedicated tests for the FFs: reset holds (0.1), latency (0.2), asynchronous reset (3).
- **Event-based synchronisation:** `wait until clk = '1'` / `wait until clk = '0'` align the test bench with the clock edges, so we don't need to count nanoseconds.
- **Simulation vs hardware:** releasing reset on a falling edge and sampling inputs in flip-flops are habits that matter on real hardware (timing, metastability), even when the simulation would pass without them.
- **Possible next step:** the display test (test 1) has no `assert` yet; adding `assert temp_disp = "1111111"` and `assert temp_disp = "0000000"` after its 2 `wait_2_clk` would make it self-checking like the others.

## Skeleton of this .md

TODO by Claude: read these points and start editing this file

1. start with a recap of part 3 of the lab
   1. adding registers
2. 1st part: changes to _src.vhd file
   1. we added extra 2 processes: INPUT_REG and OUTPUT_REG
      1. function of each of them
   2. delcaring internal signal for '*_r' and '*_c' part 
   3. Insert corresponding code snippets for each of the above points
   4. <u>Sketch:</u> it would be nice to do some sketch illustrating the end to end system
with the D-FF (in and out), the position of '*_r' and '*_c' in the block, so someone can see the flow of the system, and some clock diagram beneath it also


2.1 Here (after the diagram), we can a insert a small subsection, about the consequences of adding registers to our desing
  - mainly the points in section before in this report (## Claude important points while discussing)
    - latency concept: between 2 rising edge, comb circuit process input,...
    - reset concept
    - since in our desing we have FF, we need to test these FF <-> testing reset and latency

3. Then a second part ofr the test_*.vhd file
   1.start with the clock generation process and definition of `wait_2_clk` process
    - some explanation of them, along with their code snippet

   1. since we have D-FF now, we need to test their behaviour
      1. reset test (at the beginiing, and at the end (after combinational part test) ) 
         1. key idea: whenever we press the reset, output shoul all be 0 instantly
      2. latency test
         1. key idea: since we have 2 FF (input and output side), we should see output at the 2nd rising edge

4. Section as summary, and main points encountered in the 3rd part of the lab
   1. idea of inserting FF, testing FF (latency, reset,...)
   2. any other idea you find interesting 


## TODO by Me

- <u>Check diagram</u> To see later how Claude will do it, and re-iterate this again
- Read again the doc
- Questions 1: review why when we test the release, we wait for falling edge
  - the 2 questions I wrote
- Review again the latency analysis
  - compar the analysis of this lab for Jhosnon counter
  - what happen if we have 1 FF only ? what changes ?
    - answer this question from input and output side for both D-FF

