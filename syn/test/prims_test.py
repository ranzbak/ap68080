#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""The models of syn/sim/prims.sv against Vivado's own, in every way the netlist uses them.

prims_test.py <net.v> <out.v> writes a bench for iverilog: one pair (vendor's model, ours as my_<name>) for each primitive of the
netlist and each set of its parameters and tied ports (LUTs: 60 tables of each size, too).  Inputs that are nets get random
values, tied ones stay; addresses are drawn from few values, so that a write and a read meet.  Outputs that the netlist uses are
compared before every clock.  Run by syn/test/prims_test.sh."""
import re, sys
text = re.sub(r"\\(NLW_\S*UNCONNECTED) ", r"\1", open(sys.argv[1]).read())       # escaped names of unconnected outputs, too
prims = "BUF INV LUT1 LUT2 LUT3 LUT4 LUT5 LUT6 LUT6_2 MUXF7 MUXF8 CARRY4 FDRE FDSE SRL16E RAM32M RAM64M RAM32X1D RAM64X1D RAM128X1D RAM32X1S RAM64X1S RAMB36E1 RAMB18E1 DSP48E1".split()
OUT = {"O", "O5", "O6", "CO", "Q", "DOA", "DOB", "DOC", "DOD", "DPO", "SPO", "DOADO", "DOBDO", "DOPADOP", "DOPBDOP", "ACOUT", "BCOUT", "P", "PCOUT"}
SKIP = {"CASCADEOUTA", "CASCADEOUTB", "DBITERR", "SBITERR", "ECCPARITY", "RDADDRECC", "CARRYCASCOUT", "MULTSIGNOUT", "OVERFLOW", "UNDERFLOW",
        "PATTERNBDETECT", "PATTERNDETECT", "CARRYOUT"}
CLK = {"C", "CLK", "WCLK", "CLKARDCLK", "CLKBWRCLK"}
W = {"CO": 4, "DI": 4, "S4": 4, "A30": 30}
def pairs(s):                                       # .NAME(value), with brackets inside the value
    i = 0
    while True:
        m = re.compile(r"\.(\w+)\(").search(s, i)
        if not m: return
        n, j = 1, m.end()
        while n: n += {"(": 1, ")": -1}.get(s[j], 0); j += 1
        yield m.group(1), " ".join(s[m.end():j - 1].split()); i = j
def bits(v):                                        # a value as a list of bits (left first): '0', '1', '-' not connected, 's' signal; None: a whole bus
    v = v.strip()
    if v.startswith("{"):
        r = []
        for e in re.sub(r"\\\S+ ", "sig", v[1:-1]).split(","):
            b = bits(e)
            if b is None: return None
            r += b
        return r
    m = re.fullmatch(r"(\d+)'([bh])([0-9a-fA-F]+)", v)
    if m: return list(bin(int(m.group(3), 2 if m.group(2) == "b" else 16))[2:].zfill(int(m.group(1))))
    if v == "": return ["-"]
    if "\\<const0>" in v: return ["0"]
    if "\\<const1>" in v: return ["1"]
    m = re.fullmatch(r"NLW_\S*UNCONNECTED(?:\[(\d+)(?::(\d+))?\])?", v)
    if m: return ["-"] * (int(m.group(1)) - int(m.group(2)) + 1 if m.group(2) else 1)
    return ["s"] if re.search(r"\[\d+\]$", v) or not re.search(r"\[\d+:\d+\]$", v) else ["s"] * (abs(eval(re.search(r"\[(\d+):(\d+)\]$", v).expand(r"\1-\2"))) + 1)
seen, body, count = {}, [], {}
decl = {}
for p in prims:                                     # port widths from our models
    m = re.search(r"\nmodule " + p + r"\b.*?\);", open("syn/sim/prims.sv").read(), re.S)
    h = re.sub(r"#\(.*?\n?\)\s*\(", "(", m.group(0), count=1, flags=re.S) if "#(" in m.group(0) else m.group(0)
    h, w, ports = h[h.index("(") + 1:-2], 1, {}
    for t in h.split(","):
        m2 = re.search(r"\[(\d+):0\]", t)
        if m2: w = int(m2.group(1)) + 1
        elif re.search(r"\b(input|output)\b", t): w = 1
        ports[re.findall(r"\w+", re.sub(r"\[.*?\]", "", t))[-1]] = w
    decl[p] = ports
n = 0
for m in re.finditer(r"\n  (" + "|".join(prims) + r")(?: #\((.*?)\)\) ?)?\s*(\\\S+ |\w+)\s*\((.*?)\);", text, re.S):
    p = m.group(1)
    par = dict(pairs((m.group(2) or "") + ")")) if m.group(2) else {}
    con = dict(pairs(m.group(4)))
    k = [p] + sorted(f"{a}={b}" for a, b in par.items() if not a.startswith("INIT") or p.startswith("FD"))
    tie = {}
    for port, v in con.items():
        if port in SKIP: continue
        b = bits(v)
        if len(b) != decl[p][port]:                 # a whole bus without its width: unconnected bits left of it stay unconnected
            lead = len(b) if set(b) == {"-"} else next(i for i, x in enumerate(b) if x != "-")
            b = ["-"] * (decl[p][port] if lead == len(b) else lead) + ["s"] * (0 if lead == len(b) else decl[p][port] - lead)
        tie[port] = b
        if port not in OUT or p[:4] in ("RAMB", "DSP4"): k.append(port + "".join(sorted(set(b))) if port in OUT else port + "".join(b))
    k = tuple(k)
    seen[k] = seen.get(k, 0) + 1
    if seen[k] > (60 if p.startswith("LUT") else 1): continue
    count[p] = count.get(p, 0) + 1
    a, cons, comp = f"p{n}", [], []
    for port, b in tie.items():
        w = len(b)
        if port in OUT:
            body.append(f"  wire [{w-1}:0] {a}_{port}_v, {a}_{port}_m;")
            cons.append((port, f"{a}_{port}_v", f"{a}_{port}_m"))
            use = "".join("0" if x == "-" else "1" for x in b)
            # block RAM: bits that are unknown in the vendor's model do not count once ours has seen a clash, too (prims_test.sh compares the numbers of clashes)
            tol = f"{a}_m.ram.clash != 0 ? |(({a}_{port}_v ^ {a}_{port}_m) & {w}'b{use}) : " if p[:4] == "RAMB" else ""
            if "1" in use: comp.append(f"    if ({tol}({a}_{port}_v & {w}'b{use}) !== ({a}_{port}_m & {w}'b{use})) begin bad = bad + 1; if (!{a}_{port}_x) $display(\"DIFFERS {p} {a} {port}: vendor %h ours %h at %0t\", {a}_{port}_v, {a}_{port}_m, $time); {a}_{port}_x = 1; end")
            body.append(f"  reg {a}_{port}_x = 0;")
        elif port in CLK and p + port != "DSP48E1C": cons.append((port, "clk", "clk") if "s" in b else (port, "1'b0", "1'b0"))
        else:
            body.append(f"  reg [{w-1}:0] {a}_{port};")
            t0 = "".join("1" if x == "s" else "0" for x in b); t1 = "".join("1" if x == "1" else "0" for x in b)
            r = "{" + ", ".join(["$random"] * ((w + 31) // 32)) + "}"
            if port.startswith("ADDR"): r = f"({r} & 'h4C63)"      # 128 places
            if port in ("RSTA", "RSTB", "RSTP", "R", "S") and p[:4] != "CARR": r = f"($random & $random & $random)"
            body.append(f"  always @(negedge clk) {a}_{port} <= ({r} & {w}'b{t0}) | {w}'b{t1};")
            cons.append((port, f"{a}_{port}", f"{a}_{port}"))
    ps = "#(" + ", ".join(f".{x}({y})" for x, y in par.items()) + ") " if par else ""
    body.append(f"  {p} {ps}{a}_v (" + ", ".join(f".{x}({y})" for x, y, _ in cons) + ");")
    body.append(f"  my_{p} {ps}{a}_m (" + ", ".join(f".{x}({z})" for x, _, z in cons) + ");")
    body.append("  always @(posedge clk) if ($time > 1000000) begin\n" + "\n".join(comp) + "\n  end")
    n += 1
with open(sys.argv[2], "w") as f:
    f.write("`timescale 1ps/1ps\nmodule prims_tb;\n  reg clk = 0; integer bad = 0;\n  initial begin #150000; forever #5000 clk = ~clk; end\n")
    f.write("\n".join(body))
    f.write(f"\n  initial begin #100000000; $display(\"%s prims: {n} pairs, {' '.join(f'{a} {b}' for a, b in sorted(count.items()))}, 9985 clocks, %0d differences\", bad ? \"FAIL\" : \"PASS\", bad); $finish; end\n  always @(negedge clk) if (bad != 0 && $test$plusargs(\"stop\")) begin $display(\"FAIL prims: stopped at the first difference\"); $finish; end\nendmodule\n")
