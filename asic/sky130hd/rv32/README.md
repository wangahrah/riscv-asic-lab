# LibreLane / sky130hd — rv32_top custom core (rv-6)

Block-level RTL-to-GDS of `rtl/rv32_top.v` (custom RV32IM core, see
`docs/custom-core.md`). Run artifacts are gitignored (`runs/`).

```bash
make asic-rv32    # from repo root; PDK in ./.ciel
```

Clean run: `RUN_2026-12-25_17-43-05` (LibreLane 3.1.1, sky130A
`sky130_fd_sc_hd`, `DESIGN_IS_CORE`, **32 ns** clock — see below).

| Metric | rv32_top | picorv32_top (rv-4) |
|---|---|---|
| Magic / KLayout DRC | clear | clear |
| Netgen LVS | clear | clear |
| Setup/hold WNS @ constraint | 0 / 0 @32 ns (all corners incl. SS) | 0 / 0 @25 ns |
| Die area | 225,791 µm² (0.226 mm²) | 268,368 µm² |
| Core area | 209,571 µm² | 250,941 µm² |
| Stdcell instances | 15,359 | 16,592 |
| Utilization | 62.6% | 60.8% |
| Routed wirelength | 559,893 µm | 627,796 µm |
| Total power | 5.94 mW @32 ns | 11.22 mW @25 ns |

Timing history (each measured): single-cycle mul missed SS @25 ns by
11.5 ns → iterative mul −5.75 → registered operand reads −3.96 →
registered writeback −2.69 → registered decode −1.37 → registered
reset at 32 ns constraint: **closed, exit 0**. SS critical period is
≈30.6 ns (32.7 MHz worst-corner Fmax) vs PicoRV32 closing 25 ns —
the remaining gap is our ALU case-mux datapath; see
`docs/custom-core.md` for the iteration record.
