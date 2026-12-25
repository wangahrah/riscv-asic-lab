# fpga — demo SoC on open-source FPGA flow (rv-3)

`rtl/picorv32_soc.v` = `picorv32_top` + 3-phase-FSM synchronous BRAM +
upstream IO map (char out `0x10000000`, finish `0x20000000`), plus the
upstream testbench's periodic irq[4]/irq[5] taps (firmware `reset_vec`
starts with `waitirq` — no IRQ, no boot).

```bash
make fpga        # repo root: ECP5 build (below)
make -C fpga sim # Verilator-check the SoC RTL with rv-2 firmware first
```

## Verified (2026-12-25)

- **Sim:** full rv-2 firmware on the SoC RTL — `hello world` … `DONE`
  after 1,400,606 cycles (CPI 6.61 vs 4.64 on the rv-2 AXI testbench;
  the extra latency is the 3-phase BRAM FSM, by design).
- **ECP5:** Yosys `synth_ecp5` + nextpnr-ecp5, generic LFE5U-45F
  CABGA381, 64 KiB RAM (`MEM_WORDS=16384`, firmware bin is 40,680 B):
  4,443 TRELLIS_COMB (10%), 1,258 FF (2%), 32 DP16KD (29%), 21 IO,
  **Fmax 62.46 MHz** post-route (constraint was 25 MHz).
  Bitstream config: `build-ecp5/soc.config` (gitignored build dir).

## Board decision: deferred (rv-7)

No ECP5/iCE40 hardware is on hand, and the AXKU3 (Kintex UltraScale+)
is Vivado-only for open flows. The .config above is therefore a build
proof without pin constraints (no LPF): running on real hardware needs
a board pick (ULX3S/OrangeCrab/iCEBreaker class), an LPF, and a UART
instead of the dbg_char/LED stub. The same RTL also targets the AXKU3
under Vivado unchanged if that path is preferred for profiling.
