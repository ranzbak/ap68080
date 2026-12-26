#!/usr/bin/env python3
"""Trace-driven timing model of an in-order, group-issue 68k pipeline (study/README.md, E1..E4).

Input: a uop trace written by study/trace/trace_hook.sv from the AP68040 bench (one line per committed uop).
The model replays it under a parameter set P and returns clocks.  `ap040()` is the parameter set of the
core that produced the trace: the model must reproduce that core's own clock count before it is trusted.
"""
import sys, collections
OP_MOV, OP_EA, OP_BCC, OP_DBCC, OP_MUL, OP_DIV, OP_FPU, OP_AM = 0, 35, 36, 37, 48, 49, 55, 63
CC_READ = {2, 4, 11, 28, 29, 34, 36, 38}        # ADDX SUBX NEGX ROXL ROXR SCC BCC TRAPCC
CMP_FUSE = {OP_MOV, 1, 3, 5, 6, 7, 8, 12, 30}       # one-clock ops whose flags a branch reads
ALU_FUSE = {1, 3, 6, 7, 8, 9, 10, 22, 23, 24, 25, 26, 27, 31, 32, 33}

class I:  # one instruction (or one uop in uop mode)
    __slots__ = "pc ln n cyc w0 ext rag rex wex wag ld st addrs br cof op sz ccw ccr imm_src mis040 fpt era ers ewr".split()

def wide(c, sub, w, x):
    """AMMX: the wide registers (0-7 D0-D7, 8-31 E0-E23) this uop reads (era), stores (ers) and writes (ewr); rtl/ap68080_ammx.sv"""
    rv = (w >> 8 & 1) << 4 | w & 15; rd = (w >> 6 & 1) << 4 | x >> 8 & 15; b = (w >> 7 & 1) << 4 | x >> 12
    pack = x >> 1 & 31 == 3 and sub != 12
    if sub in (0, 3) and w >> 3 & 7 != 7: c.era.add(rv)
    if sub == 12: c.era.add((w >> 8 & 1) << 4 | x & 15)
    if sub in (5, 9): c.era.add(rd)
    if sub in (0, 1, 3, 4, 5, 6, 9, 12): c.era.add(rd if pack else b)
    if sub in (13, 14): c.era.update((rv & 28) + k for k in range(4))
    if sub in (7, 8): (c.era if pack else c.ers).add(rd if pack and sub == 8 else b)
    if sub in (0, 1, 5, 12, 14, 15): c.ewr.add(rd | (sub == 15))
    if sub == 6: c.ewr.add(rv)

def fpu(c):
    """T029: kind of an FPU instruction, FP registers it reads, the one it writes"""
    x = c.ext; k = x >> 13; f = x >> 10 & 7; d = x >> 7 & 7; o = x & 127; n = bin(x & 255).count("1")
    if c.w0 & 0x1C0: return "cond", (), None
    if k == 3: return {1: "store.s", 5: "store.d"}.get(f, "store"), (d,), None
    if k > 3: return ("crw", "crr", ("load", n), ("save", n))[k - 4], (), None
    r = ([f] if k == 0 else []) + ([d] if o & 32 and o != 0x3A else [])
    if o in (4, 0x41, 0x45, 0x20, 0x60, 0x64): return "div", r, d
    return "int" if k == 2 and f in (0, 4, 6) and o & 32 else "op", r, None if o in (0x38, 0x3A) else d

def load(path, uop_mode=False):
    out, cur, pcyc = [], None, None
    for line in open(path):
        f = line.split()
        if len(f) != 20: continue
        cyc = int(f[0]); pc = int(f[1], 16); ilen = int(f[2], 16); fl = int(f[3], 16); op = int(f[4], 16); sz = int(f[5], 16)
        a = int(f[6], 16); b = int(f[7], 16); bs = int(f[8], 16); idx = int(f[9], 16); mm = int(f[10], 16)
        dreg = int(f[11], 16); u1 = int(f[12], 16); u2 = int(f[13], 16); br = int(f[14], 16); ea = int(f[15], 16)
        ccw = int(f[16], 16); cond = int(f[17], 16); w0 = int(f[18], 16)
        first, last, dwe, upd, upd2, cof, mp, ag = [(fl >> k) & 1 for k in (7, 6, 5, 4, 3, 2, 1, 0)]
        if first or uop_mode or cur is None:
            cur = I(); cur.pc = pc; cur.ln = 0 if uop_mode else 2 * ilen; cur.n = 0; cur.w0 = w0; cur.ext = int(f[19], 16)
            cur.rag = set(); cur.rex = set(); cur.wex = set(); cur.wag = set(); cur.ld = 0; cur.st = 0; cur.addrs = []
            cur.br = 0; cur.cof = 0; cur.op = op; cur.sz = sz; cur.ccw = 0; cur.ccr = 0; cur.imm_src = 0; cur.mis040 = 0; cur.fpt = 0
            cur.era = set(); cur.ers = set(); cur.ewr = set()
            out.append(cur)
        c = cur; c.n += 1; c.cyc = cyc
        if uop_mode and last: c.ln = 2 * ilen
        if op == OP_FPU and pcyc is not None: c.fpt += min(cyc - pcyc, 60)      # the FPU's own clocks, as measured
        pcyc = cyc
        if op in (OP_FPU, OP_AM, OP_MUL, OP_DIV): c.op = op
        if op == OP_AM: wide(c, cond, w0, int(f[19], 16))
        if ag:
            if bs & 0x80: c.rag.add(bs & 31)
            if bs & 0x40: c.rag.add(idx & 31)
        if (a >> 6) == 0: c.rex.add(a & 31)
        if (b >> 6) == 0: c.rex.add(b & 31)
        if (a >> 6) == 1: c.imm_src = 1
        if dwe: (c.wag if (op == OP_EA and not (mm >> 2)) else c.wex).add(dreg & 31)
        if upd: c.wag.add(u1 & 31)
        if upd2: c.wag.add(u2 & 31)
        m = mm >> 2
        if m & 1: c.ld += 1; c.addrs.append((ea, 0))
        if m & 2: c.st += 1; c.addrs.append((ea, 1))
        if br: c.br = br; c.cof = cof; c.mis040 |= mp
        if ccw: c.ccw = 1
        if op in CC_READ or br == 1: c.ccr = 1
    for c in out:      # temporaries of the microcode (16..31) are not architectural
        for s in (c.rag, c.rex, c.wex, c.wag):
            s.difference_update(range(16, 32)) if not uop_mode else None
    return out

class Cache:
    def __init__(s, size, line, ways):
        s.sh = line.bit_length() - 1; s.nset = size // line // ways; s.ways = ways; s.sets = collections.defaultdict(list)
    def hit(s, a):
        t = a >> s.sh; l = s.sets[t % s.nset]
        if t in l: l.remove(t); l.append(t); return True
        l.append(t)
        if len(l) > s.ways: l.pop(0)
        return False

class Pred:
    """dir: 'gshare' or 'bimodal' with n counters; btb entries x ways (targets); ras depth"""
    def __init__(s, P):
        s.n = P["bht"]; s.kind = P["dir"]; s.ctr = [1] * s.n; s.gh = 0
        s.bw = P["btb_ways"]; s.bs = P["btb"] // s.bw; s.btb = collections.defaultdict(list); s.ras = []; s.rd = P["ras"]
        s.ind = P["indirect"]
    def btb_get(s, pc):
        for e in s.btb[(pc >> 1) % s.bs]:
            if e[0] == pc: return e[1]
        return None
    def btb_put(s, pc, tg):
        l = s.btb[(pc >> 1) % s.bs]
        for e in l:
            if e[0] == pc: e[1] = tg; l.remove(e); l.append(e); return
        l.append([pc, tg])
        if len(l) > s.bw: l.pop(0)
    def step(s, c, npc):
        """-> 0 correct and seen by the fetch stage, 1 fixed at decode (target from the instruction), 2 fixed at execute"""
        pc = c.pc; w = c.w0; seq = pc + c.ln; taken = npc != seq
        call = (w & 0xFF00) == 0x6100 or (w & 0xFFC0) == 0x4E80
        ret = w in (0x4E75, 0x4E74, 0x4E77)
        hit = s.btb_get(pc); r = 0
        if c.br == 1:
            ix = ((pc >> 1) ^ (s.gh if s.kind == "gshare" else 0)) % s.n
            p = s.ctr[ix] >= 2
            s.ctr[ix] = min(3, s.ctr[ix] + 1) if taken else max(0, s.ctr[ix] - 1)
            s.gh = ((s.gh << 1) | taken) & (s.n - 1)
            if p != taken: r = 2
            elif taken and hit != npc: r = 1
        elif ret:
            p = s.ras.pop() if s.ras else None
            r = 0 if p == npc else 2
        elif c.br == 2: r = 0 if hit == npc else 1
        else:
            r = 0 if (s.ind and hit == npc) else 2
        if taken and not ret: s.btb_put(pc, npc)
        if call:
            s.ras.append(seq)
            if len(s.ras) > s.rd: s.ras.pop(0)
        return r

def fusable(a, b):
    """the PRM's fused pairs, recognised from what the two instructions read and write"""
    if a.n != 1 or b.n != 1: return None
    if a.op == OP_MOV and not a.ld and not a.st and len(a.wex) == 1 and not b.ld and not b.st and b.wex == a.wex and (a.wex & b.rex) and b.op in ALU_FUSE:
        return "mov+alu" if not a.imm_src else "moveq+alu"
    if a.op == OP_MOV and a.ld and len(a.wex) == 1 and b.wex == a.wex and b.op in (13, 14, 15) and not b.ld: return "load+ext"
    if a.op == OP_MOV and a.imm_src and not a.ld and len(a.wex) == 1 and b.op == OP_MOV and b.ld and b.wex == a.wex and b.sz < 2: return "moveq+load(movz)"
    if a.op == 13 and b.op == 13 and a.wex == b.wex: return "ext+ext"
    if a.w0 == b.w0 and a.sz == 2 and a.wag and (a.ld or a.st) and a.op in (OP_MOV, 12): return "quad move/clr"
    if a.op == OP_MOV and b.op == OP_MOV and a.sz == 2 and b.sz == 2 and a.wag and a.wag == b.wag and a.ld == b.ld and a.st == b.st and (a.ld + a.st) == 1: return "quad move/clr"
    if a.op == 3 and a.imm_src and a.ccw and b.br == 1 and not a.ld and not a.st: return "subq+bcc"
    # T061, wider than the PRM's: what one uop of this core can do without a new data path (the operand is renamed), and every compare
    if a.op == OP_MOV and a.sz == 2 and not a.st and len(a.wex) == 1 and b.wex == a.wex and a.wex & b.rex and not a.wex & b.rag and not b.st and b.op in ALU_FUSE:
        if b.ld and not a.ld and not a.wag: return "mov+alu mem"
        if a.ld and not b.ld: return "load+alu"
    if a.ccw and b.br == 1 and b.op == OP_BCC and not a.st and a.op in CMP_FUSE: return "cmp+bcc"
    return None

def run(tr, P, stats=None):
    W = P["W"]; L = P["L"]; FE = P["FE"]; FB = P["FB"]; M = P["M"]; TB = P["TB"]; DR = P["DR"]
    dc = Cache(*P["dc"]); ic = Cache(*P["ic"]); pr = Pred(P)
    rex = [0] * 32; rag = [0] * 32; rcc = 0
    wx = [-99] * 32; AE = P.get("wide"); AS = P.get("wide_st", 0)      # clocks from an AMMX uop to a reader of its register, to a store of it
    LAT = P.get("lat", {}); CLAT = P.get("cc_lat", {})                  # clocks a result, its flags come later than the ALU's
    FT = P.get("fp"); fr = [0] * 8; fa = fu = 0                          # FP registers ready; all done; the FPU's state machine free
    T = 0; slots = 0; mems = 0; only = False; fe = 0; fbytes = finsn = 0; busy = 0; FI = P.get("FI", 99)      # FI: instructions a clock from the decoders
    lost = collections.Counter(); groups = collections.Counter(); fused = collections.Counter(); six = 0; nfuse_in_group = 0
    i = 0; N = len(tr)
    while i < N:
        c = tr[i]; nxt = tr[i + 1] if i + 1 < N else None
        fz = None
        if P["fuse"] and nxt is not None and nxt.pc == c.pc + c.ln:
            fz = fusable(c, nxt)
            if fz and fz not in P["fuse"]: fz = None
        parts = [c, nxt] if fz else [c]
        ln = sum(p.ln for p in parts)
        # front end
        if c.ln and not ic.hit(c.pc): fe += P["imiss"]; lost["I-cache miss"] += P["imiss"]
        if fbytes + ln > FB or finsn + len(parts) > max(FI, len(parts)): fe += 1; fbytes = finsn = 0
        fbytes += ln; finsn += len(parts)
        avail = fe + FE
        # operands
        t = max(T, avail, busy); why = "front end" if avail > max(T, busy) else None
        ra = set().union(*[p.rag for p in parts]); rx = set().union(*[p.rex for p in parts])
        if fz: rx -= parts[0].wex
        for r in ra:
            if rag[r] > t: t = rag[r]; why = "ALU-to-EA wait"
        for r in rx:
            if rex[r] > t: t = rex[r]; why = "operand wait"
        if AE and c.op == OP_AM:
            for r in c.era | c.ers:
                w = wx[r] + (AE if r in c.era else AS)
                if w > t: t = w; why = "AMMX register wait"
        if FT and c.op == OP_FPU:
            fk, fs, fd = fpu(c); own = fk in ("op", "int", "div")
            w = max([fu] + [fr[r] for r in fs]) if own else fa
            if w > t: t = w; why = "FPU wait"
        if any(p.ccr for p in parts) and fz not in ("subq+bcc", "cmp+bcc") and rcc > t: t = rcc; why = "flags wait"
        nm = sum(p.ld + p.st for p in parts); nm = 1 if fz == "quad move/clr" else nm
        n = max(p.n for p in parts)
        if nm > 1 and n == 1: n = min(nm, 2) if M < nm else 1      # two addresses: two clocks unless two address units
        solo = n > 1 or c.op in (OP_FPU, OP_AM, OP_MUL, OP_DIV) or (P["br_first"] and c.br and not (c.br == 2))
        if t == T and (slots >= W or only or (solo and slots > 0) or mems + min(nm, 1) > M):
            t = T + 1; why = why or "group full"
        if t > T:
            if slots: groups[slots] += 1; six += (nfuse_in_group == W == 3)
            lost[why or "group full"] += t - T - 1 if slots else t - T
            T = t; slots = 0; mems = 0; only = False; nfuse_in_group = 0
        slots += 1; mems += min(nm, 1); only = solo; nfuse_in_group += 1 if fz else 0
        if fz: fused[fz] += 1
        # data cache
        for p in parts:
            for (a, wr) in p.addrs:
                if not dc.hit(a) and (not wr or P["st_alloc"]): T += P["dmiss"]; lost["D-cache miss"] += P["dmiss"]
        # results
        lat = 0
        if c.op == OP_MUL: lat = P["mul"]
        elif c.op == OP_DIV: lat = P["div"]
        elif c.op == OP_FPU: lat = P["fpu"]
        elif c.op == OP_AM: lat = P["ammx"]
        elif c.op in LAT: lat = LAT[c.op]
        if FT and c.op == OP_FPU:
            lat = 0
            if own:
                w = T + n - 1 + FT[fk]; fa = max(fa, w)
                if fk != "op": fu = w
                if fd is not None: fr[fd] = w
            else: n = FT[fk[0]](fk[1]) if type(fk) is tuple else FT[fk]
        elif c.op == OP_FPU and c.fpt: n = max(n, round(c.fpt * P["fpu"])); lat = 0
        xs = sum(P["slow"].get(p.op, 0) for p in parts)                 # ops that hold their pipe for extra clocks
        if xs: n += xs
        done = T + n - 1
        if n > 1 or lat: busy = done + 1 + (lat if P["blocking"] or c.op == OP_DIV else 0); only = True
        for p in parts:
            for r in p.wag: rag[r] = max(done + 1, 0); rex[r] = done + 1
            for r in p.wex: rex[r] = done + 1 + lat + (P["LU"] if p.ld and p.op == OP_MOV else 0); rag[r] = done + 1 + lat + L - (c.op in LAT) + (P["LUA"] if p.ld and p.op == OP_MOV else 0)
            if p.ccw: rcc = done + 1 + CLAT.get(p.op, 0) if P["cc_same"] == 0 else done
        for r in c.ewr: wx[r] = done
        # control flow
        b = parts[-1]
        if b.br or (nxt is not None and tr[i + len(parts)].pc != b.pc + b.ln if i + len(parts) < N else False):
            j = i + len(parts)
            npc = tr[j].pc if j < N else b.pc + b.ln
            if b.br:
                r = pr.step(b, npc)
                if r == 2: fe = max(fe, done + L + 1 + P["RX"]); fbytes = 0; lost["mispredict (execute)"] += 1; only = True
                elif r == 1: fe = fe + DR; fbytes = 0; lost["redirect (decode)"] += 1
                elif npc != b.pc + b.ln: fe += TB; fbytes = FB if TB or P["tk_ends"] else fbytes
            elif npc != b.pc + b.ln: fe = max(fe, done + L + 1) + 2; fbytes = 0     # exception or interrupt
        i += len(parts)
    if stats is not None:
        stats.update(lost=lost, groups=groups, fused=fused, six=six, insns=N)
    return T + 1

def ap040(DM=8):   # the core that wrote the trace (queue12, DUAL=0), replayed uop by uop
    return dict(W=1, L=3, FE=6, FB=64, M=1, TB=1, DR=3, RX=0, dc=(16384, 16, 4), ic=(16384, 16, 4), imiss=8, dmiss=DM, st_alloc=1,
                bht=1024, dir="gshare", btb=256, btb_ways=1, ras=8, indirect=1, fuse=(), br_first=0, mul=3, div=20, fpu=1.0, ammx=1, slow={24: 1, 25: 1, 22: 1, 23: 1, 26: 1, 27: 1, 52: 2},
                blocking=1, LU=0, LUA=0, cc_same=0, tk_ends=1)

if __name__ == "__main__":
    for path in sys.argv[1:]:
        u = load(path, uop_mode=True); real = u[-1].cyc - u[0].cyc; st = {}
        import os
        m = run(u, ap040(int(os.environ.get('DM', 8))), st)
        ins = load(path)
        print(f"{path}: {len(ins)} instructions, {len(u)} uops ({len(u)/len(ins):.2f}/insn), real {real} clocks (CPI {real/len(ins):.2f}), model {m} ({100*(m-real)/real:+.1f} %)")
        print("   lost:", dict(st["lost"].most_common()))
