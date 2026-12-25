/* Minimal soft-libgcc subset for rv32imac/ilp32 bare-metal firmware.
 *
 * Why this exists: nixpkgs' riscv32-none-elf GCC is single-multilib with
 * an ilp32d default, and its libgcc soft-float helpers use FP registers —
 * unusable on our FPU-less PicoRV32. Rather than fight the ABI, we link
 * no libgcc and provide the integer helpers the firmware actually calls,
 * implemented here from 32-bit operations only.
 *
 * Division-by-zero and overflow follow RISC-V instruction semantics
 * (div by zero -> -1/quotient all-ones, rem -> dividend), matching what
 * the equivalent hardware instructions produce.
 */
#include <stdint.h>

typedef uint32_t u32;
typedef uint64_t u64;
typedef int32_t i32;
typedef int64_t i64;

/* --- 32-bit helpers via hardware M instructions --- */

i32 __mulsi3(i32 a, i32 b) { i32 r; __asm__("mul %0,%1,%2" : "=r"(r) : "r"(a), "r"(b)); return r; }
i32 __divsi3(i32 a, i32 b) { i32 r; __asm__("div %0,%1,%2" : "=r"(r) : "r"(a), "r"(b)); return r; }
i32 __modsi3(i32 a, i32 b) { i32 r; __asm__("rem %0,%1,%2" : "=r"(r) : "r"(a), "r"(b)); return r; }
u32 __udivsi3(u32 a, u32 b) { u32 r; __asm__("divu %0,%1,%2" : "=r"(r) : "r"(a), "r"(b)); return r; }
u32 __umodsi3(u32 a, u32 b) { u32 r; __asm__("remu %0,%1,%2" : "=r"(r) : "r"(a), "r"(b)); return r; }

/* --- 64-bit multiply from 32x32 pieces --- */

static u64 mul32(u32 a, u32 b)
{
    u32 lo, hi;
    __asm__("mul %0,%1,%2" : "=r"(lo) : "r"(a), "r"(b));
    __asm__("mulhu %0,%1,%2" : "=r"(hi) : "r"(a), "r"(b));
    return ((u64)hi << 32) | lo;
}

u64 __muldi3(u64 a, u64 b)
{
    u32 al = (u32)a, ah = (u32)(a >> 32);
    u32 bl = (u32)b, bh = (u32)(b >> 32);
    u64 p0 = mul32(al, bl);
    u64 p1 = mul32(al, bh);
    u64 p2 = mul32(ah, bl);
    /* ah*bh<<64 is dropped by u64 wraparound, as required. */
    return p0 + (p1 << 32) + (p2 << 32);
}

/* --- 64-bit shift helpers from 32-bit halves --- */

u64 __ashldi3(u64 a, int n)
{
    u32 lo = (u32)a, hi = (u32)(a >> 32);
    n &= 63;
    if (n == 0) return a;
    if (n < 32) return ((u64)((hi << n) | (lo >> (32 - n))) << 32) | (u32)(lo << n);
    return (u64)(lo << (n - 32)) << 32;
}

u64 __lshrdi3(u64 a, int n)
{
    u32 lo = (u32)a, hi = (u32)(a >> 32);
    n &= 63;
    if (n == 0) return a;
    if (n < 32) return ((u64)(hi >> n) << 32) | (u32)((lo >> n) | (hi << (32 - n)));
    return (u64)(hi >> (n - 32));
}

i64 __ashrdi3(i64 a, int n)
{
    u32 lo = (u32)a, hi = (u32)(a >> 32);
    n &= 63;
    if (n == 0) return a;
    if (n < 32) {
        u32 nhi = (i32)hi >> n;
        u32 nlo = (lo >> n) | (hi << (32 - n));
        return (i64)(((u64)nhi << 32) | nlo);
    }
    {
        u32 nhi = (i32)hi >> 31;
        u32 nlo = (i32)hi >> (n - 32);
        return (i64)(((u64)nhi << 32) | nlo);
    }
}

/* --- 64-bit divide/modulo: bitwise long division on 32-bit ops only --- */

static u64 udivmod64(u64 n, u64 d, u64 *rem)
{
    u64 q = 0, r = 0;
    int i;
    for (i = 63; i >= 0; i--) {
        r = (r << 1) | (u32)((n >> i) & 1);
        if (r >= d) { r -= d; q |= (u64)1 << i; }
    }
    *rem = r;
    return q;
}

u64 __divmoddi4(u64 n, u64 d, u64 *r) { return udivmod64(n, d, r); }
u64 __udivdi3(u64 a, u64 b) { u64 r; return udivmod64(a, b, &r); }
u64 __umoddi3(u64 a, u64 b) { u64 r; udivmod64(a, b, &r); return r; }

i64 __divdi3(i64 a, i64 b)
{
    u64 ua, ub, q;
    if (b == 0) return -1;
    ua = a < 0 ? (u64)0 - (u64)a : (u64)a;
    ub = b < 0 ? (u64)0 - (u64)b : (u64)b;
    q = __udivdi3(ua, ub);
    return ((a < 0) != (b < 0)) ? (i64)(0 - q) : (i64)q;
}

i64 __moddi3(i64 a, i64 b)
{
    u64 ua, ub, r;
    if (b == 0) return a;
    ua = a < 0 ? (u64)0 - (u64)a : (u64)a;
    ub = b < 0 ? (u64)0 - (u64)b : (u64)b;
    r = __umoddi3(ua, ub);
    return a < 0 ? (i64)(0 - r) : (i64)r;
}

/* --- bit counting helpers --- */

int __clzsi2(u32 x)
{
    int n = 0;
    u32 m = 0x80000000u;
    if (x == 0) return 32;
    while ((x & m) == 0) { n++; m >>= 1; }
    return n;
}

int __ctzsi2(u32 x)
{
    int n = 0;
    if (x == 0) return 32;
    while ((x & 1) == 0) { x >>= 1; n++; }
    return n;
}

int __popcountsi2(u32 x)
{
    int n = 0;
    while (x) { x &= x - 1; n++; }
    return n;
}

int __paritysi2(u32 x) { return __popcountsi2(x) & 1; }

int __clzdi2(u64 x)
{
    u32 hi = (u32)(x >> 32);
    if (hi) return __clzsi2(hi);
    return 32 + __clzsi2((u32)x);
}

int __ctzdi2(u64 x)
{
    u32 lo = (u32)x;
    if (lo) return __ctzsi2(lo);
    return 32 + __ctzsi2((u32)(x >> 32));
}

int __popcountdi2(u64 x) { return __popcountsi2((u32)x) + __popcountsi2((u32)(x >> 32)); }
int __paritydi2(u64 x) { return __popcountdi2(x) & 1; }
int __ffsdi2(u64 x) { return x ? __ctzdi2(x) + 1 : 0; }
