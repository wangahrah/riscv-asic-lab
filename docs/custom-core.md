# rv32_core — custom core v1 (rv-6)

A clean-room RV32IM core in plain Verilog (`rtl/rv32_core.v` +
`rtl/rv32_top.v` wrapper, port-identical to `picorv32_top`), built to
run the same hello/sieve/multest workload as PicoRV32 behind the same
SoC memory system (`rtl/rv32_soc.v` = `picorv32_soc.v` with the core
swapped).

## Microarchitecture

- Independent fetch unit with a 1-entry PC-tagged instruction buffer.
  It prefetches sequentially whenever the buffer is empty and the
  memory port is free, overlapping fetch latency with execute/divide.
  Branch/jump redirects retarget the fetch unit; stale buffer entries
  are rejected by PC tag. (This is the piece that makes CPI competitive
  without a full pipeline.)
- Main FSM: consume buffer → execute (ALU/branch/jump/**mul** in one
  cycle; loads/stores via one memory transaction; **div** via a
  32-cycle radix-2 iterative divider).
- No compressed instructions, no IRQs, no CSRs in v1. Illegal encodings,
  ecall/ebreak, and misaligned accesses raise sticky `trap`.
- Register file: flop array with async reads (x0 hardwired by mux).

Two bugs found by simulation worth remembering (both classic Verilog
signedness traps):

1. `sra`/`srai` executed as logical shifts: `$signed(x) >>> n` inside a
   ternary whose other arm is unsigned makes the whole expression
   unsigned — `>>>` degenerates to `>>` in Icarus *and* Verilator.
   Fix: declared-signed wire + if/else instead of `?:`.
2. Divider iteration count: a 5-bit counter initialized to 31 performs
   31 iterations; the LSB iteration is the difference between right and
   wrong results. (Caught via multest's hard-vs-soft checks.)

## Comparison vs PicoRV32 (same firmware, same SoC memory)

Firmware: `sim/custom-fw` (hello + sieve + multest, rv32im/ilp32) —
subset of rv-2's (no riscv-tests, no IRQ-dependent code, no compressed).

| Metric | PicoRV32 | rv32_core (iterative mul) | Notes |
|---|---|---|---|
| Sim cycles to DONE | 1,134,704 | **934,405 (−17.7%)** | same `picorv32_soc`-style BRAM FSM |
| ECP5-45 COMB | 4,443 | **3,618 (−19%)** | 0 DSP (iterative mul) |
| ECP5 FF | 1,258 | **907 (−28%)** | |
| ECP5 BRAM (DP16KD) | 32 | 32 | identical 64 KiB RAM |
| ECP5 Fmax (post-route) | 62.46 MHz | **77.72 MHz** | after pipeline splits |
| Wall-clock @25 MHz constraint | 45.4 ms | **37.4 ms** | cycles / 25 MHz |
| Wall-clock at own Fmax | 18.2 ms | **12.0 ms** | **rv32 wins both ways** |
| ASIC sky130hd | 0.268 mm², WNS 0 @25 ns | 0.226 mm², WNS 0 @32 ns | periods differ — see ASIC section |

Iteration history (each step measured, not guessed):

1. **v1 single-cycle combinational mul**: 928,216 cycles, ECP5 3,843
   COMB + 4 DSP at 37.23 MHz, but sky130 ASIC missed 25 ns setup in SS
   corners by 11.5 ns (die 0.297 mm², DRC/LVS clean).
2. **v1.1 iterative mul** (32-cycle radix-2): +5,642 cycles (+0.6%),
   ECP5 3,415 COMB / 0 DSP at 47.38 MHz, die shrank to 0.211 mm² —
   but SS corners still missed 25 ns by 5.75 ns. The STA violator list
   showed the real culprit: regfile-read mux → ALU → writeback mux in
   one cycle (the path PicoRV32 spends its ld_rs1/ld_rs2 states avoiding).
3. **v1.2 registered operand reads** (dedicated S_RD cycle, Pico-style):
   +547 cycles (the extra cycle hides under fetch latency), ECP5
   3,696 COMB at 54.47 MHz. ASIC still missed SS by 3.96 ns — worst
   path now starts at `insn_reg` decode.
4. **v1.3 registered writeback** (S_WB stage: EXEC registers result +
   next-PC, WB writes the regfile): **zero** additional cycles (still
   hidden under fetch latency), ECP5 Fmax 54.5 → 62.95 MHz. ASIC still
   missed SS by 2.69 ns; worst path now `insn_reg → decode → ALU →
   wb_data`.
5. **v1.4 registered decode** (opcode/funct/imm fields captured during
   S_RD; EXEC never sees `insn_reg`): still zero added cycles, ECP5
   Fmax → 82.04 MHz. ASIC still missed SS by 1.37 ns (worst path
   `opcode → ALU → wb mux → wb_data`).
6. **v1.5 split writeback mux** (EXEC registers all four writeback
   candidates; the source-select mux moves into S_WB): cycles still
   unchanged at 934,405. ASIC @25 ns: SS WNS −2.11 ns (run-to-run
   variance ±~1 ns at this point; the remaining path is the ALU
   case-mux itself, SS critical period ≈ 30.2 ns across runs).
7. **v1.6 registered reset** (at the 32 ns constraint rebasing, the
   worst remaining path was the raw `resetn` pin through reset decode
   into every flop: −1.2 ns). Registering `resetn` into the clock
   domain removes that cone entirely (+1 sim cycle). ASIC result below.

Natural v2 experiments: pipelined mul (2–4 stages), compressed
instruction support, and load-use optimizations via a real pipeline stage.

## ASIC (sky130hd, LibreLane)

Closed at a documented **32 ns** constraint (PicoRV32 closes 25 ns):
exit 0, Magic/KLayout DRC clear, LVS clear, WNS/TNS 0 at all corners
including SS. Die 0.226 mm² (Pico 0.268), 15,359 stdcells (Pico
16,592), 5.94 mW at 32 ns (Pico 11.22 mW at 25 ns; ~0.19 vs 0.28
mW/MHz normalized). Worst-corner Fmax 32.7 MHz. Details and the
full timing-closure iteration history: `asic/sky130hd/rv32/README.md`.
