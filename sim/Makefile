# PicoRV32 Verilator demo (rv-2).
#
# Adapted from upstream YosysHQ/picorv32 @ ef203c2 (archived Sep 2026, ISC):
# testbench.v waits on firmware/firmware.hex, prints chars written to
# 0x10000000, and declares "ALL TESTS PASSED." when firmware writes
# 123456789 to 0x20000000. Deviations from upstream: toolchain prefix points
# at the flake's riscv32-none-elf-gcc (the riscv64-none-elf GCC has no RV32
# multilibs and cannot link this firmware), -Werror dropped (GCC 16 vs 2021
# code), Verilator needs -Wno-UNOPTPUBLIC on 5.054, testbench.cc gained a
# cycle timeout. Everything else is upstream's flow.
#
# libgcc deviation: nixpkgs' riscv32 GCC is single-multilib (ilp32d default)
# and its libgcc soft-float helpers use FP registers — unusable here. So we
# compile true rv32imac/ilp32 and link firmware/libgcc-soft.c, a small
# integer-only helper subset, instead of -lgcc. `make check-fp` additionally
# verifies by disassembly that no FP instructions reached the binary.

SHELL = bash
PYTHON = python3
VERILATOR = verilator
TOOLCHAIN_PREFIX = riscv32-none-elf-
COMPRESSED_ISA = C
MARCH = rv32imac
MABI = ilp32

TEST_OBJS = $(addsuffix .o,$(basename $(wildcard tests/*.S)))
FIRMWARE_OBJS = firmware/start.o firmware/irq.o firmware/print.o firmware/hello.o firmware/sieve.o firmware/multest.o firmware/stats.o firmware/libgcc-soft.o
GCC_WARNS = -Wall -Wextra -Wshadow -Wpointer-arith -Wcast-qual -Wcast-align -Wwrite-strings
GCC_WARNS += -Wredundant-decls -Wstrict-prototypes -Wmissing-prototypes -pedantic

.PHONY: run clean firmware check-fp

run: testbench_verilator firmware/firmware.hex check-fp
	./testbench_verilator

# PicoRV32 here has no FPU. Fail the run if disassembly finds any FP
# instructions in the firmware.
check-fp: firmware/firmware.elf
	@if $(TOOLCHAIN_PREFIX)objdump -d $< | grep -wE 'flw|fsw|fld|fsd|fadd|fsub|fmul|fdiv|fmadd|fmsub|fnmadd|fnmsub|fcvt|fmv|feq|flt|fle|fclass|fsgnj|fmin|fmax' >/dev/null; then \
		echo "check-fp: FP instructions found in firmware — PicoRV32 config has no FPU"; exit 1; \
	else echo "check-fp: no FP instructions in firmware"; fi

testbench_verilator: testbench.v testbench.cc ../rtl/picorv32.v
	$(VERILATOR) --cc --exe -Wno-lint -Wno-UNOPTPUBLIC -trace --top-module picorv32_wrapper \
		testbench.v ../rtl/picorv32.v testbench.cc -DCOMPRESSED_ISA \
		--Mdir testbench_verilator_dir
	$(MAKE) -C testbench_verilator_dir -f Vpicorv32_wrapper.mk
	cp testbench_verilator_dir/Vpicorv32_wrapper $@

firmware: firmware/firmware.hex

firmware/firmware.hex: firmware/firmware.bin firmware/makehex.py
	$(PYTHON) firmware/makehex.py $< 32768 > $@

firmware/firmware.bin: firmware/firmware.elf
	$(TOOLCHAIN_PREFIX)objcopy -O binary $< $@
	chmod -x $@

firmware/firmware.elf: $(FIRMWARE_OBJS) $(TEST_OBJS) firmware/sections.lds
	$(TOOLCHAIN_PREFIX)gcc -Os -mabi=$(MABI) -march=$(MARCH) -ffreestanding -nostdlib -o $@ \
		-Wl,--build-id=none,-Bstatic,-T,firmware/sections.lds,-Map,firmware/firmware.map,--strip-debug \
		$(FIRMWARE_OBJS) $(TEST_OBJS)
	chmod -x $@

firmware/start.o: firmware/start.S
	$(TOOLCHAIN_PREFIX)gcc -c -mabi=$(MABI) -march=$(MARCH) -o $@ $<

firmware/%.o: firmware/%.c
	$(TOOLCHAIN_PREFIX)gcc -c -mabi=$(MABI) -march=$(MARCH) -Os --std=c99 $(GCC_WARNS) -ffreestanding -nostdlib -o $@ $<

tests/%.o: tests/%.S tests/riscv_test.h tests/test_macros.h
	$(TOOLCHAIN_PREFIX)gcc -c -mabi=$(MABI) -march=$(MARCH) -o $@ -DTEST_FUNC_NAME=$(notdir $(basename $<)) \
		-DTEST_FUNC_TXT='"$(notdir $(basename $<))"' -DTEST_FUNC_RET=$(notdir $(basename $<))_ret $<

clean:
	rm -rf testbench_verilator testbench_verilator_dir testbench.vcd testbench.trace
	rm -f firmware/*.o firmware/*.elf firmware/*.bin firmware/*.hex firmware/*.map tests/*.o
