# FPGA flow for the PicoRV32 demo SoC (rv-3).
#
# Targets:
#   sim   - Verilator-check picorv32_soc with the rv-2 firmware (128 KiB RAM)
#   ecp5  - Yosys synth_ecp5 + nextpnr-ecp5 for a generic LFE5U-45F
#           (64 KiB RAM; bitstream .config, no board-specific pinout yet —
#           the board decision is the deferred half of rv-3)
#
# Deviations/decisions: no LPF pin constraints yet (board TBD), so IO
# placement is left to nextpnr defaults and the .config is a build proof,
# not a board-ready bitstream.

SHELL = bash
VERILATOR = verilator
YOSYS = yosys
NEXTPNR_ECP5 = nextpnr-ecp5

RTL = ../rtl/picorv32.v ../rtl/picorv32_top.v ../rtl/picorv32_soc.v

.PHONY: sim ecp5 clean

sim: tb_soc_verilator ../sim/firmware/firmware.hex
	./tb_soc_verilator +firmware=../sim/firmware/firmware.hex

tb_soc_verilator: tb_soc.cc $(RTL)
	$(VERILATOR) --cc --exe -Wno-lint -Wno-UNOPTPUBLIC --top-module picorv32_soc \
		$(RTL) tb_soc.cc --Mdir obj_soc
	$(MAKE) -C obj_soc -f Vpicorv32_soc.mk
	cp obj_soc/Vpicorv32_soc $@

../sim/firmware/firmware.hex:
	$(MAKE) -C ../sim firmware/firmware.hex

ecp5: build-ecp5/soc.config
	@echo "ecp5 build done: build-ecp5/soc.config (generic LFE5U-45F, no LPF)"

build-ecp5/soc.json: build-ecp5/firmware.hex $(RTL)
	cd build-ecp5 && $(YOSYS) -q -p \
		"read_verilog ../../rtl/picorv32_soc.v ../../rtl/picorv32_top.v ../../rtl/picorv32.v; \
		 chparam -set MEM_WORDS 16384 picorv32_soc; \
		 synth_ecp5 -top picorv32_soc -json soc.json"

build-ecp5/soc.config: build-ecp5/soc.json
	$(NEXTPNR_ECP5) --45k --package CABGA381 --json $< --textcfg $@ --freq 25

# 64 KiB firmware image (16384 words) for the ECP5 build
build-ecp5/firmware.hex: ../sim/firmware/firmware.bin
	mkdir -p build-ecp5
	python3 ../sim/firmware/makehex.py $< 16384 > $@

../sim/firmware/firmware.bin:
	$(MAKE) -C ../sim firmware/firmware.bin

clean:
	rm -rf tb_soc_verilator obj_soc build-ecp5
