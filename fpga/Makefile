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

.PHONY: sim ecp5 clean sim-rv32 compare ecp5-rv32 ecp5-top ecp5-top-rv32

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

# --- rv-6: custom core (rv32_core) -------------------------------------
# Same workload firmware (hello/sieve/multest, rv32im) on both cores,
# same SoC memory system, cycle counts compared from the TB DONE line.

CUSTOM_DIR = build-custom
FW_CFLAGS = -Os -march=rv32im -mabi=ilp32 -ffreestanding -nostdlib -I../sim/firmware
CUSTOM_OBJS = $(CUSTOM_DIR)/start.o $(CUSTOM_DIR)/main.o $(CUSTOM_DIR)/print.o \
	$(CUSTOM_DIR)/sieve.o $(CUSTOM_DIR)/multest.o $(CUSTOM_DIR)/hello.o \
	$(CUSTOM_DIR)/libgcc-soft.o

$(CUSTOM_DIR):
	mkdir -p $(CUSTOM_DIR)

$(CUSTOM_DIR)/%.o: ../sim/custom-fw/%.S | $(CUSTOM_DIR)
	riscv32-none-elf-gcc -c $(FW_CFLAGS) -o $@ $<

$(CUSTOM_DIR)/%.o: ../sim/custom-fw/%.c | $(CUSTOM_DIR)
	riscv32-none-elf-gcc -c $(FW_CFLAGS) -o $@ $<

$(CUSTOM_DIR)/%.o: ../sim/firmware/%.c | $(CUSTOM_DIR)
	riscv32-none-elf-gcc -c $(FW_CFLAGS) -o $@ $<

$(CUSTOM_DIR)/firmware.elf: $(CUSTOM_OBJS) ../sim/firmware/sections.lds
	riscv32-none-elf-gcc $(FW_CFLAGS) -Wl,--build-id=none,-Bstatic,-T,../sim/firmware/sections.lds,--strip-debug -o $@ $(CUSTOM_OBJS)

$(CUSTOM_DIR)/firmware.bin: $(CUSTOM_DIR)/firmware.elf
	riscv32-none-elf-objcopy -O binary $< $@

$(CUSTOM_DIR)/firmware.hex: $(CUSTOM_DIR)/firmware.bin
	python3 ../sim/firmware/makehex.py $< 32768 > $@

$(CUSTOM_DIR)/firmware16.hex: $(CUSTOM_DIR)/firmware.bin
	python3 ../sim/firmware/makehex.py $< 16384 > $@

tb_rv32_verilator: tb_rv32.cc ../rtl/rv32_core.v ../rtl/rv32_top.v ../rtl/rv32_soc.v
	$(VERILATOR) --cc --exe -Wno-lint -Wno-UNOPTPUBLIC --top-module rv32_soc \
		../rtl/rv32_core.v ../rtl/rv32_top.v ../rtl/rv32_soc.v tb_rv32.cc --Mdir obj_rv32
	$(MAKE) -C obj_rv32 -f Vrv32_soc.mk
	cp obj_rv32/Vrv32_soc $@

sim-rv32: tb_rv32_verilator $(CUSTOM_DIR)/firmware.hex
	./tb_rv32_verilator +firmware=$(CUSTOM_DIR)/firmware.hex

compare: tb_soc_verilator tb_rv32_verilator $(CUSTOM_DIR)/firmware.hex
	@echo "== picorv32_soc, custom fw:"; ./tb_soc_verilator +firmware=$(CUSTOM_DIR)/firmware.hex | tail -3
	@echo "== rv32_soc, custom fw:"; ./tb_rv32_verilator +firmware=$(CUSTOM_DIR)/firmware.hex | tail -3

ecp5-rv32: build-ecp5-rv32/soc.config
	@echo "ecp5-rv32 done: build-ecp5-rv32/soc.config"

build-ecp5-rv32/soc.json: build-ecp5-rv32/firmware.hex ../rtl/rv32_core.v ../rtl/rv32_top.v ../rtl/rv32_soc.v
	cd build-ecp5-rv32 && $(YOSYS) -q -p \
		"read_verilog ../../rtl/rv32_soc.v ../../rtl/rv32_top.v ../../rtl/rv32_core.v; \
		 chparam -set MEM_WORDS 16384 rv32_soc; \
		 synth_ecp5 -top rv32_soc -json soc.json"

build-ecp5-rv32/soc.config: build-ecp5-rv32/soc.json
	$(NEXTPNR_ECP5) --45k --package CABGA381 --json $< --textcfg $@ --freq 25

build-ecp5-rv32/firmware.hex: $(CUSTOM_DIR)/firmware16.hex
	mkdir -p build-ecp5-rv32
	cp $< $@

# --- rv-7: board top (SoC + UART console), ECP5, no LPF yet -------------
# Pin constraints come from the ULX3S schematic once the board is in hand;
# these builds prove synth/PNR of the complete top (auto-placed IO).

ecp5-top: build-ecp5-top/soc.config
	@echo "ecp5-top done: build-ecp5-top/soc.config (picorv32, UART, ULX3S-85F LPF)"

build-ecp5-top/soc.json: build-ecp5-top/firmware.hex ../rtl/ecp5_top.v ../rtl/uart_tx.v ../rtl/picorv32_soc.v ../rtl/picorv32_top.v ../rtl/picorv32.v
	cd build-ecp5-top && $(YOSYS) -q -p \
		"read_verilog ../../rtl/ecp5_top.v ../../rtl/uart_tx.v ../../rtl/picorv32_soc.v ../../rtl/picorv32_top.v ../../rtl/picorv32.v; \
		 chparam -set MEM_WORDS 16384 picorv32_soc; \
		 synth_ecp5 -top ecp5_top -json soc.json"

build-ecp5-top/soc.config: build-ecp5-top/soc.json ulx3s-85f.lpf
	$(NEXTPNR_ECP5) --85k --package CABGA381 --json $< --textcfg $@ --freq 25 --lpf ulx3s-85f.lpf --lpf-allow-unconstrained

build-ecp5-top/firmware.hex: ../sim/firmware/firmware.bin
	mkdir -p build-ecp5-top
	python3 ../sim/firmware/makehex.py $< 16384 > $@

ecp5-top-rv32: build-ecp5-top-rv32/soc.config
	@echo "ecp5-top-rv32 done: build-ecp5-top-rv32/soc.config (rv32_core, UART, ULX3S-85F LPF)"

build-ecp5-top-rv32/soc.json: build-ecp5-top-rv32/firmware.hex ../rtl/ecp5_top.v ../rtl/uart_tx.v ../rtl/rv32_soc.v ../rtl/rv32_top.v ../rtl/rv32_core.v
	cd build-ecp5-top-rv32 && $(YOSYS) -q -p \
		"read_verilog -D RV32_CORE ../../rtl/ecp5_top.v ../../rtl/uart_tx.v ../../rtl/rv32_soc.v ../../rtl/rv32_top.v ../../rtl/rv32_core.v; \
		 chparam -set MEM_WORDS 16384 rv32_soc; \
		 synth_ecp5 -top ecp5_top -json soc.json"

build-ecp5-top-rv32/soc.config: build-ecp5-top-rv32/soc.json ulx3s-85f.lpf
	$(NEXTPNR_ECP5) --85k --package CABGA381 --json $< --textcfg $@ --freq 25 --lpf ulx3s-85f.lpf --lpf-allow-unconstrained

build-ecp5-top-rv32/firmware.hex: $(CUSTOM_DIR)/firmware16.hex
	mkdir -p build-ecp5-top-rv32
	cp $< $@

clean:
	rm -rf tb_soc_verilator obj_soc build-ecp5 tb_rv32_verilator obj_rv32 build-custom build-ecp5-rv32 build-ecp5-top build-ecp5-top-rv32
