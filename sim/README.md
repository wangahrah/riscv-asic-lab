# sim — PicoRV32 in Verilator (rv-2)

Boots upstream PicoRV32 firmware (hello, riscv-tests rv32ui/im, sieve,
multest, stats) on the upstream AXI testbench SoC and runs to
`ALL TESTS PASSED.`

```bash
make sim          # from repo root; enters the flake shell if needed
# or, inside `nix develop`:
make -C sim run
```

Expected tail output (2026-12-25, Verilator 5.054, GCC 16.2):

```
Cycle counter ......... 935653
Instruction counter ... 201578
CPI: 4.64
DONE
...
TRAP after 975764 clock cycles
ALL TESTS PASSED.
```

Console MMIO is upstream's convention: char writes to `0x10000000`,
`123456789` to `0x20000000` ends the testbench. Waveforms: `./testbench_verilator +vcd`
writes `testbench.vcd` (full-firmware dumps are large — use a small
hand-assembled hex via `+firmware=<path>` for Surfer eyeballing).

## Provenance and deviations

RTL and firmware are vendored from `YosysHQ/picorv32` @ `ef203c2` (archived
Sep 2026; ISC license, see `../rtl/COPYING.picorv32`; riscv-tests under
`tests/LICENSE`, BSD-3). Local changes are limited to the build/harness:

- `testbench.cc`: cycle timeout added (upstream loops forever on a stuck
  program; cap is 300M cycles, exit code 3 on timeout).
- `sim/Makefile`: toolchain prefix for the flake's `riscv32-none-elf-gcc`;
  `-Werror` dropped for GCC 16; Verilator `-Wno-UNOPTPUBLIC` (5.054).
- `firmware/libgcc-soft.c`: **ours**. nixpkgs' riscv32 GCC is
  single-multilib (ilp32d default) and its libgcc soft-float helpers use FP
  registers, unusable on this FPU-less core. We compile true
  `rv32imac/ilp32` and link a small integer-only helper subset
  (mul/div/mod/shifts/bitcount) instead of `-lgcc`. multest's
  hard-vs-soft checks validate them against the hardware units.
- `make check-fp` (a `run` prerequisite) fails the build if disassembly
  finds any FP instruction in the firmware.
