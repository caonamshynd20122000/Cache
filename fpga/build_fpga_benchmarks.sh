#!/usr/bin/env bash
set -e

BMARK_SRC="/data/namcv10/chipyard/toolchains/riscv-tools/riscv-tests/benchmarks"
OUT_DIR="/data/namcv10/Cache/fpga/benchmarks"
SYSCALLS="${OUT_DIR}/syscalls_fpga.c"
LD_SCRIPT="${OUT_DIR}/test_fpga.ld"

if [ -x "/data/namcv10/chipyard-fsa/.conda-env/riscv-tools/bin/riscv64-unknown-elf-gcc" ]; then
    GCC="/data/namcv10/chipyard-fsa/.conda-env/riscv-tools/bin/riscv64-unknown-elf-gcc"
    OBJCOPY="/data/namcv10/chipyard-fsa/.conda-env/riscv-tools/bin/riscv64-unknown-elf-objcopy"
else
    GCC="/tools/Xilinx/Vivado/2024.2/gnu/riscv/lin/riscv64-unknown-elf/bin/riscv64-unknown-elf-gcc"
    OBJCOPY="/usr/bin/riscv64-unknown-elf-objcopy"
fi

BMARKS="dhrystone median mm multiply qsort towers vvadd"
GCC_OPTS="-DPREALLOCATE=1 -mcmodel=medany -static -std=gnu99 -O2 -ffast-math -fno-common -fno-builtin-printf -fno-tree-loop-distribute-patterns -Wno-implicit-int -Wno-implicit-function-declaration -march=rv64gc -mabi=lp64d"
INCS="-I${BMARK_SRC}/../env -I${BMARK_SRC}/common"
for b in $BMARKS; do
    INCS="${INCS} -I${BMARK_SRC}/${b}"
done

LINK_OPTS="-static -nostdlib -nostartfiles -lm -lgcc -T ${LD_SCRIPT}"

for b in $BMARKS; do
    echo "Building ${b}_fpga.{riscv,bin}..."
    if [ "$b" = "mm" ]; then
        SRCS="${OUT_DIR}/src/mm_fpga_main.c ${BMARK_SRC}/mm/mm.c"
    else
        SRCS=$(ls "${BMARK_SRC}/${b}"/*.c "${BMARK_SRC}/${b}"/*.S 2>/dev/null || true)
    fi
    "$GCC" $INCS $GCC_OPTS \
        $SRCS "${SYSCALLS}" "${BMARK_SRC}/common/crt.S" \
        $LINK_OPTS -o "${OUT_DIR}/${b}_fpga.riscv"
    "$OBJCOPY" -O binary "${OUT_DIR}/${b}_fpga.riscv" "${OUT_DIR}/${b}_fpga.bin"
    ls -lh "${OUT_DIR}/${b}_fpga.bin"
done

LARGE_BMARKS="vvadd_large mm_large qsort_large"
for lb in $LARGE_BMARKS; do
    echo "Building ${lb}_fpga.{riscv,bin}..."
    "$GCC" $INCS $GCC_OPTS \
        "${OUT_DIR}/src/${lb}_main.c" "${SYSCALLS}" "${BMARK_SRC}/common/crt.S" \
        $LINK_OPTS -o "${OUT_DIR}/${lb}_fpga.riscv"
    "$OBJCOPY" -O binary "${OUT_DIR}/${lb}_fpga.riscv" "${OUT_DIR}/${lb}_fpga.bin"
    ls -lh "${OUT_DIR}/${lb}_fpga.bin"
done

echo "DONE! All 10 FPGA benchmarks built in ${OUT_DIR}."
