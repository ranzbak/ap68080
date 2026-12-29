# I231 The same code costs up to 18 % more, or 48 %, a few bytes further on

**2026-12-29: cause found, it was not the guess below.** The table's update was lost when two branches were resolved in clocks one behind the other: T084 (done). Gravity's squares now differ by
0.5 % between three places, the wheel by 0.2 %. Open only: whether other programs still show it.

Seen in two demos (simulated by their sessions, slowack 10):
- Intrinsic Gravity, the same program moved by 0, 8, 16, 32, 48 bytes, M clocks a picture: squares 1.30, 1.30, 1.53, 1.31, 1.54; colour wheel 4.51, 4.40, 4.75, 4.41, 4.51;
  stripes 6.85, 6.84, 6.88, 6.87, 6.75.
- Masagin, a picture with a mask moved by 0, 8, 16, 64: 20.0, 13.9, 20.6, 16.9. One branch, taken 355,000 times, costs 15 clocks each time in the bad places and 1 in the good ones.

**Guess, not shown:** the direction table. It has BHT_N / 8 = 512 rows of eight counters, the row is the block's address against a history of taken branches (`doc/ARCHITECTURE.md` 7).
Another place gives other rows, and two branches that share a counter spoil each other. 15 clocks each time is a branch predicted wrong each time.

To try, in this order:
1. Count the mispredicted branches by address in a good and a bad place: always the same branch, and who else writes its counter?
2. BHT_N 8,192 and 16,384 (the history gets a bit longer with it). Block RAM only: 512 x 16 is half a RAMB36, 2,048 x 16 is one. 18 of 135 were free in image p9s3; Maggie takes 5.
3. If the history itself does the harm (a loop whose history never repeats): a second, plain table by address, and the better of the two.
Gate: no program slower by more than 1 %, the spread in the two cases above under 5 %, no slack lost (the table's read address is close to critical).
