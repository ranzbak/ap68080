# I216 The DDR3 read point follows the temperature

The superproject's `rtl/ddr3/ddr3_top.v` looks for the point where read data is sampled once, at start-up. On 2026-12-26 image b6 failed at about 68 C and ran with better cooling (T073). That the
read point is the reason is a suspicion, not proven.

- Proof first: load the same image again while the chip is hot and the machine fails. Stable then: it is the read point.
- Remedy then: look for it again while the machine runs (a test line, read beside the refresh), or at least at every reset; a periodic ZQCS. In the superproject, with the DDR3 benches.
- Take it up when the machine fails again with the fan, or when the second pipe makes the chip warmer (T062).
