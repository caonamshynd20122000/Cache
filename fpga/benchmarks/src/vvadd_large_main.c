// Large Vector-Vector Add benchmark (> 32 KB L1 D-Cache)
// Working set: 3 x 16384 x 8B (double) = 384 KB in .bss (avoids 128 KB stack limit)
#include "util.h"
#include <stdint.h>

#define LARGE_VVADD_N 16384

static double vv_a[LARGE_VVADD_N] __attribute__((aligned(64)));
static double vv_b[LARGE_VVADD_N] __attribute__((aligned(64)));
static double vv_c[LARGE_VVADD_N] __attribute__((aligned(64)));

static void __attribute__((noinline)) vvadd_large(int n, const double *a, const double *b, double *c)
{
  for (int i = 0; i < n; i++) {
    c[i] = a[i] + b[i];
  }
}

int main(int argc, char *argv[])
{
  (void)argc;
  (void)argv;

  // Deterministic integer-exact double initialization before measurement
  for (int i = 0; i < LARGE_VVADD_N; i++) {
    vv_a[i] = (double)(((i * 7) + 3) & 0x3FF);
    vv_b[i] = (double)(((i * 13) + 5) & 0x3FF);
    vv_c[i] = 0.0;
  }
  __asm__ volatile("fence" ::: "memory");

  setStats(1);
  vvadd_large(LARGE_VVADD_N, vv_a, vv_b, vv_c);
  setStats(0);

  for (int i = 0; i < LARGE_VVADD_N; i++) {
    double expected = (double)((((i * 7) + 3) & 0x3FF) + (((i * 13) + 5) & 0x3FF));
    if (vv_c[i] != expected) {
      return 1;
    }
  }
  return 0;
}
