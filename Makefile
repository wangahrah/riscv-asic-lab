# riscv-asic-lab — target skeleton.
# Every target here is owned by a roost task (rv-N); until that task lands,
# the target prints its intent instead of pretending to work.

.PHONY: help versions sim fpga asic-sky130 asic-ihp clean

help:
	@grep -E '^[a-zA-Z0-9_-]+:' Makefile | sed 's/:.*//' | tr '\n' ' '; echo

versions: ## rv-1: print pinned toolchain versions (env not yet spiked)
	@echo "rv-1: toolchain env not yet created — see README roadmap."

sim: ## rv-2: Verilator sim of the PicoRV32 demo SoC
	@echo "rv-2: PicoRV32 Verilator harness not yet created."

fpga: ## rv-3: FPGA build (target decision pending: nextpnr vs Vivado/AXKU3)
	@echo "rv-3: FPGA target not yet chosen."

asic-sky130: ## rv-4: LibreLane run, sky130hd, block-level PicoRV32 demo
	@echo "rv-4: LibreLane sky130hd config not yet created."

asic-ihp: ## rv-5: LibreLane run, IHP SG13G2 port of the same RTL
	@echo "rv-5: IHP SG13G2 config not yet created."

clean:
	@echo "clean: nothing generated yet."
