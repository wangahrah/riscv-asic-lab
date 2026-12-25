// Custom-core firmware subset (rv-6): same hello/sieve/multest workload
// as rv-2, minus riscv-tests and IRQ-dependent parts (rv32_core v1 has no
// compressed ISA and no IRQ interface). Compiled rv32im/ilp32; linked with
// the upstream sections.lds so the image layout matches rv-2's.
#include "firmware.h"

int main(void)
{
	hello();
	sieve();
	multest();
	print_str("DONE\n");
	*(volatile uint32_t *)0x20000000 = 123456789;
	while (1)
		__asm__ volatile ("ebreak");
	return 0;
}
