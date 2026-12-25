#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""Legal SystemVerilog that Quartus Prime Standard and Lite 20.1 do not read, written in the older form that they do read.

    syn/quartus/convert.py <source> <destination>

The lines keep their numbers.  shortcut: regular expressions for the way this core is written, no parser; a form they do
not cover ends as a syntax error in quartus_map, and tb/run_tests.sh on the converted files shows that they do the same.
"""
import os
import re
import sys


FE_PC = "assign fe_pc = sl_cont ? sl_pc : a_v && !exh ? {a.pc, rp} : f3_pc;\n"
# Not legal SystemVerilog, though Vivado and Verilator take it as it is meant: to be corrected in rtl/ (T051), then out of here.
# Each text must be there exactly once, so that a correction in rtl/ does not pass unnoticed.
FIXES = {
    # used before the declaration (doc/TRAPS.md V1)
    "ap68080_fetch.sv": [(FE_PC, "\n"), ("\nassign q_ne  = q_w != q_r;\n", "\n" + FE_PC[:-1] + " assign q_ne  = q_w != q_r;\n")],
    # a size cast keeps the sign of an int (IEEE 1800-2017 6.24.1): SW'(2) is -2, outside of sa[3:0]
    "ap68080_dcache.sv": [("sa[SW'(i+j)]", "sa[(i+j) % SB_N]")],
    # block RAM: the module promises the old word at a read of the word being written, no_rw_check gives that away
    "ap68080_ram.sv": [('(* ramstyle = "no_rw_check", ram_style = "block" *) logic [DW-1:0] mem [1 << AW];\n' + b,
                        '(* ram_style = "block" *) logic [DW-1:0] mem [1 << AW];\n' + b) for b in ("\tlogic [DW-1:0] q1;", "\tinitial for")],
}


def inside(m):
    """x inside {A, B}  ->  (x == A || x == B)"""
    assert not re.search(r"[:?\[]", m[2]), "a range or a wildcard: " + m[0]
    return "(" + " || ".join("%s == %s" % (m[1], i.strip()) for i in m[2].split(",")) + ")"


def imports(m):
    """several import statements in the header of a module  ->  one"""
    return m[1] + re.sub(r";(\s*)import ", r",\1       ", m[2])


def items(s, i):
    """the items of the list that begins behind s[i], a bracket, and the index of the bracket that ends it"""
    res, depth, a = [], 0, i + 1
    for j in range(i, len(s)):
        c = s[j]
        depth += (c in "([{") - (c in ")]}")
        if depth == 0 or (c == "," and depth == 1):
            res.append(s[a:j])
            a = j + 1
        if depth == 0:
            return res, j
    raise ValueError("no end: " + s[i:i + 80])


def patterns(s):
    """x <= '{a: p, b: q};  ->  begin x.a <= p; x.b <= q; end  (Quartus takes a for a signal if there is one of that name)"""
    out, pos = "", 0
    for m in re.finditer(r"(?<=[\s;)])([\w.]+(?:\[\w+\])?) *(<?=) '\{(?=\w+: )(?!default)", s):
        ahead = s[s.rfind("\n", 0, m.start()) + 1:m.start()]
        if m.start() < pos or re.search(r"(\blogic|_t|\])\s*$", ahead):
            continue                                            # inside another one; a declaration
        con = "assign " if re.search(r"\bassign $", ahead) else ""
        val, e = items(s, m.end() - 1)
        assert s[e + 1] == ";" and "//" not in s[m.start():e], s[m.start():e + 2]
        assert m[2] == "<=" or not re.search(r"\b" + re.escape(m[1]) + r"(?!\w)", s[m.end():e]), "reads what it writes: " + m[0]
        val = [re.sub(r"^(\s*)(\w+):", r"\1%s%s.\2 %s" % (con, m[1], m[2]), v) + ";" for v in val]
        out += s[pos:m.start() - len(con)] + ("".join(val) if con else "begin " + " ".join(val) + " end")
        pos = e + 2
    return out + s[pos:]


def choices(s):
    """assign x = c ? y : '{a: p, b: q};  ->  assign x.a = c ? y.a : p; ...  and the same with the pattern first"""
    ref = r"[\w.]+(?:\[\w+\][\w.]*)*"
    for m in reversed(list(re.finditer(r"assign (\w+) *= ([^?;]+) \? (?:(" + ref + r") : )?'(?=\{\w+: )", s))):
        val, e = items(s, m.end())
        b = re.match(r"\} : (" + ref + r");" if not m[3] else r"\}();", s[e:])
        out = []
        for v in val:
            k, v = v.strip().split(": ", 1)
            out.append("assign %s.%s = %s ? %s : %s;" % (m[1], k, m[2], *((m[3] + "." + k, v) if m[3] else (v, b[1] + "." + k))))
        s = s[:m.start()] + " ".join(out) + s[e + b.end():]
    return s


def convert(s):
    s = choices(patterns(s))
    s = re.sub(r"([\w.]+) inside \{([^{}]*)\}", inside, s)
    s = re.sub(r"(\bmodule \w+\s+)((?:import [^;]*;\s*)+)", imports, s)
    # a net or a port of a type of our own:  input wire T a  ->  input var T a;  wire T a = x  ->  T a; assign a = x
    typ = r"(?!logic\b)((?:\w+::)?[a-z]\w*)"
    s = re.sub(r"\binput( +)wire( +)(?=" + typ + r"( *\[[^\]]*\])* +\w)", r"input\1var \2", s)
    s = re.sub(r"(?m)^(\s*)wire " + typ + r" (\w+) =", r"\1\2 \3; assign \3 =", s)
    # for (genvar g = 0; ...)  ->  genvar g; for (g = 0; ...)
    s = re.sub(r"\bfor \(genvar (\w+)", r"genvar \1; for (\1", s)
    # a loop or a condition of the module itself  ->  between generate and endgenerate
    out, gen, own = [], False, False
    lines = s.split("\n")
    for i, l in enumerate(lines):
        if not gen and re.match(r"\t(genvar \w+; )?(for|if) \(.*\bbegin : \w+$", l):
            l, gen, own = "\tgenerate " + l[1:], True, True
        elif own and l == "\tend" and not lines[i + 1].startswith("\telse"):
            l, gen, own = l + " endgenerate", False, False
        elif re.match(r"\s*(end)?generate\b", l):
            gen = "endgenerate" not in l
        out.append(l)
    return "\n".join(out)


if __name__ == "__main__":
    text = open(sys.argv[1]).read()
    for old, new in FIXES.get(os.path.basename(sys.argv[1]), []):
        assert text.count(old) == 1, "FIXES: not there: " + old
        text = text.replace(old, new)
    open(sys.argv[2], "w").write(convert(text))
