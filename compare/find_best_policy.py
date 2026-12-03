#!/usr/bin/env python3
import random

# ==============================================================================
# 1. Exact Benchmark Trace Generators (Matching FPGA .riscv / .bin binaries)
# ==============================================================================
def gen_mm_large():
    ops = []
    for i in range(64):
        for j in range(64):
            ops.append((0, 0x80012b00 + ((i * 64 + j) << 3)))
            ops.append((1, 0x8000ab00 + ((i * 64 + j) << 3)))
            ops.append((2, 0x80002b00 + ((i * 64 + j) << 3)))
    w = len(ops)
    for i in range(64):
        for j in range(64):
            for k in range(64):
                ops.append((0, 0x80012b00 + ((i * 64 + k) << 3)))
                ops.append((1, 0x8000ab00 + ((k * 64 + j) << 3)))
            ops.append((2, 0x80002b00 + ((i * 64 + j) << 3)))
    return w, ops

def gen_vvadd_large():
    ops = []
    for i in range(16384):
        ops.append((0, 0x80042a80 + (i << 3)))
        ops.append((1, 0x80022a80 + (i << 3)))
        ops.append((2, 0x80002a80 + (i << 3)))
    w = len(ops)
    for i in range(16384):
        ops.append((0, 0x80042a80 + (i << 3)))
        ops.append((1, 0x80022a80 + (i << 3)))
        ops.append((2, 0x80002a80 + (i << 3)))
    return w, ops

def gen_vvadd_ovl():
    ops = []
    for i in range(16384):
        ops.append((0, 0x80042a80 + (i << 3)))
        ops.append((1, 0x80022a80 + (i << 3)))
        ops.append((2, 0x80002a80 + (i << 3)))
    w = len(ops)
    for i in range(16384):
        ops.append((0, 0x80042a80 + (i << 3)))
        if i > 0:
            ops.append((2, 0x80002a80 + ((i - 1) << 3)))
        ops.append((1, 0x80022a80 + (i << 3)))
    ops.append((2, 0x80002a80 + (16383 << 3)))
    return w, ops

def gen_qsort_large():
    N = 8192
    INSERTION_THRESHOLD = 10
    base = 0x80002bc0
    stack_base = 0x80021d00
    arr = [0] * N
    ops = []

    rng = 0x123456789ABCDEF0
    MASK64 = (1 << 64) - 1
    for i in range(N):
        rng = (rng * 6364136223846793005 + 1442695040888963407) & MASK64
        val = rng >> 16
        if val >= (1 << 63):
            val -= (1 << 64)
        if i & 1:
            val = -val
        arr[i] = val
        ops.append((2, base + (i << 3)))

    w = len(ops)

    def rd(idx):
        ops.append((0, base + (idx << 3)))
        return arr[idx]

    def wr(idx, val):
        ops.append((2, base + (idx << 3)))
        arr[idx] = val

    def st_push(sp, val):
        ops.append((2, stack_base + (sp << 3)))

    def st_pop(sp):
        ops.append((0, stack_base + (sp << 3)))

    ir = N
    l = 1
    stack = [0] * 64
    stackp = 0

    while True:
        if ir - l < INSERTION_THRESHOLD:
            lo = l - 1
            hi = ir
            for i in range(lo + 1, hi):
                value = rd(i)
                j = i
                while True:
                    prev = rd(j - 1)
                    if value < prev:
                        wr(j, prev)
                        j -= 1
                        if j == lo:
                            break
                    else:
                        break
                wr(j, value)
            if stackp == 0:
                break
            ir = stack[stackp]; st_pop(stackp); stackp -= 1
            l  = stack[stackp]; st_pop(stackp); stackp -= 1
        else:
            mid = (l + ir) // 2 - 1
            t0 = rd(mid); t1 = rd(l); wr(mid, t1); wr(l, t0)
            a_lm1 = rd(l - 1); a_irm1 = rd(ir - 1)
            if a_lm1 > a_irm1:
                wr(l - 1, a_irm1); wr(ir - 1, a_lm1)
            a_l = rd(l); a_irm1 = rd(ir - 1)
            if a_l > a_irm1:
                wr(l, a_irm1); wr(ir - 1, a_l)
            a_lm1 = rd(l - 1); a_l = rd(l)
            if a_lm1 > a_l:
                wr(l - 1, a_l); wr(l, a_lm1)

            i = l + 1
            j = ir
            a = rd(l)

            while True:
                while True:
                    vi = rd(i)
                    i += 1
                    if not (vi < a):
                        break
                while True:
                    vj = rd(j - 2)
                    j -= 1
                    if not (vj > a):
                        break
                if j < i:
                    break
                wr(i - 1, vj)
                wr(j - 1, vi)

            vj_m1 = rd(j - 1)
            wr(l, vj_m1)
            wr(j - 1, a)
            stackp += 2

            if ir - i + 1 >= j - l:
                stack[stackp] = ir;     st_push(stackp, ir)
                stack[stackp - 1] = i;  st_push(stackp - 1, i)
                ir = j - 1
            else:
                stack[stackp] = j - 1;  st_push(stackp, j - 1)
                stack[stackp - 1] = l;  st_push(stackp - 1, l)
                l = i

    assert all(arr[k] <= arr[k+1] for k in range(N-1)), "Quicksort failed!"
    return w, ops

# ==============================================================================
# 2. Policy Simulator
# ==============================================================================
def run_sim(w_len, ops, mode):
    S, W = 64, 8
    tags = [[-1]*W for _ in range(S)]
    valid = [[False]*W for _ in range(S)]
    rrpv = [[3]*W for _ in range(S)]
    plru = [[0]*7 for _ in range(S)]
    mru = [0]*S
    ptr = [0]*S
    last_ins = [-1]*S
    fresh = [[False]*W for _ in range(S)]
    lfsr = 0xACE1
    misses = 0

    for idx, (kind, addr) in enumerate(ops):
        line = addr >> 6
        s = line & 0x3F
        t = line >> 6
        hit = -1
        for w in range(W):
            if valid[s][w] and tags[s][w] == t:
                hit = w
                break
        if hit != -1:
            mru[s] = hit
            w2, w1, w0 = (hit>>2)&1, (hit>>1)&1, hit&1
            plru[s][0] = 1 - w2
            plru[s][1 if w2==0 else 2] = 1 - w1
            plru[s][3 + (w2<<1) + w1] = 1 - w0
            rrpv[s][hit] = 0
            fresh[s][hit] = False
            continue

        if idx >= w_len:
            misses += 1

        vw = -1
        for w in range(W):
            if not valid[s][w]:
                vw = w
                break

        if vw == -1:
            if mode == "NMRU":
                vw = (mru[s] + 1) % W
            elif mode == "PLRU":
                b2 = plru[s][0]
                b1 = plru[s][2 if b2 else 1]
                b0 = plru[s][3 + (b2<<1) + b1]
                vw = (b2<<2) | (b1<<1) | b0
            elif mode == "LFSR":
                vw = lfsr & 7
                lfsr = ((lfsr >> 1) ^ (0xB400 if (lfsr & 1) else 0)) & 0xFFFF
            elif mode == "SRRIP2_FIXED":
                mx = max(rrpv[s])
                delta = 3 - mx
                if delta > 0:
                    for w in range(W):
                        rrpv[s][w] = min(3, rrpv[s][w] + delta)
                for w in range(W):
                    if rrpv[s][w] == 3:
                        vw = w
                        break
            elif mode == "SRRIP2_GRADUAL_AGE":
                # Victim is first way with highest rrpv
                mx = max(rrpv[s])
                delta = 3 - mx
                for w in range(W):
                    if rrpv[s][w] == mx:
                        vw = w
                        break
                # Age other ways: if delta > 0, add delta; else if rrpv < 2, add 1 (0->1->2)
                for w in range(W):
                    if w != vw:
                        if delta > 0:
                            rrpv[s][w] = min(3, rrpv[s][w] + delta)
                        elif rrpv[s][w] < 2:
                            rrpv[s][w] += 1
            elif mode == "SRRIP2_AGE_0TO1":
                mx = max(rrpv[s])
                delta = 3 - mx
                for w in range(W):
                    if rrpv[s][w] == mx:
                        vw = w
                        break
                for w in range(W):
                    if w != vw:
                        if delta > 0:
                            rrpv[s][w] = min(3, rrpv[s][w] + delta)
                        elif rrpv[s][w] == 0:
                            rrpv[s][w] = 1
            elif mode == "SRRIP2_NO_SELF":
                cands = [w for w in range(W) if w != last_ins[s]]
                mx = max(rrpv[s][w] for w in cands)
                delta = 3 - mx
                for w in cands:
                    if rrpv[s][w] == mx:
                        vw = w
                        break
                for w in range(W):
                    if w != vw and w != last_ins[s]:
                        rrpv[s][w] = min(3, rrpv[s][w] + delta)
            elif mode == "SRRIP2_NO_SELF_GRAD":
                cands = [w for w in range(W) if w != last_ins[s]]
                mx = max(rrpv[s][w] for w in cands)
                delta = 3 - mx
                for w in cands:
                    if rrpv[s][w] == mx:
                        vw = w
                        break
                for w in range(W):
                    if w != vw:
                        if delta > 0 and w != last_ins[s]:
                            rrpv[s][w] = min(3, rrpv[s][w] + delta)
                        elif rrpv[s][w] < 2:
                            rrpv[s][w] += 1
            elif mode == "SRRIP2_NMRU_TIE":
                # Among ways with max(rrpv), pick starting from (mru[s]+1)%8!
                mx = max(rrpv[s])
                delta = 3 - mx
                for step in range(1, W + 1):
                    w = (mru[s] + step) % W
                    if rrpv[s][w] == mx:
                        vw = w
                        break
                for w in range(W):
                    if w != vw and delta > 0:
                        rrpv[s][w] = min(3, rrpv[s][w] + delta)
            elif mode == "SRRIP2_HIGH_WAY_ONLY":
                # What if Ways 6,7 are thrash buffers (or scan 7..0) while Ways 0..5 use NMRU/SRRIP?
                mx = max(rrpv[s])
                delta = 3 - mx
                for w in range(W - 1, -1, -1):
                    if rrpv[s][w] == mx:
                        vw = w
                        break
                for w in range(W):
                    if w != vw and delta > 0:
                        rrpv[s][w] = min(3, rrpv[s][w] + delta)

        valid[s][vw] = True
        tags[s][vw] = t
        mru[s] = vw
        last_ins[s] = vw
        fresh[s][vw] = True
        w2, w1, w0 = (vw>>2)&1, (vw>>1)&1, vw&1
        plru[s][0] = 1 - w2
        plru[s][1 if w2==0 else 2] = 1 - w1
        plru[s][3 + (w2<<1) + w1] = 1 - w0
        rrpv[s][vw] = 2

    return misses

if __name__ == "__main__":
    traces = [
        ("mm_large",    gen_mm_large()),
        ("qsort_large", gen_qsort_large()),
        ("vvadd_large", gen_vvadd_large()),
        ("vvadd_ovl",   gen_vvadd_ovl()),
    ]
    modes = [
        "NMRU",
        "PLRU",
        "LFSR",
        "SRRIP2_FIXED",
        "SRRIP2_GRADUAL_AGE",
        "SRRIP2_AGE_0TO1",
        "SRRIP2_NO_SELF",
        "SRRIP2_NO_SELF_GRAD",
        "SRRIP2_NMRU_TIE",
        "SRRIP2_HIGH_WAY_ONLY",
    ]
    print(f"{'Policy':22s} | {'mm_large':>10s} | {'qsort_large':>11s} | {'vvadd_large':>11s} | {'vvadd_ovl':>10s}")
    print("-" * 77)
    for m in modes:
        res = [run_sim(w, ops, m) for _, (w, ops) in traces]
        print(f"{m:22s} | {res[0]:10d} | {res[1]:11d} | {res[2]:11d} | {res[3]:10d}")
