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

## Board decision: ECP5 (rv-7)

**Decided 2026-12-25: ECP5 (ULX3S-85F), not AXKU3/Vivado** — no
AXKU3 at hand here (would need a new card anyway), it lives in
jarvis's PCIe slot with power-cycle friction, the Vivado license
expires 2027-07-16, and the open flow keeps the whole stack
reproducible. ULX3S specifics used below: 25 MHz clock, FT231XS
USB-UART, active-low reset button (FIRE1).

Board-ready prep done (no board required):

- `rtl/ecp5_top.v` — SoC + UART console top (`RV32_CORE` define swaps
  PicoRV32 ↔ rv32_core), `rtl/uart_tx.v` — 8N1 TX with 4096-deep FIFO
  (firmware print bursts overflow shallower FIFOs; verified lossless).
- Sim-verified: `fpga/tb_ecp5_uart.v` decodes the TX waveform in
  Icarus — full rv-2 firmware output including `checksum: 1772A48F OK`
  and cycle counters, zero framing errors (TB runs at 20× baud for
  sim speed; hardware default 115200).
- Both cores built through Yosys+nextpnr (no LPF): Pico top 4,691
  COMB @ 48.6 MHz, rv32 top 4,280 COMB @ 74.6 MHz (`make -C fpga
  ecp5-top ecp5-top-rv32`).

Chosen variant: **ULX3S-85F** (ordered 2026-12-25 via Crowd Supply).
`fpga/ulx3s-85f.lpf` is written from the official emard/ulx3s
constraints (clk G2, FTDI RXD L4, led[7:0] H3/E1/E2/D1/D2/C1/C2/B2,
FIRE1 R1 as active-low reset — btn[0] is the *power* button and is
deliberately unused; `done` is left unlocated). Both tops PNR clean
against this LPF on `--85k CABGA381` (Pico 4,691 COMB @56.0 MHz,
rv32 4,280 @73.4 MHz). `fujprog` is in the flake shell for flashing.

Remaining for `rv-7` once the board lands: provision `ecppack`
(.config→.bit; not in nixpkgs — OSS CAD Suite tarball or a prjtrellis
source build are the candidates), flash via fujprog, verify pins
against the physical board, read the console.
