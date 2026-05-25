# Stopwatch — RTL to GDSII Physical Design

## Overview

| Attribute     | Value                          |
|---------------|-------------------------------|
| Design        | Digital Stopwatch              |
| Clock         | 50 MHz                         |
| Technology    | 28nm CMOS (generic)            |
| Resolution    | 10 ms centiseconds             |
| Max Display   | 99 min 59 sec 99 cs            |
| Utilisation   | 65 %                           |

---

## Project Structure

```
stopwatch_pd/
├── rtl/
│   ├── stopwatch_top.v       # Top-level module
│   └── stopwatch_sub.v       # sync2, tick_gen, bcd_counter_2d,
│                               ctrl_fsm, lap_reg
├── tb/
│   └── stopwatch_tb.v        # Self-checking testbench + VCD dump
├── constraints/
│   ├── stopwatch.sdc         # Timing constraints (SDC 2.1)
│   └── stopwatch.upf         # Power intent (UPF 2.1 / IEEE 1801)
├── synth/
│   ├── synth_dc.tcl          # Synopsys DC topographical synthesis
│   └── synth_yosys.ys        # Yosys open-source synthesis
├── pnr/
│   ├── floorplan.tcl         # Floorplan + power planning (Innovus)
│   └── pnr_run.tcl           # Placement → CTS → Route → sign-off
├── sta/
│   └── sta.tcl               # PrimeTime multi-corner STA
├── scripts/
│   └── run_drc_lvs.sh        # Calibre DRC / LVS / ERC
└── Makefile                  # One-command flow runner
```

---

## RTL Architecture

```
stopwatch_top
├── sync2 × 3           (metastability synchronisers for control inputs)
├── ctrl_fsm            (IDLE → RUN ↔ PAUSE, lap toggle)
├── tick_gen            (50 MHz → 10 ms tick pulse)
├── bcd_counter_2d ×3   (centiseconds 0-99, seconds 0-59, minutes 0-99)
└── lap_reg             (latches live BCD time on lap press)
```

### State Machine

```
          ┌──────────────────────────────────────┐
          │              clear                    │
          ▼                                       │
       ┌──────┐  start_stop   ┌─────────┐        │
  ─────► IDLE ├──────────────►│ RUNNING │◄───────┤
       └──────┘               └────┬────┘        │
                                   │ start_stop  │
                              ┌────▼────┐        │
                              │ PAUSED  ├────────┘
                              └─────────┘
```

---

## Design Flow

### Step 1 — Simulation
```bash
make sim          # fast sim (reduced tick counter)
make sim_full     # real 50 MHz timing (slow)
```

### Step 2 — Synthesis
```bash
make synth        # Synopsys DC (commercial)
make synth_yosys  # Yosys (open-source, nangate45)
```

Key synthesis settings:
- `compile_ultra` with incremental pass
- Hold-fixing enabled via `set_fix_hold`
- Topographical mode for better correlation with PnR

### Step 3 — Floorplan
```bash
make fp
```
- Die size determined by 65 % utilisation
- Power rings: M7/M8, width 2 µm
- Stripes: M7 (H) / M8 (V), spacing 20 µm
- Well taps every 30 µm

### Step 4 — Place & Route
```bash
make pnr
```

| Sub-step             | Tool call              |
|----------------------|------------------------|
| Placement            | `place_design`         |
| Pre-CTS opt          | `optDesign -preCTS`    |
| Clock Tree Synthesis | `ccopt_design`         |
| Post-CTS opt         | `optDesign -postCTS`   |
| Global + Detail route| `route_design`         |
| Post-route opt (SI)  | `optDesign -postRoute` |
| Metal fill           | `add_metal_fill`       |

### Step 5 — Static Timing Analysis
```bash
make sta
```
Three corners analyzed:
| Corner | Library | SPEF       | Checks    |
|--------|---------|------------|-----------|
| SS     | ss_0p81v_m40c | rcworst | Setup    |
| TT     | tt_0p9v_25c   | typical | Setup+Hold|
| FF     | ff_0p99v_125c | rcbest  | Hold      |

OCV derates: early ×0.92 / late ×1.08

### Step 6 — DRC / LVS
```bash
make drc
```
- Calibre nmDRC with PDK runset
- Calibre nmLVS comparing extracted SPICE vs Verilog netlist
- Calibre ERC for electrical violations

---

## I/O Definition

| Port         | Direction | Width | Description                     |
|--------------|-----------|-------|---------------------------------|
| clk          | in        | 1     | 50 MHz system clock              |
| rst_n        | in        | 1     | Active-low async reset           |
| start_stop   | in        | 1     | Start / Pause toggle             |
| lap          | in        | 1     | Capture lap time                 |
| clear        | in        | 1     | Reset all counters               |
| cs_ones[3:0] | out       | 4     | Centiseconds BCD ones            |
| cs_tens[3:0] | out       | 4     | Centiseconds BCD tens            |
| sec_ones[3:0]| out       | 4     | Seconds BCD ones                 |
| sec_tens[3:0]| out       | 4     | Seconds BCD tens                 |
| min_ones[3:0]| out       | 4     | Minutes BCD ones                 |
| min_tens[3:0]| out       | 4     | Minutes BCD tens                 |
| lap_*        | out       | 4 ×6 | Latched lap time (same format)   |
| running      | out       | 1     | 1 = counting active              |
| lap_active   | out       | 1     | 1 = lap display frozen           |

---

## Timing Budget (50 MHz)

```
Period      = 20.000 ns
Uncertainty = 0.300 ns  (setup) / 0.100 ns (hold)
Latency     = 0.800 ns
Transition  = 0.100 ns
----------------------------
Available setup slack target ≥ 0.200 ns
Available hold  slack target ≥ 0.000 ns
```

---

## Known Multicycle Paths
- Lap register outputs → lap_* ports: **2-cycle setup**, 1-cycle hold

---

## Tool Versions Tested
| Tool              | Version       |
|-------------------|---------------|
| Synopsys DC       | 2022.03       |
| Cadence Innovus   | 21.1          |
| Synopsys PT PX    | 2022.03       |
| Mentor Calibre    | 2021.4        |
| Yosys (OSS)       | 0.36          |
| Icarus Verilog    | 11.0          |

---

## Quick Start (open-source only)
```bash
# Install tools
sudo apt install iverilog yosys

# Simulate
make sim

# Synthesize to nangate45
make synth_yosys
```
