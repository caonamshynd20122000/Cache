#!/usr/bin/env python3
from find_best_policy import gen_mm_large, gen_vvadd_large, gen_vvadd_ovl, gen_qsort_large

def sim_test(w_len, ops, policy):
    S, W = 64, 8
    tags = [[-1]*W for _ in range(S)]
    valid = [[False]*W for _ in range(S)]
    dirty = [[False]*W for _ in range(S)]
    rrpv = [[3]*W for _ in range(S)]
    mru = [0]*S
    last_alloc = [0]*S
    misses = 0
    dirty_evicts = 0

    prev_miss_set = 0
    stride8_cnt = 0
    srrip_active = False
    hit_decay = 0

    for idx, (kind, addr) in enumerate(ops):
        is_write = (kind == 2)
        word_off = (addr >> 3) & 7
        line = addr >> 6
        s = line & 0x3F
        t = line >> 6
        hit = -1
        for w in range(W):
            if valid[s][w] and tags[s][w] == t:
                hit = w
                break

        if hit != -1:
            if is_write:
                dirty[s][hit] = True
            mru[s] = hit
            if policy in ("SRRIP2_SMART_WR", "HYB_SMART_WR") and is_write and word_off == 7 and srrip_active:
                # Final word of 64B line written during strided/thrash mode -> mark ready to evict!
                rrpv[s][hit] = 3
            elif policy == "SRRIP2_SMART_WR" and is_write and word_off == 7:
                rrpv[s][hit] = 3
            else:
                rrpv[s][hit] = 0

            if policy.startswith("HYB_"):
                hit_decay += 1
                if hit_decay >= 16384:
                    hit_decay = 0
                    if stride8_cnt > 0:
                        stride8_cnt -= 1
                    if stride8_cnt == 0:
                        srrip_active = False
            continue

        if idx >= w_len:
            misses += 1

        if policy.startswith("HYB_"):
            if s != prev_miss_set and ((s & 7) == (prev_miss_set & 7)):
                if stride8_cnt < 15:
                    stride8_cnt += 2
                if stride8_cnt >= 4:
                    srrip_active = True
                    hit_decay = 0
            else:
                if stride8_cnt > 0 and s != prev_miss_set:
                    stride8_cnt -= 1
            prev_miss_set = s

        vw = -1
        for w in range(W):
            if not valid[s][w]:
                vw = w
                break

        has_free = (vw != -1)
        if not has_free:
            use_srrip = True
            if policy == "NMRU_GUARD":
                use_srrip = False
            elif policy.startswith("HYB_"):
                use_srrip = srrip_active

            # Always compute SRRIP aging so rrpv stays warm even before srrip_active triggers
            mx = max(rrpv[s])
            delta = 3 - mx
            srrip_vw = 0
            for w in range(W):
                if rrpv[s][w] == mx:
                    srrip_vw = w
                    break

            if not use_srrip:
                c1 = (mru[s] + 1) % W
                vw = (mru[s] + 2) % W if c1 == last_alloc[s] else c1
            else:
                vw = srrip_vw

            if delta > 0:
                for w in range(W):
                    if w != vw:
                        rrpv[s][w] = min(3, rrpv[s][w] + delta)

            if idx >= w_len and dirty[s][vw]:
                dirty_evicts += 1

        valid[s][vw] = True
        tags[s][vw] = t
        dirty[s][vw] = is_write
        mru[s] = vw
        last_alloc[s] = vw

        if policy == "SRRIP2_SMART_WR":
            if is_write:
                rrpv[s][vw] = 3 if (word_off == 7) else 0
            else:
                rrpv[s][vw] = 2
        elif policy == "HYB_SMART_WR":
            if is_write and srrip_active:
                rrpv[s][vw] = 3 if (word_off == 7) else 0
            else:
                rrpv[s][vw] = 2
        else:
            rrpv[s][vw] = 2

    return misses, dirty_evicts

if __name__ == "__main__":
    traces = [
        ("mm_large",    gen_mm_large()),
        ("qsort_large", gen_qsort_large()),
        ("vvadd_large", gen_vvadd_large()),
        ("vvadd_ovl",   gen_vvadd_ovl()),
    ]
    policies = [
        "NMRU_GUARD",
        "SRRIP2_FIXED",
        "HYB_SRRIP2_FIXED",
        "SRRIP2_SMART_WR",
        "HYB_SMART_WR",
    ]
    print(f"{'Policy':22s} | {'mm_large (relC)':>18s} | {'qsort_large':>11s} | {'vvadd_large':>11s} | {'vvadd_ovl':>10s}")
    print("-" * 83)
    for p in policies:
        m0, d0 = sim_test(*traces[0][1], p)
        m1, _  = sim_test(*traces[1][1], p)
        m2, _  = sim_test(*traces[2][1], p)
        m3, _  = sim_test(*traces[3][1], p)
        print(f"{p:22s} | {m0:10d} ({d0:5d}) | {m1:11d} | {m2:11d} | {m3:10d}")
