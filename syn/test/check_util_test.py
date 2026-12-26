#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-only
"""check_util.py must pass T060's report (util_good.rpt, two pipes), alone and as a part of an image, and fail on each fault below."""
import os, re, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
good = open(here + "/util_good.rpt").read().splitlines()
# the report is older than T067: a row for the divide's table, made up until a report of a fit with it is here
FT = next(i for i, l in enumerate(good) if " ap68080_ftrans " in l)
good.insert(FT + 1, "|           fdiv                     |                       ap68080_fdiv |          0 |          0 |       0 |    0 |     0 |      1 |      0 |          6 |")
HEAD = next(i for i, l in enumerate(good) if l.startswith("| ap68080 "))


def run(lines):
    with tempfile.NamedTemporaryFile("w", suffix=".rpt") as f:
        f.write("\n".join(lines) + "\n")
        f.flush()
        r = subprocess.run([sys.executable, here + "/../check_util.py", f.name, here + "/../budget.json"], capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr


def setcol(row, col, val):                      # col: 3 LUTs, 8 RAMB36, 9 RAMB18
    c = row.split("|")
    c[col] = " %s " % val
    return "|".join(c)


def edit(pat, fn):                              # the rows whose instance matches, through fn; fn returns None to drop the row
    out, n = [], 0
    for l in good:
        if l.startswith("| ") and re.fullmatch(pat, l.split("|")[1].strip()):
            n += 1
            l = fn(l)
        if l is not None:
            out.append(l)
    assert n, pat
    return out


def image(luts, ramb36=79, ramb18=48):          # the core three levels down in a design of that size
    rows = ["| top | (top) | %d | 0 | 0 | 0 | 0 | %d | %d | 69 |" % (luts, ramb36, ramb18), "|   soc | soc | %d | 0 | 0 | 0 | 0 | 79 | 48 | 69 |" % luts,
            "|     g_ap040.g_080.cpu | ap68080_minimig | 18400 | 0 | 0 | 0 | 0 | 41 | 8 | 17 |"]
    core = [re.sub(r"^\| ( *)", r"|       \1", l) if l.startswith("| ") else l for l in good[HEAD:]]
    core[0] = core[0].replace("(top)", "ap68080").replace("ap68080 ", "core ", 1)
    return good[:HEAD] + rows + core + ["|     other | sdram_ctrl | 900 | 0 | 0 | 0 | 0 | 2 | 0 | 0 |"]


GONE = lambda l: None
passes = {"T060 alone": good, "in an image": image(45000)}
fails = {
    # traps V2, V4: Vivado merged two ways' RAMs into one, or dropped one
    "merged cache way: no row": edit(r"g_way\[2\]\.g_bank\[1\]\.data", GONE),
    "merged cache way: row empty": edit(r"g_way\[2\]\.g_bank\[1\]\.data", lambda l: setcol(l, 8, 0)),
    "one way's I-cache RAM gone": edit(r"g_ic\[3\]\.u_ic", GONE),
    "tag RAM gone": edit(r"g_way\[1\]\.tag", GONE),
    "BTC way halved": edit(r"g_btc\[0\]\.u_btc", lambda l: setcol(setcol(l, 8, 0), 9, 1)),
    "divide's table in LUTs": edit(r"fdiv", lambda l: setcol(l, 8, 0)),
    "decoder ROM in LUTs": edit(r"decode", lambda l: setcol(setcol(l, 8, 0), 9, 0)),
    "core over its LUTs": edit(r"ap68080", lambda l: setcol(l, 3, 37001)),
    "core over its block RAM": edit(r"ap68080", lambda l: setcol(l, 8, 63)),
    "module over its LUTs": edit(r"g_fpu\.fpif", lambda l: setcol(l, 3, 9464)),
    "module missing": edit(r"exec", GONE),
    "image over its LUTs": image(56350),
    "image over its block RAM": image(45000, 120, 31),
    "no core in the report": [l for l in good if "ap68080 " not in l],
    "not a report": ["hello"],
}
bad = 0
for want, cases in ((0, passes), (1, fails)):
    for name, lines in cases.items():
        rc, out = run(lines)
        if rc != want or (want and "UTIL FAIL" not in out):
            bad += 1
            print("FAIL check_util: %s: exit %d\n%s" % (name, rc, out))
if subprocess.run([sys.executable, here + "/../check_util.py", "nosuchfile", here + "/../budget.json"], capture_output=True).returncode == 0:
    bad += 1
    print("FAIL check_util: missing file")
print("%s check_util: %d reports" % ("FAIL" if bad else "PASS", len(passes) + len(fails) + 1))
sys.exit(bad != 0)
