// Large Quicksort benchmark (> 32 KB L1 D-Cache)
// Working set: 8192 x int64_t = 64 KB in .bss (random memory accesses across 64 KB)
#include "util.h"
#include <stdint.h>
#include <stddef.h>

#define LARGE_QSORT_N 8192
#define INSERTION_THRESHOLD 10
#define NSTACK 64

typedef int64_t qtype;

static qtype q_data[LARGE_QSORT_N] __attribute__((aligned(64)));

#define SWAP(a, b) do { qtype temp = (a); (a) = (b); (b) = temp; } while (0)
#define SWAP_IF_GREATER(a, b) do { if ((a) > (b)) SWAP(a, b); } while (0)

static void insertion_sort(size_t n, qtype arr[])
{
  qtype *i, *j, value;
  for (i = arr + 1; i < arr + n; i++) {
    value = *i;
    j = i;
    while (value < *(j - 1)) {
      *j = *(j - 1);
      if (--j == arr)
        break;
    }
    *j = value;
  }
}

static void __attribute__((noinline)) sort_large(size_t n, qtype arr[])
{
  qtype *ir = arr + n;
  qtype *l  = arr + 1;
  qtype *stack[NSTACK];
  qtype **stackp = stack;

  for (;;) {
    if (ir - l < INSERTION_THRESHOLD) {
      insertion_sort((size_t)(ir - l + 1), l - 1);
      if (stackp == stack)
        break;
      ir = *stackp--;
      l  = *stackp--;
    } else {
      SWAP(arr[((l - arr) + (ir - arr)) / 2 - 1], l[0]);
      SWAP_IF_GREATER(l[-1], ir[-1]);
      SWAP_IF_GREATER(l[0],  ir[-1]);
      SWAP_IF_GREATER(l[-1], l[0]);

      qtype *i = l + 1;
      qtype *j = ir;
      qtype a  = l[0];

      for (;;) {
        while (*i++ < a);
        while (*(j-- - 2) > a);
        if (j < i)
          break;
        SWAP(i[-1], j[-1]);
      }

      l[0] = j[-1];
      j[-1] = a;
      stackp += 2;

      if (ir - i + 1 >= j - l) {
        stackp[0]  = ir;
        stackp[-1] = i;
        ir = j - 1;
      } else {
        stackp[0]  = j - 1;
        stackp[-1] = l;
        l = i;
      }
    }
  }
}

int main(int argc, char *argv[])
{
  (void)argc;
  (void)argv;

  // Deterministic PRNG filling 64 KB unsorted int64 array; compute XOR & sum invariants
  uint64_t rng = 0x123456789ABCDEF0ULL;
  uint64_t expected_xor = 0;
  uint64_t expected_sum = 0;

  for (int i = 0; i < LARGE_QSORT_N; i++) {
    rng = rng * 6364136223846793005ULL + 1442695040888963407ULL;
    qtype val = (qtype)(int64_t)(rng >> 16); // non-negative/signed mix, avoids overflow edge
    if (i & 1) val = -val;
    q_data[i] = val;
    expected_xor ^= (uint64_t)val;
    expected_sum += (uint64_t)val;
  }
  __asm__ volatile("fence" ::: "memory");

  setStats(1);
  sort_large(LARGE_QSORT_N, q_data);
  setStats(0);

  uint64_t got_xor = (uint64_t)q_data[0];
  uint64_t got_sum = (uint64_t)q_data[0];
  for (int i = 1; i < LARGE_QSORT_N; i++) {
    if (q_data[i - 1] > q_data[i]) {
      return 1;
    }
    got_xor ^= (uint64_t)q_data[i];
    got_sum += (uint64_t)q_data[i];
  }
  if (got_xor != expected_xor || got_sum != expected_sum) {
    return 1;
  }
  return 0;
}
