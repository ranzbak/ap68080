#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Checks a hierarchical utilisation report (report_utilization -hierarchical, depth down to the cache RAMs) against a budget.

    syn/check_util.py <util_hier.rpt> syn/budget.json

The core is the instance of module ap68080, in an image or alone.  Exit 1 when the core, the image or a module is over
its LUTs or block RAM, and when a RAM of the core is not there exactly as budget.json says: a cache way Vivado merged
with another or built from LUTs (doc/TRAPS.md V2, V4) shows up here and nowhere else.  The figures are printed either way.
"""
import json
import re
import sys


def read(path):
    """[(level, instance, module, LUTs, RAMB36, RAMB18)]: one entry per instance, without the "(self)" rows."""
    rows, col = [], None
    for line in open(path, errors="replace"):
        if not (line.startswith("|") and line.rstrip().endswith("|")):
            continue
        c = line.rstrip("\n").split("|")[1:-1]
        s = [x.strip() for x in c]
        if s[0] == "Instance":
            col = [s.index(n) for n in ("Module", "Total LUTs", "RAMB36", "RAMB18")]
        elif col and not s[0].startswith("("):
            level = (len(c[0]) - len(c[0].lstrip()) - 1) // 2
            rows.append((level, re.sub(r"__\d+$", "", s[0]), s[col[0]], *(int(s[i]) for i in col[1:])))
    return rows


def main(report, budget):
    rows, b, bad = read(report), json.load(open(budget)), []
    core = next((i for i, r in enumerate(rows) if r[2] == "ap68080" or r[1:3] == ("ap68080", "(top)")), None)
    if core is None:
        print("UTIL FAIL: no instance of ap68080 in " + report)
        return 1

    def check(name, luts, r36, r18, limit):
        tiles = r36 + r18 / 2
        over = luts > limit["luts"] or tiles > limit.get("bram", tiles)
        print("%-4s %-32s %6d LUTs (%d)%s" % ("FAIL" if over else "ok", name, luts, limit["luts"],
              ", %.1f block RAM (%d)" % (tiles, limit["bram"]) if "bram" in limit else ""))
        if over:
            bad.append(name)

    if core:
        check("image", *rows[0][3:], b["image"])
    check("core", *rows[core][3:], b["core"])

    inst, path = {}, []                         # path below the core -> row
    for r in rows[core + 1:]:
        depth = r[0] - rows[core][0]
        if depth <= 0:
            break
        path = path[:depth - 1] + [r[1]]
        inst["/".join(path)] = r
    for m in b["modules"]:
        got = [inst.get(i) for i in m["inst"]]
        if None in got:
            print("FAIL %-32s not in the report" % m["name"])
            bad.append(m["name"])
        else:
            check(m["name"], sum(r[3] for r in got), 0, 0, m)
    for m in b["rams"]:
        got = [(p, r) for p, r in inst.items() if re.fullmatch(m["inst"], p)]
        wrong = [p for p, r in got if r[4:] != (m["ramb36"], m["ramb18"])]
        ok = len(got) == m["count"] and not wrong
        print("%-4s %-32s %d of %d, each %d RAMB36 + %d RAMB18%s" % ("ok" if ok else "FAIL", m["name"], len(got), m["count"],
              m["ramb36"], m["ramb18"], "" if not wrong else "; not so: " + ", ".join(wrong)))
        if not ok:
            bad.append(m["name"])
    print("UTIL FAIL: " + ", ".join(bad) if bad else "UTIL OK: " + report)
    return bool(bad)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: check_util.py <util_hier.rpt> <budget.json>")
    sys.exit(main(*sys.argv[1:]))
