# uBee EV Interrupt Manager

EHB326E project 3 models an electric vehicle interrupt manager in SystemVerilog and RV32 assembly. It maps 18 logical event sources onto the 16 inputs of the uBee platform-level interrupt controller (PLIC).

## Design

Sources 1–15 use dedicated PLIC inputs. Sources 16–18 share input 16 through an external interrupt frontend that tracks pending events per source and exposes them over GPIO. The firmware claims and completes machine external interrupts, acknowledges each logical source, and queues an event code for UART transmission. Equal-priority events are handled in ascending source order among the pending events. Saturation tests check the overflow flag and the stop-request output.

- `RTL_files/sources_1/` contains the interrupt frontend and system wiring.
- `assembly/interrupt_manager.s` contains the interrupt handler and transmit loop.
- [sensors.json](sensors.json) maps sources to priorities and UART codes.
- `RTL_files/sim_1/` contains the event-ordering, frontend, and overload testbenches.

## Run the simulation

In the Vivado Tcl console, use the following commands with the paths to your checkout. The simulations use the included memory images.

```tcl
source C:/uBee/HW3/run_smoke.tcl
source C:/uBee/HW3/run_full.tcl
source C:/uBee/HW3/run_frontend.tcl
source C:/uBee/HW3/run_faults.tcl
```

For a local run with Verilator and a C++ compiler, use a checkout path without spaces:

```sh
python3 tools/local_sim.py --verilator /path/to/verilator --mode full --build-dir /tmp/hw3_build
python3 tools/verify_package.py
```

If the firmware changes, rebuild with `python3 tools/build.py --assembler /path/to/rv32`.

## Recorded validation

The full Windows Vivado simulation passed with 197 events across 37 batches and 197 decoded UART bytes. All 197 event records matched the local Verilator run. Separate local tests exercised all 262,144 input combinations of the frontend and checked event-counter and firmware-queue overflow handling. See [Vivado results](evidence/full_events.csv) and [Verilator results](evidence/verilator/full_events.csv).

The safety outputs represent request signals observed by the testbench. The results cover an educational simulation model.

## Upstream

The processor and PLIC RTL are from [GSTL-ITU/uBee](https://github.com/GSTL-ITU/uBee). The [baseline manifest](evidence/ubee_rtl_baseline.json) records the checksums of the bundled MCU RTL.
