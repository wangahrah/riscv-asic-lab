# ASIC backends

One RTL (`rtl/picorv32_top.v`), two open PDKs, same LibreLane flow,
same 25 ns constraint, one seed each. The point is process comparison
experience, not signoff numbers.

| | sky130hd (rv-4) | IHP SG13G2 (rv-5) |
|---|---|---|
| PDK / SCL | sky130A / sky130_fd_sc_hd | ihp-sg13g2 / sg13g2_stdcell |
| Core supply | 1.8 V | 1.2 V |
| DRC (Magic+KLayout) / LVS | clear / clear | clear / clear |
| WNS/TNS @25 ns (all corners) | 0 | 0 |
| Die area | 0.268 mm² | 0.584 mm² |
| Stdcell instances | 16,592 | 22,864 |
| Utilization | 60.8% | 61.3% |
| Wirelength | 0.628 m | 1.089 m |
| Total power | 11.22 mW | 9.88 mW |
| Leakage | 0.17 µW | 15.4 µW |

Details: `sky130hd/picorv32/README.md`, `ihp-sg13g2/picorv32/README.md`
(the IHP one includes a LibreLane 3.1.1 ciel/multi-PDK workaround).
