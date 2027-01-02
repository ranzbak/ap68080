#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Reads the Quartus reports of syn/quartus/run.sh: a table of the modules and one of every memory of the RTL.

    syn/quartus/check.py build/quartus/<top>

Exit 1 when synthesis did not succeed, when a memory became flip-flops, and when a block RAM does not return the old word at a
read of the word being written, which rtl/ap68080_ram.sv promises.  In an MLAB (asynchronous read) Quartus does not time the way
from a write through the cells to the output; the table shows it as DONT_CARE.
"""
import pathlib
import re
import sys

WRAPPERS = ("ap68080_lutram", "ap68080_bram", "ap68080_tdp")
# the memories outside the wrappers: module, array, words, bits, M10K or MLAB
ARRAYS = [("ap68080_decode", "pd_rom", 8192), ("ap68080_decode", "attr_rom", 512), ("ap68080_issue", "urom", 1024),
          ("ap68080_fpu_rf", "bank_a", 32), ("ap68080_fpu_rf", "bank_b", 32),
          ("ap68080_ftrans", "prog", 1024), ("ap68080_ftrans", "crom", 1024),    # FTRANS_HW
          ("ap68080_div", "rom", 512), ("ap68080_fdiv", "rom", 1024), ("ap68080_predec", "rom", 1024)]


def table(text, title):
    """the rows of a report's table, as lists of cells; the first row holds the column names"""
    m = re.search(r"^; " + title + r" +;\n((?:[+;].*\n)+)", text, re.M)
    return [[c.strip() for c in l[1:].rstrip().rstrip(";").split(";")] for l in m[1].split("\n") if l.startswith(";")] if m else []


def num(s):
    return int(s.split()[0])                     # "1250 (1249)": with and without what is inside


def main(d):
    d = pathlib.Path(d)
    rpt = (d / "core.map.rpt").read_text(errors="replace")
    out = (d / "quartus_map.out").read_text(errors="replace")
    bad = []
    if "Analysis & Synthesis was successful. 0 errors" not in out:
        bad.append("quartus_map did not succeed")
    for f in sorted(d.glob("quartus_*.out")):
        bad += [m[:160] for m in re.findall(r"(?i)inferr(?:ing|ed) latch.*|found combinational loop.*", f.read_text(errors="replace"))]

    # full path -> entity, ALUTs, registers, block RAM bits, DSP blocks
    ent = {}
    for r in table(rpt, "Analysis & Synthesis Resource Utilization by Entity")[1:]:
        ent[r[7]] = (r[8], num(r[1]), num(r[2]), num(r[3]), num(r[4]))
    ram = []                                     # path, type, mode, words, bits a word, all bits
    for r in table(rpt, "Analysis & Synthesis RAM Summary")[1:]:
        ram.append((r[0], r[1], r[2], int(r[3]), int(r[4]), int(r[7])))
    par = {}                                     # path without the top -> parameters
    for m in re.finditer(r"^; Parameter Settings for (?:User Entity|Inferred Entity) Instance: (\S+) +;\n((?:[+;].*\n)+)", rpt, re.M):
        par[m[1]] = {c[0].strip(): c[1].strip() for c in (l[1:].split(";") for l in m[2].split("\n") if l.startswith(";"))}
    top = next(iter(ent), "|?")

    print("%-44s %7s %9s %10s %4s" % ("module", "ALUTs", "registers", "block bits", "DSP"))
    for path, (e, lut, ff, bits, dsp) in ent.items():
        if e.startswith("ap680") and e not in WRAPPERS and not re.search(r"alt(syncram|dpram)", path):
            print("%-44s %7d %9d %10d %4d" % ("  " * (path.count("|") - 1) + path.split("|")[-1].split(":")[-1] + " (" + e + ")",
                  lut, ff, bits, dsp))

    # every memory the RTL has: path, name, words, bits; the paths of its RAM cells start with `path`
    want = []
    for path, p in par.items():
        e = path.split("|")[-1].split(":")[0]
        if e in WRAPPERS:
            want.append((top + "|" + path + "|", path, 2 ** int(p["AW"]), int(p["DW"])))
    for e, name, words in ARRAYS:
        for p in [p for p, v in ent.items() if v[0] == e]:
            path = p[len(top) + 1:]
            kind = "altdpram:" if any(r[0].startswith(path + "|altdpram:" + name + "_") for r in ram) else "altsyncram:"
            want.append((p + "|" + kind + name + "_", path + "|" + name, words, None))
    print("\n%-62s %12s  %-34s %s" % ("memory", "words x bits", "became", "read while written"))
    bypass = re.findall(r'Inferred RAM node "([^"]+)" from synchronous design logic. +Pass-through logic has been added', out)
    used = set()
    for pre, name, words, width in want:
        rows = [r for r in ram if ("|" + r[0].lstrip("|")).startswith(pre) or r[0].startswith(pre[len(top) + 1:])]
        used.update(r[0] for r in rows)
        short = re.sub(r"\w+:", "", name)
        rw = {p["READ_DURING_WRITE_MODE_MIXED_PORTS"] for k, p in par.items()
              if (top + "|" + k).startswith(pre) and "READ_DURING_WRITE_MODE_MIXED_PORTS" in p}
        what, note = "", ""
        if rows:
            what = "%s %d x %d x %d%s" % ("MLAB" if rows[0][1] == "MLAB" else "M10K", len(rows), rows[0][3], rows[0][4],
                                          " ROM" if "ROM" in rows[0][2] else " true dual port" if "True" in rows[0][2] else "")
            if any(b.startswith(pre[len(top) + 1:].replace("altsyncram:", "")) for b in bypass):
                rw = {"old word by a bypass"}
            elif width and rows[0][1] != "MLAB" and "ROM" not in rows[0][2] and rw != {"OLD_DATA"}:   # (M10Ks of ARRAYS are ROMs)
                note = "FAIL: not the old word"
            ff = ent.get(pre[:-1], ("", 0, 0, 0, 0))[2]
            if width and ff > 2 * (width + 32):
                note = "FAIL: %d flip-flops beside it" % ff
        elif width and pre[:-1] not in ent:
            what = "nothing: no one reads it"
        else:
            what, note = "-", "FAIL: no RAM"
        print("%-62s %12s  %-34s %s %s" % (short, "%d x %s" % (words, width or rows and rows[0][4] or "?"), what, "/".join(sorted(rw)), note))
        if note:
            bad.append(short + " " + note[6:])
    for r in ram:
        if r[0] not in used:
            print("%-62s %12s  %s" % (re.sub(r"\w+:", "", r[0].split("|altsync")[0]), "%d x %d" % r[3:5], "made of registers by Quartus itself: " + r[0].split("|")[-3]))

    res = [l.split(";")[1:3] for l in rpt.split("\n") if re.match(r"; (Estimate of Logic util|Combinational ALUT usage for|Dedicated logic reg|Total MLAB|Total DSP Blocks +; \d+ +;$)", l)]
    print("\n" + "\n".join("%-44s %s" % (a.strip(), b.strip()) for a, b in dict(res).items()))
    fit = d / "core.fit.summary"
    if (d / "quartus_fit.out").exists() and fit.exists():
        print("\n" + "\n".join(l for l in fit.read_text().split("\n") if re.match(r"Fitter Status|Device|Logic util|Total (reg|block|RAM|DSP)", l)))
        sta = (d / "core.sta.rpt").read_text(errors="replace")
        for m in re.finditer(r"^; ((?:Slow|Fast) .* Model Fmax Summary) +;\n(?:[+;].*\n)*?; ([\d.]+ MHz) +; ([\d.]+ MHz)", sta, re.M):
            print("%s: %s" % (m[1], m[2]))
    print("\n" + "\n".join("FAIL: " + b for b in bad) if bad else "\nQUARTUS PASS")
    return bool(bad)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
