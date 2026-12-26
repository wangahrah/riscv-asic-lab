# riscv-asic-lab — target skeleton.
# Every target here is owned by a roost task (rv-N); until that task lands,
# the target prints its intent instead of pretending to work.

.PHONY: help versions devshell sim fpga asic-sky130 asic-ihp asic-rv32 clean

# nix develop enters the pinned flake shell (rv-1). --accept-flake-config
# trusts the FOSSi binary cache declared in flake.nix; without it Nix would
# try to build OpenROAD & friends from source.
NIX_DEV = nix develop --accept-flake-config

help:
	@grep -E '^[a-zA-Z0-9_-]+:' Makefile | sed 's/:.*//' | tr '\n' ' '; echo

versions: ## rv-1: print pinned toolchain versions (enters the flake shell if needed)
	@if command -v librelane >/dev/null 2>&1; then bash scripts/versions.sh; \
	else $(NIX_DEV) --command make versions; fi

devshell: ## rv-1: interactive shell with the pinned toolchain
	$(NIX_DEV)

sim: ## rv-2: Verilator sim of the PicoRV32 demo SoC (firmware -> ALL TESTS PASSED)
	@if command -v riscv32-none-elf-gcc >/dev/null 2>&1; then $(MAKE) -C sim run; \
	else $(NIX_DEV) --command make -C sim run; fi

fpga: ## rv-3: ECP5 build of the demo SoC (generic 45F; board tops: fpga/Makefile ecp5-top*)
	@if command -v nextpnr-ecp5 >/dev/null 2>&1; then $(MAKE) -C fpga ecp5; \
	else $(NIX_DEV) --command make -C fpga ecp5; fi

asic-sky130: ## rv-4: LibreLane run, sky130hd, block-level PicoRV32 demo
	@if command -v librelane >/dev/null 2>&1; then \
		librelane --pdk-root ./.ciel asic/sky130hd/picorv32/config.json; \
	else $(NIX_DEV) --command librelane --pdk-root ./.ciel asic/sky130hd/picorv32/config.json; fi

asic-ihp: ## rv-5: LibreLane run, IHP SG13G2 port of the same RTL
	@if command -v librelane >/dev/null 2>&1; then \
		librelane --pdk-root ./.ciel asic/ihp-sg13g2/picorv32/config.json; \
	else $(NIX_DEV) --command librelane --pdk-root ./.ciel asic/ihp-sg13g2/picorv32/config.json; fi

asic-rv32: ## rv-6: LibreLane run, sky130hd, custom rv32_core
	@if command -v librelane >/dev/null 2>&1; then \
		librelane --pdk-root ./.ciel asic/sky130hd/rv32/config.json; \
	else $(NIX_DEV) --command librelane --pdk-root ./.ciel asic/sky130hd/rv32/config.json; fi

clean:
	@echo "clean: nothing generated yet."
