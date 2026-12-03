// Large 64x64 Matrix Multiply benchmark (> 32 KB L1 D-Cache)
// Working set: 3 x (64x64) x 8B (double) = 96 KB in .bss (capacity & conflict misses)
#include "util.h"
#include <stdint.h>

#define MAT_N 64

static double mat_a[MAT_N * MAT_N] __attribute__((aligned(64)));
static double mat_b[MAT_N * MAT_N] __attribute__((aligned(64)));
static double mat_c[MAT_N * MAT_N] __attribute__((aligned(64)));

static void __attribute__((noinline)) mm_large_kernel(
    int n, const double *a, const double *b, double *c)
{
  for (int i = 0; i < n; i++) {
    for (int j = 0; j < n; j++) {
      double acc = 0.0;
      for (int k = 0; k < n; k++) {
        acc += a[i * n + k] * b[k * n + j];
      }
      c[i * n + j] = acc;
    }
  }
}

int main(int argc, char *argv[])
{
  (void)argc;
  (void)argv;

  // Initialize with small exact integers (products & sums stay exact in IEEE-754 double)
  for (int i = 0; i < MAT_N; i++) {
    for (int j = 0; j < MAT_N; j++) {
      mat_a[i * MAT_N + j] = (double)(((i * 5 + j * 3) & 0xF) + 1);
      mat_b[i * MAT_N + j] = (double)(((i * 7 + j * 11) & 0xF) + 1);
      mat_c[i * MAT_N + j] = 0.0;
    }
  }
  __asm__ volatile("fence" ::: "memory");

  setStats(1);
  mm_large_kernel(MAT_N, mat_a, mat_b, mat_c);
  setStats(0);

  // Verify exact reference values
  for (int i = 0; i < MAT_N; i++) {
    for (int j = 0; j < MAT_N; j++) {
      int64_t ref = 0;
      for (int k = 0; k < MAT_N; k++) {
        int64_t va = ((i * 5 + k * 3) & 0xF) + 1;
        int64_t vb = ((k * 7 + j * 11) & 0xF) + 1;
        ref += va * vb;
      }
      if ((int64_t)mat_c[i * MAT_N + j] != ref) {
        return 1;
      }
    }
  }
  return 0;
}
