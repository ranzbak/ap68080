#!/usr/bin/env python3
"""mkrnd.py <rnd_store.py of sim/ap080_port>, on stdout: the same with stores of 8 and 16 bytes (STORE, VSTOREM, STOREMASK), alone and one behind the other, and a fifth mode: not cached, but not serialized (CM=11)."""
import sys
s = open(sys.argv[1]).read()
def ed(a, b):
    global s
    assert s.count(a) == 1, a
    s = s.replace(a, b)
ed('MODES = (', '''WIDE = [r.getrandbits(128).to_bytes(16, "big") for _ in range(8)]     # V24 to V31; E0 to E7 the first halves
def wide():
	n = r.choice([1, 2, 3, 4, 5, 8, 12]) if r.random() < 0.6 else 1; w = r.choice([8, 16]); a = reg(); mem = mems[area]
	o = off(16) & -w if r.random() < 0.85 else off(16); e(f"lea\\t({o},{a}),a6")
	for _ in range(n):
		if r.random() < 0.1: w = 24 - w
		if o + w > N: break
		v = r.randrange(8)
		if w == 16 and r.random() < 0.1:
			m = r.choice([0, 0xFFFF, 0xFF00, 0xFFF0, r.getrandbits(16)]); e(f"move.l\\t#${m:x},d4"); e(f"storemask\\t{24 + v},4,inc+6")
			for i in range(16):
				if m >> (15 - i) & 1: mem[o + i] = WIDE[v][i]
		elif w == 16: e(f"vstorem\\t{24 + v},1,inc+6"); mem[o:o + 16] = WIDE[v]
		else: e(f"dc.w\\t$FE1E,${(8 + v) << 12 | 4:x}"); mem[o:o + 8] = WIDE[v][:8]
		o += w
		k = r.random()
		if k < 0.05: e("nop")
		elif k < 0.12: q = off(4); x = val(4); mem[q:q + 4] = x.to_bytes(4, "big"); e(f"move.l\\t#${x:x},({q},{a})")
		elif k < 0.16: load()
		elif k < 0.18: e("move.w\\td5,$DFF25E")
MODES = (''')
ed('MODES[nb % 4]', 'MODES[nb % 5]'); ed('mixed = nb % 4 == 3', 'mixed = nb % 5 == 3')
ed('"a0, a2 not cached, a3, a4 copyback"))', '"a0, a2 not cached, a3, a4 copyback"), (0x500FC060, "not cached, not serialized"))')
ed('		elif r.random() < mix: store()', '		elif r.random() < 0.4: wide()\n		elif r.random() < mix: store()')
ed('"\\torg\\t0", ', '"\\tinclude\\t\\"v128.i\\"", "\\torg\\t0", ')
ed('"\\tbra.s\\t*", "start:"]', '"\\tbra.s\\t*", "start:"]; out += ["\\tlea\\ttab,a6", "\\tvloadm\\tind+6,24,8"]; out += [f"\\tdc.w\\t$FE2E,${(8 + i) << 8 | 1:x},{16 * i}" for i in range(8)]')
ed('e("cpusha\\tdc"); e("move.w\\t#$600D,$F102"); e("bra.s\\t*")', 'e("cpusha\\tdc"); e("move.w\\t#$600D,$F102"); e("bra.s\\t*")\nout.append("\\tcnop\\t0,16"); out.append("tab:"); out += ["\\tdc.b\\t" + ",".join(str(x) for x in w) for w in WIDE]')
print(s)
