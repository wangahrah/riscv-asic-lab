# LibreLane / IHP SG13G2 — picorv32_top (rv-5)

Same `rtl/picorv32_top.v` as the sky130hd run, ported to IHP SG13G2
(`ihp-sg13g2` / `sg13g2_stdcell`, 1.2 V core). First clean run:
`RUN_2026-12-25_14-56-46` (25 ns clock, `DESIGN_IS_CORE`).

| Metric | IHP SG13G2 | sky130hd (rv-4) |
|---|---|---|
| Magic / KLayout DRC | clear | clear |
| Netgen LVS | clear | clear |
| Setup/hold WNS/TNS @25 ns | 0 / 0 | 0 / 0 |
| Die area | 583,853 µm² | 268,368 µm² |
| Core area | 550,503 µm² | 250,941 µm² |
| Stdcell instances | 22,864 | 16,592 |
| Utilization | 61.3% | 60.8% |
| Routed wirelength | 1,088,984 µm | 627,796 µm |
| Total power | 9.88 mW | 11.22 mW |
| Leakage | 15.4 µW | 0.17 µW |

Caveats: identical 25 ns constraint (neither run is Fmax-tightened),
default per-PDK floorplans, one seed each. The ~2.2× area gap is real
process/library difference (default sg13g2_stdcell sizing), not noise;
the power/leakage ordering matches the processes' 1.2 V vs 1.8 V core
and oxide thicknesses. See `asic/README.md`.

## PDK install gotcha (LibreLane 3.1.1 + ciel)

sky130 auto-fetches under `--pdk-root ./.ciel`; IHP does not. Manual steps
used here (`.ciel/` is gitignored local state):

```bash
ciel fetch  --pdk ihp-sg13g2 --pdk-root ./.ciel e73adb4045731ddec21634146d536380057f6a26
ciel enable --pdk ihp-sg13g2 --pdk-root ./.ciel e73adb4045731ddec21634146d536380057f6a26
```

Even then, the 3.1.1 CLI resolved the PDK path to
`.ciel/ciel/sky130/versions/18519922…/ihp-sg13g2` (the first-enabled
PDK's version dir + variant name) and reported "PDK ihp-sg13g2 was not
found". Workaround: symlink that exact path to the real variant dir:

```bash
ln -sfn "$PWD/.ciel/ciel/ihp-sg13/versions/e73adb4045731ddec21634146d536380057f6a26/ihp-sg13g2" \
  .ciel/ciel/sky130/versions/18519922fbe66f4bb44388c662ab9bb1daa19f53/ihp-sg13g2
```

Then `make asic-ihp` runs. Revisit if a future LibreLane pin fixes
multi-PDK root resolution.
