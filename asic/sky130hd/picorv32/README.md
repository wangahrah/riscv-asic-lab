# LibreLane / sky130hd — picorv32_top (rv-4)

Block-level RTL-to-GDS of `rtl/picorv32_top.v` (PicoRV32, RV32IMC +
mul/div + IRQ + counters, native memory interface exposed).

```bash
make asic-sky130    # from repo root; PDK auto-fetched to ./.ciel by ciel
```

First clean run: `RUN_2026-12-25_14-36-50` (LibreLane 3.1.1, OpenROAD
26.4.post6, sky130A `sky130_fd_sc_hd`, `DESIGN_IS_CORE`, 25 ns clock).
Run artifacts are gitignored (`runs/`); this table is the record.

| Metric | Value |
|---|---|
| Magic DRC | clear (0 violations) |
| KLayout DRC | clear |
| Netgen LVS | clear (circuits match) |
| Setup/hold WNS, TNS (all 9 corners) | 0 / 0 at 25 ns |
| Die area | 268,368 µm² (0.268 mm²) |
| Core area | 250,941 µm² |
| Stdcell instances | 16,592 (incl. tap/fill; ~2,374 sequential, ~7,214 multi-input comb) |
| Utilization | 60.8% |
| Routed wirelength | 627,796 µm |
| Total power (STA estimate @25 ns) | 11.22 mW (8.06 internal + 3.16 switching + ~0.2 µW leakage) |
| PDN worst drop (VPWR, nom_tt) | 0.47 mV, 0 grid violations |

GDS (24 MB) and full reports live in
`runs/RUN_2026-12-25_14-36-50/final/` (`gds/`, `metrics.json`, `render/`).
Next tightenings to try: CLOCK_PERIOD below 25 ns until WNS > 0 appears,
then back off — that Fmax hunt is a post-rv-3/rv-5 experiment, not a
signoff claim.
