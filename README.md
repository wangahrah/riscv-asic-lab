# riscv-asic-lab

Open-source RISC-V playground: simulate it, put it on an FPGA, then take the
*same RTL* through a fully open ASIC flow to GDSII — and eventually replace
the demo core with a custom one and compare all three backends honestly.

Built by an FPGA engineer learning ASIC physical design from first principles.
Tasks live in roost project `riscv-asic-lab` (`rv-N`), not in this repo.

## Decisions (2026-12-25)

| Question | Choice |
|---|---|
| ASIC flow | **LibreLane** (OpenROAD underneath), one pinned environment. ORFS's Ibex tutorial is a throwaway teaching exercise, not the project flow. |
| First PDK | **sky130hd** (deepest docs/decks/examples). IHP SG13G2 second, for a PPA comparison on the same RTL. |
| Demo core | **PicoRV32** first (plain single-file Verilog, runs everywhere). Ibex second. |
| FPGA target | **Deferred.** ECP5/iCE40 + `nextpnr`, vs. the existing AXKU3 (Kintex-U+) under licensed Vivado only. Pick after the demo runs in simulation (`rv-3`). |
| RTL style | Plain Verilog. No SystemVerilog packages, no FPGA BRAM inference in the core — the same source must satisfy Verilator, Yosys, Vivado, and LibreLane. |
| ASIC scope | Block-level first: core + UART/timer registers, **no SRAM macros yet**. Signed off by DRC-clean + LVS-match, not by "the flow didn't crash". |

Deliberately not now: Rocket/Chisel, SpinalHDL, Amaranth, BOOM — an extra
compiler toolchain between the learner and the ASIC concepts. Revisit only
after a custom plain-Verilog core exists (`rv-6`).

## Shape

```
rtl/          Verilog RTL (demo SoC, later custom core)
sim/          Verilator harness + bare-metal firmware
fpga/         FPGA backends (nextpnr and/or Vivado)
asic/         LibreLane configs per PDK (sky130hd/, ihp-sg13g2/)
results/      committed summaries only — metrics tables, not run dirs
```

One RTL, three backends:

- **Sim:** Verilator + Surfer waveforms + `riscv*-gcc` bare-metal firmware
- **FPGA:** Yosys + nextpnr (if an ECP5/iCE40 board is chosen) and/or Vivado
- **ASIC:** LibreLane → Yosys synth, OpenROAD P&R, OpenSTA, Magic/Netgen
  DRC/LVS, KLayout for layout viewing → GDSII

## Roadmap

1. `rv-1` — Toolchain spike: one pinned env (Nix flake preferred, Docker
   fallback) on bekah; verified tool versions; disk budget respected.
2. `rv-2` — PicoRV32 demo SoC boots firmware in Verilator (memory model,
   UART, timer/cycle-counter MMIO).
3. `rv-3` — FPGA target decision; demo bitstream runs on hardware.
4. `rv-4` — LibreLane on sky130hd: demo block to GDS, DRC/LVS clean,
   area/timing/power recorded. Loose clock first, then tighten.
5. `rv-5` — Second targets: Ibex via the ORFS tutorial; same demo ported to
   IHP SG13G2; PPA comparison table.
6. `rv-6` — Custom core v1 (extended PicoRV32 or new plain-Verilog RV32I),
   profiled in sim + FPGA + ASIC against the PicoRV32 baseline.

## Status

Toolchain spike (`rv-1`) complete: `flake.nix` pins LibreLane 3.1.1's
devShell plus nextpnr/iverilog/surfer/RISC-V GCC extras; `make versions`
prints all 14 tools, and `librelane --smoke-test` passes (full Classic flow,
sky130). Enter with `nix develop --accept-flake-config` (or `make devshell`).

Cache trust: the FOSSi binary cache (declared in `flake.nix` `nixConfig`)
is what stops Nix compiling OpenROAD & friends from source. For untrusted
users that alone is ignored — the substituter+key must also be in system
config (`extra-substituters` / `extra-trusted-public-keys`). On Determinate
Nix that means `/etc/nix/nix.custom.conf` — `/etc/nix/nix.conf` is
regenerated on daemon restart and wipes direct edits.

Also complete: `rv-2` (PicoRV32 firmware in Verilator, CPI 4.64),
`rv-3` (demo SoC: sim-verified + generic ECP5 build, 62.5 MHz),
`rv-4` (sky130 GDS, DRC/LVS clean), `rv-5` (IHP SG13G2 port + Ibex
ORFS tutorial run), and `rv-6` (custom `rv32_core`: 934,405 cycles
vs PicoRV32's 1,134,704 on identical firmware/SoC; ECP5 77.7 MHz;
sky130 GDS closed at 32 ns — see `docs/custom-core.md`).
Remaining: `rv-7` (run the demo SoC on a real ECP5/iCE40 board).
