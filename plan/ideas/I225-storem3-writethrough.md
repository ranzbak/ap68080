# I225 STOREM3.B to write-through memory is slow

Reported by the Mesh work on 27 December (core 403086a, simulation; not measured again here): a frame of 1280x720 copied to the card with STOREM3.B takes about 1.9 M clocks more than with plain long stores
(5.70 against 3.82 M clocks, scene and copy). The result is right. The cause was not looked for.
In the same bench 64-bit LOAD and STORE and MOVE16 to the card are no faster than long moves (3.87 and 3.92 against 3.82): the bus unit sends 64 bits as two long words. A write of a whole line (I220) would change that.

- To reproduce: `cd ~/.cache/mesh-rtg/s5; ./prof.sh v5-17; ./sym.sh v5-17 rows`
- First step: clocks of one STOREM3.B by mask, to a line that is in the cache and one that is not, against MOVE.L.
