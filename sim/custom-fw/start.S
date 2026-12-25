	.section .text
	.globl _start
	.globl hard_mul
	.globl hard_mulh
	.globl hard_mulhsu
	.globl hard_mulhu
	.globl hard_div
	.globl hard_divu
	.globl hard_rem
	.globl hard_remu

_start:
	lui sp, 32		# sp = 0x20000 (top of 128 KiB RAM)
	jal ra, main
	ebreak

hard_mul:
	mul a0, a0, a1
	ret

hard_mulh:
	mulh a0, a0, a1
	ret

hard_mulhsu:
	mulhsu a0, a0, a1
	ret

hard_mulhu:
	mulhu a0, a0, a1
	ret

hard_div:
	div a0, a0, a1
	ret

hard_divu:
	divu a0, a0, a1
	ret

hard_rem:
	rem a0, a0, a1
	ret

hard_remu:
	remu a0, a0, a1
	ret
