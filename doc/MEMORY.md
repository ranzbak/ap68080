# Memory: caches, coherency, and the port to the Amiga design

Marks: **M** measured, **P** published, **E** estimated.

## 1. What replaces the MMU

Nothing in the core decides what is RAM. Three sources, in this order:

1. **The wrapper's region inputs** (as today's `rtl/soc/ap68040_minimig.sv` in the superproject): per access
   the wrapper says "may be cached" (`mem_cach`), from the configured fast RAM boards, and for instruction
   fetches also chip RAM, slow RAM and the ROM (ICHIP). Everything else is never cached and never read
   speculatively: chipset and CIA registers, autoconfig, the RTG registers, undecoded space.
2. **DTT0/1 and ITT0/1** (ISA.md section 4): cache mode and write protection per region, set by software. Where none matches: cached,
   write-through. Copyback counts only where the wrapper allows caching, and never on the SDRAM board that holds RTG video memory. A MOVEC to an ITT invalidates
   the instruction cache, as one that clears IE does; one to a DTT touches no line (section 2).
3. **CACR** DE and IE. Without DE a miss brings no line in, but lines that are there still serve and take stores, as on the
   68040. A MOVEC that clears IE invalidates the whole instruction cache; the instruction ends when that is done.

**Never speculatively**, in full (`t_region`, `tb_fetch`):

- Data: a noncachable load is killed in WB, where it is the oldest and nothing can stop it any more, read once behind every store in
  front of it, and issued again with the value in the hold register. A misaligned one is split; the bytes come in ascending order.
- Instructions: fetch runs ahead and D2 follows direct branches, on wrong paths too. That is allowed in memory only: fast, chip and slow RAM
  and the ROM, cached or not (`region().mem`; chip RAM whatever `ichip_ena` says). A block anywhere else is asked for when nothing in
  front of it is left, so that the program is sure to get there: 16 bytes at a time. Programs in cartridge or autoconfig space
  run, slowly. Two things may still be read there that the program does not use: the rest of the 16 bytes, and the next 16
  behind an instruction whose length the predecoder did not find (most have more than 5 words).

A line is cached only if all three allow it. Data from chip RAM is never cached: the chipset changes it by DMA.
Chip RAM is `$000000`-`$1FFFFF`, with `chip8m` high `$000000`-`$7FFFFF`. The wrapper changes the input under reset only (`t_chip8m`).
An address inside both a fast RAM window and chip RAM counts as fast RAM, as in today's bridge: `tb/tb_ap68080.sv` maps
its whole memory that way, so that the directed programs can use the data cache at address 0.

## 2. Caches

| | Instruction | Data |
|---|---|---|
| Size | 32 KB, 4 ways of 8 KB | 64 KB, 4 ways of 16 KB (parameter `DC_KB`: 16, 32, 64, 128) |
| Line | 64 bytes (parameter `LINE`: 16 or 64) | 64 bytes |
| Tag | 19 bits + valid, block RAM | 18 bits + valid, block RAM; 4 dirty bits (one per 16 bytes), LUT RAM: they change with every store |
| Extra per word | 4 bits: length in words of an instruction starting there, filled at line fill (ARCHITECTURE, "Predecode") | - |
| Ports | 1 read; 1 write (fill, invalidate) | 1 read (loads), 1 write (stores at commit, fills) |
| Modes | on/off (CACR.IE), per region | write-through, copyback, off (CACR.DE, DTT), per region |

Why these sizes (study E2c, `study/results/cache.txt`, M on traces): 64-byte lines cut data misses about 3.5 times
against 16-byte lines; 64 KB against 128 KB changes the miss count by under 3 % on mpega and Ink, and costs 16
block RAM tiles. 128 KB fits (BUDGET.md) and is a parameter. 16 KB ways with 4 KB "pages" cannot alias here:
there is no translation, the index is the address.

68040 software sees 16-byte lines in three places, all kept: MOVE16 moves 16 bytes; CINVL/CPUSHL name 16 bytes;
CINVP/CPUSHP act on 4 KB. A line may always be absent, but dirty data may not be lost and clean data may not be
written (T003). So the dirty bit is kept per 16 bytes:

- Eviction, CPUSHL, CPUSHP and CPUSHA write only the dirty 16-byte blocks of a line.
- CINVL drops the named 16 bytes without writing them, writes the other dirty blocks of the line, then makes the
  line invalid. CINVP and CINVA cover whole lines and write nothing.
- A push makes the whole line invalid, also for CPUSHL, where a 68040 would drop 16 bytes only: a line may be absent.
- Without this, CINVL loses up to 48 bytes that a 68040 keeps, and a push writes stale clean bytes over a neighbour.
  `t_ec040` tests 415-417 check the first.

**When the mode of a cached line changes** (DTT, or DE) nothing is swept. The mode belongs to the access, and a line that is there is dealt with when
an access finds it (`t_ttmode` 30-38):

| Access, mode now | Line is there |
|---|---|
| noncachable | written back if dirty, invalidated; then the access goes to the bus |
| write-through store | the line and memory are written; its dirty bits stay |
| copyback store | the line is written, the dirty bit set; also without DE |
| no line there: copyback store | the line is filled first (with DE), or the store goes to the bus (without) |

**Whole lines** (CINV, CPUSH, the victim of a miss, a noncachable hit, the sweep after reset) are done by one state machine (`ks` in `ap68080_dcache.sv`), one
line at a time, with nothing else under way: the addresses pass AG to DC3 as those of a long word load, so no RAM has a second reader. Clocks beside
the bus: a victim that is clean 1 to 2, a dirty one about 10 and 6 a long word; CINVA and CPUSHA 1 to 6 for each of the 256 sets.

**An interrupt ends CPUSHA and CPUSHP** (T074; `t_cpushirq`, `bench_cpusha`). Written back whole, 960 dirty lines take 110,000 clocks (0.97 ms) with a memory that answers at once and 307,000
(2.7 ms) with 15 clocks more for every access: 6 clocks and a bus write for each long word. An interrupt above the mask ends the instruction behind the 16 bytes in progress (`cm_int`, `cm_cut`),
and it runs again after RTE (ARCHITECTURE.md section 6).

- Each run goes on where the last one stopped: `rp` is the set, or the line of the page, `rm` its ways that are left. From there it goes once round, over all sets. So a run that is not cut has seen
  every line, whatever ran in between (another task's CPUSHA, a page of its own), and `rp` is only a hint about where dirty lines are.
- A run does at least 16 bytes, or comes to the next multiple of 32 sets (8 lines of a page), before it can be cut. In a line that is cut the blocks written are clean and the others stay dirty;
  the line keeps its tag. Lines that are done are invalid.
- Handlers can dirty lines for ever. The units count the runs that passed the last set (`laps`); after five, interrupts wait for the end once. A CPUSH of the handler itself, at a higher mask, does not
  end the count (`cut_m`).
- CPUSHA BC and CPUSHP BC invalidate the instruction cache in the run that is not cut, at its end; an interrupt that waits then, in front of these 128 clocks, still cuts it. What was fetched behind the
  instruction is thrown away in either case.
- CINVA is not cut: when it runs again it would drop what the handler has stored. It takes 512 clocks, and 128 for the instruction cache. CINVP, CPUSHL and CINVL are short.

**The way of the next line** (T075, `t_dcway`): every set of the data cache takes its four ways in turn, with a turn of its own (`turns`: 2 bits a set, LUT RAM without a reset, for any start is as good
as another). It is read as the group in WB is sent back (`replay`), into the register `turn`, and is taken into `vic` where W_VIC ends (`pick`); `vic` then stays from the victim's push to the last beat of the fill. A fill that ends in a
bus error has used its turn. One turn for all sets, moved by every fill (before T075), put lines n and n + 256 into the same way: data in sequence used 16 of the 64 KB: a second round
over 24 KB missed on two lines of three, from 32 KB on on every line. Misses on traces: study E2d; LRU would save a few per cent of them more. An invalid way does not go first: the traces have no such case.
**The instruction cache does the same** (T077, `t_icway`; `turns` in `ap68080_fetch.sv`, 2 bits for each of its 128 sets): code in sequence used 8 of its 32 KB before. The turn is read at the address of the held block where the
fill starts, into `fl_way`, which stays until the next fill, and moves on in the clock in which the victim's tag goes. After a fill that was not kept (caches off, a device, a bus error) the way after the last one is taken, whatever the
set: such blocks of 16 bytes are found through `kv`, one for each way, so a loop of four of them, in any sets, runs without the bus as before (`bench_nocache`: the same clocks). The turn of the set then goes on from there.

There is no write buffer for a victim: its dirty blocks are on the bus before the fill starts.

A miss fetches the 64-byte line as four 16-byte bursts on today's wrapper port, the one holding the address first. In the data cache the store buffer drains first, a dirty
victim is written, and its tag is made invalid.

**A load goes on after the first burst** (T024; `tb_fill`); the line gets its tag after the fourth. Until then the line on its way is one more place where an access can hit, block by block (`fl_ln`,
`got`): loads and write-through stores use the blocks that are here; an access to one that is not waits for it. A copyback store and a noncachable access wait for the end: a line with a
bus error in it is not kept, so it must not hold the only copy of anything. One line at a time: a second miss, a victim's push, CINV and CPUSH wait for the end too.

Gain (M, `tb/asm/bench_miss.s`, 13 clocks to the first beat of a burst and 2 a beat): loops that read cold lines 8 to 23 %, a copy 2 %;
without wait clocks 8 to 35 % and 8 %. Fetch waits for the whole line: going on earlier made cold straight code 5 to 8 % faster, but Kickstart's start only 0.03 %. Dhrystone and Whetstone do not miss. A
sequential prefetcher is an ideas file (I202), not in the plan.

**Code without the instruction cache** (IE off, or a region that may not be cached) comes in blocks of 16 bytes. The last one of each of the four ways serves (`kv`, `ka` in `ap68080_fetch.sv`) until a redirect
that no branch asks for: an exception, MOVEC, CINV, RTE, a store into code, a chipset write into it. So a loop of up to four blocks runs without the bus, and changed code is seen as with the cache. A block of a device
is used once. Kickstart adds up its ROM that way: 111 ms instead of 960 (M, Kickstart 40.68 in simulation; AP68040 692).

## 3. Stores

- A store changes nothing before its instruction commits (trap B5). At commit it goes into the store buffer
  (4 entries, as the AP68040's `STORE_BUF`), which writes the data cache (write port) and, for write-through and
  uncached memory, the bus, in order.
- A load is compared with every older store, in the pipeline and in the buffer; the youngest that shares a byte counts.
  If it holds every byte of the load it is forwarded (one and two groups ahead only with the same address and size),
  else the load is replayed until that store is in the cache or, when it holds the bytes, in the buffer.
- Stores to noncachable regions and all device accesses are serialised: the store buffer drains first, and the
  access goes to the bus only when its instruction is the oldest. The function code travels with the access (`acc_t.su`): S may
  have changed when a store leaves the buffer.
- A copyback store that hits writes the data cache and never sees the bus (`loc` in the store buffer). It keeps its place among the
  others: a read waits until the buffer is empty. It leaves in one clock when it is the first, so RTE and SR writes do not wait for a push.
- Two addresses of the same memory (a mirror): a noncachable load, and any load that misses, waits for all stores in front of it, so it sees them. A load that hits a line
  of the other address does not, as on every 68040. No region that data is cached from has a mirror on the Amiga.
- Copyback lines are pushed on eviction, by CPUSH and CINVL's neighbours, and by a noncachable access.
- A store, or the read of TAS, CAS and CAS2, that a DTT write protects, wholly or in its part over a 16 MB boundary, changes nothing: no register, flag, line or bus access. Vector 2, format $7; the
  stacked PC is the instruction's own. The read of any operand that the instruction writes too is checked the same way, with RW clear: of a
  protected operand where no memory is, the protection is reported, not the bus error (a 68040 reads first). Only a noncachable half in front of a
  protected one is read, and its bus error reported, first.
- A store with a bus error (T023): the cache may have its data, memory has not. The handler completes the write (`ISA.md` section 4.1). While commit reads the failed stores, no
  new one leaves the buffer (`we_frz`). A pushed line is clean then: its data is in the frame.
- A fill with an error is not kept (`nofill`). The load that wanted a good long word of it reads it alone; a copyback store goes to the bus.

**With `LSW=16`** (T087; rules between the parts: `plan/in-progress/T087-contract.md`; bench: `tb/unit/tb_dcw.sv`) the data cache also takes loads and stores of 8 and 16 bytes, at any address, as one access:
- The data RAMs are 8 byte lanes a way, each with an address of its own on both ports. Port A reads the first eight bytes of an operand, port B the next eight, or it writes: a pair of long words of a fill, else a store of up
  to 8 bytes. A store of 16 bytes needs both ports, so it writes in a clock without a load. Neither the tag nor the "block is here" bit of a fill is ever set before the data is written; if a load of 16 bytes holds port B
  for too long, it is issued again.
- A load over a line's end looks up both lines at once (`TWO_LN`: a second copy of the tags, always written with the first). Across a 16 KB border, or if the second line is not here, it takes two passes as with `LSW=4`.
- A store over a line's end finds both lines at once too, but the store buffer and the question "is this line code?" take one line a clock. So its first pass remembers the second line (`xs2`) and it is issued again once, without a pass of its own
  for that line. What follows leaves RR 3 clocks later (`solo3`), not when it has committed; a load of the second line that comes before its entry is in the buffer is issued again (`px`). The same exceptions as for the load, and a store that loads too.
- The store buffer's entry has the first and the last byte in its line, and a mask of the bytes that are written (STOREM and its kind). Its data come a clock after the entry (they are in LUT RAM, in two copies); until then it neither leaves nor forwards. A store
  marks only those 16-byte blocks of a copyback line changed of which it writes a byte: memory may be newer in the others (a driver that reads into a buffer beside). An entry that
  leaves bytes out is never forwarded, and one without any makes no bus access. Loads of 16 bytes wait for every store that shares a byte with them.
- On the bus an entry becomes long words, lowest address first, each once; a noncachable load too. The frame of a fault is that of the first long word that failed, as if the operand were long words.
- **Blocks** (`BLOCK_ST`, with `LINE_WB=1`): a store of 16 bytes at a multiple of 16 that goes to the bus leaves as one block of 16 bytes, by the job that section 5 has for dirty blocks; so do two stores of 8 bytes, one behind the
  other, that fill such a block. Up to four blocks that follow on each other in a 64-byte line leave in one job. Nothing waits for that: a job ends when the next store is not in the buffer yet, leaves bytes out, or is another kind of store.
  The order is that of the program, also against everything else on the bus; what joins are stores that are neighbours in the program. It is done for memory that data may be cached from (`region()`), in every page mode but one:

  | DTT0/1, bits 6-5 | Stores of 8 and 16 bytes |
  |---|---|
  | 00 write-through, or no match | blocks |
  | 01 copyback | into the cache; blocks if the cache is off or the page is the card's (`z3ram_rtg`) |
  | 10 not cachable, serialized | long words, in order, as with `BLOCK_ST=0` |
  | 11 not cachable | blocks |

  Long words too: whatever the memory refuses (`mem_lno`), a store with bytes left out, at another address, or into a line that the cache holds. The function code of a job is its first store's.
- **A store of 8 or 16 bytes into `$DFF240` to `$DFF27F` or `$DFF1C0` to `$DFF1FF`** (the registers that name what a unit reads or writes, section 4) is right but slow: all dirty lines are written first, and every store is write-through
  until the unit has been idle for 2^`EXT_IDLE` clocks. Use `MOVE.L` and `MOVE.W` there.

## 4. Coherency

| Event | Rule | Mechanism (kept from the AP68040) |
|---|---|---|
| The CPU stores into cached code (self-modifying code, loaders, crunchers) | It counts from the very next instruction on, without CINV or CacheClearU (ISA.md C18): the line leaves the instruction cache, what was fetched behind the instruction is fetched again. | Below, "A store into code". |
| The chipset writes chip RAM by DMA (blitter, disk) | It counts when the program can know of it: instruction lines of that address are dropped, what is on its way to EX is fetched again. Data lines cannot exist. | The wrapper's `snoop_stb/snoop_addr`: below, "A chipset write into code". |
| The host (OSD CPU) loads ROM or RAM while the CPU is held in reset | Both caches are empty after `rst_n`, and nothing is written: dirty lines go out before it. | Below, "Resets". |
| RTG video memory on the SDRAM board | Cached write-through only, the display reads it behind the cache. | wrapper input `z3ram_rtg`, as today |
| DMA into fast RAM (a SCSI or IDE driver using CachePreDMA) | Software's job, as on every 68040: CachePreDMA/CachePostDMA of 68040.library. In this design nothing but the CPU writes fast RAM, with one exception, the next line. | - |
| A drawing unit (Maggie 3D) reads and writes fast RAM and the card's memory behind the cache | With `EXT_WRITER=1`: it reads what the program has stored before it gave the job; when it reports idle, the CPU reads what it has written; stores beside its pixels are kept, and so are the pixels. | Below, "A unit that writes behind the cache". |

**A store into code** (`t_smc_near`, `tb_fetch`). All instructions between the cache and WB come from one of these, and the store's line is compared with them before
the store commits (DC2 and DC3, the result is a register in EX):

- a line that the tags name: a second copy of them (1.5 block RAM tiles) that only stores read, so stores cost the fetch unit nothing;
- the line being filled;
- a block that may not be cached and is held (`kv`);
- a line that the tags have lost since (a fill took its way, the chipset wrote there), or a block that is used once: fetch notes
  six bits of its address in a table of 64 entries, until a redirect or until nothing is left in front of a miss. So now and then a store is taken for one
  into code that is none; that costs time only.

If there is a match, the line (or two) goes to the invalidation port, in front of the chipset's. When the instruction ends (MOVEM and MOVE16 finish first)
`ap68080_commit.sv` stops as for an interrupt, waits for the invalidation, and jumps to the next instruction: about 15 clocks, and the fill of the line. **A variable
in the 64 bytes of the running loop costs that at every store**: 72 clocks with a memory that answers at once, 87 with one wait clock (M, T021), 0 to 1 clock when
it lies one line further.

**A chipset write into code** (`ap68080_snoop.sv`; `tb_snoop`, superproject `sim/ap080_bridge`). The chipset writes at most once in 16 clocks (`sdram_ctrl.v`: one slot a round);
the core takes one in every clock. Each write is compared with

- the tags, in a third copy of them (1.5 block RAM tiles): the line goes into a queue of 16 for the invalidation port;
- the line being filled: the same. The fill goes on, its line is not kept, and the 16 bytes the program waits for are used;
- the table of lines that the tags have lost, and the blocks in `kv` (above; six bits of the address): nothing to invalidate, the redirect that follows drops `kv`.

Nearly all writes match nothing and cost nothing. After a match, and with the invalidation done, the next instruction that commits ends as for a store into code: what follows it is fetched
again. So a program that reads "blitter done" and goes on into the new code gets it, also if the end of its wait loop was predicted and the old code was fetched while it waited
(`t_ichip` 3, 12, 13). From the write to that point it takes about 12 clocks; the answer to a chipset register read takes longer.

It never stops the processor (trap B8): between two of these at least one instruction commits, and a line needs one fill, whatever is written meanwhile. The queue fills only as fast
as lines come into the cache. If it overflows, the whole cache is emptied, and the writes that wait are covered by that; it happens again only if the queue fills up again.

The core's own stores to chip RAM come back as chipset writes. That is before the fill of the line asked for after the store, so it matches nothing.

**Instruction fill and copyback.** A line is fetched from memory. So before the request the stores that wait leave, and if the line has dirty blocks in the data cache
they are written back (the line stays, clean). New code is seen in copyback mode too, wherever it was stored: more than the 68040 does, which needs CPUSH. The check
costs 2 clocks a miss; only when a line of the same set is dirty does issue stop for about 15.

**A unit that writes behind the cache** (T083, `EXT_WRITER`, off by default; `tb_extw`, `t_extw`, `bench_extw`). Its registers are `$00DFF200` to `$00DFF2FF`; the core knows a job is near by the stores there.

- *First store there*: it is issued again until memory is up to date. Every store of the program is write-through from then on, and one push writes all dirty lines; they stay in the cache, clean. Then the store
  goes. 900 dirty lines took 173,000 clocks (1.5 ms) with a memory like the board's (E: measured as a CPUSHA). An interrupt ends the push behind 16 bytes, and is taken in front of the store.
- *Later stores there* are plain device stores. A job costs what its register writes cost, and what write-through costs around it.
- *The unit's writes* (`ext_stb`, `ext_addr`) drop the line, also one that is being filled. `ext_addr` is the address modulo 4 MB, which is the same on the Amiga's side and in the DDR3 chip; lines 4 MB apart are taken for
  each other, which costs a fill now and then. No line is dirty then, so nothing can be lost. The tag that a drop leaves is not the line's own (that of the last fill): a push takes the tag of a dirty way only, which no drop has touched, and keeps the
  address of its page. If a program lets the unit write where it has named nothing, a changed line can be dropped: it is lost, and a push then writes nothing for that way.
- *2**`EXT_IDLE` clocks* (17: 1.2 ms) after the last store there and after `ext_busy` has fallen stores are copyback again. The next store there pushes again.

What the wrapper does: (1) the write that starts a job is acknowledged only when memory has every store that was posted before it (`wr_idle` of `ddr3_fastram`; no new one can come, the port is held by this very write).
Not "when the CPU has no store under way": with a queue of jobs a busy CPU would hold the unit up. (2) `ext_stb` when the write has been accepted, or later, and not after `ext_busy` has fallen; at most every
second clock: a drop may have to wait for the tags' port, which a push (one clock a line or set) and the end of a fill hold for one clock each, never in two clocks running, and there is one waiting place (T088; the
core's simulation stops at either fault). MinimigAGA_TC64 gives 3 clocks at least: `honig_mem`'s output register is empty for a clock behind each request, and `ddr3_sched` takes a write only in its second. (3) `ext_busy` covers jobs that wait in a queue. (4) A store that reaches the unit at any other address (a mirror) starts it without the push: there must be none.

What a program does: nothing for the first job, no CPUSH and no CacheClear. Between a job and the moment the unit is idle (`$DFF264` bit 0) it does not store into what waiting jobs read or write (into the same line, beside
it, it may) and does not rely on what it reads of a target. These are the rules of the unit without any cache.

Not covered: interrupts that leave less than about 512 clocks between them for ever (the push begins again each time, it has no count like CPUSHA's; with `EXT_MAP` it goes on where it was); the instruction cache (code that the unit draws); a unit with other registers (the card's blitter: its driver pushes); the unit's writes while its registers have not been used for 1.2 ms and `ext_busy` is low.

**A screen unit that shows pictures in cached memory** (S04, `EXT_SCREEN`, off by default, needs `EXT_WRITER`; `t_screen`, `t_scroff`, `tb_extw SCREEN=1`). It is the mechanism above with a second kind of store in front of it: one that *names a picture*.

- *Which stores*: any that writes a byte of the mode (`$00DFF1F4/1F5`), or, while `ext_scr` is high, of the address (`$00DFF1EC` to `$1EF`); by its byte lanes, so every size and MOVEM, MOVE16, a 64-bit store count.
- *Which values*: a mode with size 1 to 21 and format 1 to 6, 8 to `$B` or `$E` (of a byte store only the half that is written is looked at), and while `ext_scr` is high size 0 with such a format too (a player over a driver's screen);
  an address with a byte written that is not 0, unless the store has its top byte and that lies in the board that is written through anyway (`z3ram_rtg`: a picture in the graphics card's memory). Zeros and other modes do nothing.
- The value is known in WB only. So while memory is not up to date the store is issued again once in any case: the first pass is a question. WB looks at the value, on `rot`, and starts the push or sets `xp`, with which the
  store passes the second time. The next access clears `xp`, whatever it is: that is the store that was asked, also when `ext_scr` has fallen meanwhile and it is no name any more (`t_scroff`). No interrupt comes between: the group of a
  store that is asked commits nothing (`t_screen` 15). While memory is up to date, a naming store is a plain device store.
- The value of a store whose data a unit makes (FMOVE, a bit field) does not exist when it is asked: it counts as naming.
- The picture stays right for as long as the wrapper holds `ext_busy`: while the screen's registers **as written, by the CPU or by the Copper**, have a mode on and an address outside of the memory that is written through
  anyway. It must be high within 1.2 ms of the naming store. `ext_scr` too comes from the mode as written.

Not covered: a driver that opens its screen after the program has named its address (the core does not see the driver's registers; right from the program's next name on); a Copper that names a picture when no store of the CPU has done so and none is held; an address of which the CPU writes only a low word of 0 (so also: the high word, more than 2**`EXT_IDLE` clocks of nothing, then a low word of 0); a mode or address written through a mirror of the registers.
With no mode on, a store to `$DFF1F4` is issued twice; no other store moves. The store buffer hides it in a loop of stores (1,000 stores: the same 97,056 clocks in `sim/kick`); with a chipset read behind it it costs 2 clocks.

**Write-through only where a unit is at work** (T086, `EXT_MAP`, off by default, needs `EXT_WRITER`; `t_map`, `tb_extw MAP=1`). The two mechanisms above make every store of the program write-through; this limits it to the
64 KB blocks that the units can reach. What the program must do and may rely on stays the same.

- *The map*: a bit for each 64 KB of address bits 29 to 16 (half a block RAM), read beside the tags; a store into a marked block is write-through. **A marked block has no dirty line**, but between a new mark and its push.
- *Names* (`$DFF250` tex, `$254` dst, `$258` zdst; `$260` size, `$266` dstep) go to the unit freely. Their upper halves are kept and walked, a block a clock. Only the *start* (`$DFF25E`) is a gate: issued again until all names
  are marked and, if a mark was new, the dirty lines of marked blocks are out: one push however many names there were, and only those lines; others stay dirty.

| Name | Marked, from its own block on |
|---|---|
| tex | size 5 to 8 (and 0): 2 blocks; 9 (1): 4; 10 (2): 12, all levels wherever it begins; 3, 4, 11 to 15: everything |
| dst, zdst | 2: enough for 16,384 pixels of 4 bytes. dstep not 0 to 4: everything |
| a picture | `scr_n` + 1 |

- *"Everything"* is write-through as with `EXT_WRITER` alone, with its push; it ends with the marks. Also for: a job that continues (bit 15 of the start) when 8,192 pixels or more have gone by since the last one that did not,
  or when that one was before the marks went; a name whose upper half was written by bytes (until it is written as a whole, and the marks go: the core does not know the other byte).
- *An interrupt* cuts a push behind 16 bytes, as it does without the map; the next one goes on with the sets that are left, so handlers can delay it but not keep it from ending. It starts again from nothing after a new mark, a change to "everything", or a CPUSHA or CPUSHP.
  `EXT_IDLE` must be longer than a full push with its interrupts, or the marks go before it has ended: 17 is (an interrupt every 700 clocks); with 12 some programs of `tb_h01crit` never end.
- *The marks go* together, 2**`EXT_IDLE` clocks after the last use. The next start walks the kept names again, so a program that writes the start only is right too. The map is cleared in the background (16,384 clocks); a start meanwhile
  stops that, and what is left over costs speed only.
- *Not marked*: names under `$10000000` (a zdst of 0) and in the card (`z3ram_rtg`), whose lines are write-through anyway.
- *The unit's writes* drop lines by the address modulo 4 MB, and now others are dirty. So (1) `ext_card` says that a write went into the card: the copy of the tags knows lines of the card, and only those match; (2) the blocks of dst
  and zdst are kept a second time modulo 4 MB, 64 bits, and a store that matches there is write-through as well. So a line that a write can match is never dirty.
- *Pictures* (`EXT_SCREEN`): a store of the address is asked, walked with `scr_n`, pushed if a block is new. A mode or a modulo that is new is pushed with everything, for the length is not known before it has arrived, and "everything" stays
  until the CPU *flips*: stores the address with the mode on and the length known. The same mode again (with every picture, RiVA) costs nothing, unless `ext_scr` was low in between (a `RESET` clears the unit's registers). Why not end as soon as the length is known: then a program whose Copper does the flipping would
  have dirty lines at the Copper's first one. A mode over an address in the card or 0 names nothing yet and costs nothing; an address behind it counts from then on, though `ext_scr` has not risen yet. While `scr_all`, `scr_n[0]` and `ext_busy` are high with no store of the CPU (a Copper's), the core pushes everything by itself, and that stays until the CPU flips too. **Limit:** a CPU that flips and then leaves
  it to the Copper: the push begins with the Copper's first store (64 KB of dirty lines: 1.5 ms), so that picture may be shown before it is out. Once; from then on everything is write-through.
- *A length that changes on the way* (the Copper writes the modulo while the CPU's store of the address waits for its push, or for a busy unit in the store buffer): the picture that then begins is longer than what was marked. So `scr_all` anywhere between
  question and store makes it "everything", and `scr_all` with `scr_n[0]` and `ext_busy` is remembered (`lag`) until everything is out: the two signals of `eaga_all` meet for one clock only, and an interrupt or a walk may be in the way in that one.
- *... and while the CPU stands still* behind the last question: one of the sound's, or a fetch of a line that is changed in this cache, can stop it between the permission (`xp`) and the store. So the permission is taken back when the length changes,
  the screen goes on or an interrupt comes before the store has passed. Asked again it becomes "everything", and that holds whatever the Copper changes next: a store waits for one push more at the most, not for each change.
- *A program that flips with two MOVE.W* instead of one MOVE.L stays at "everything write-through" (in a loop of 20,480 stores 19,456 written through and 1,024 kept, the reverse with a long word). Speed only.

What the wrapper does beside: `ext_card` with `ext_stb`. `scr_n`: the length in blocks of 64 KB, rounded up. `scr_all`: high whenever `scr_n` does not count, **whether `ext_busy` holds a picture or not** (a program may write the mode first and
the address behind it, and the address must find it high): the length is being added up, is over 127, is
negative, or the Copper or a driver has written the address, the mode or the modulo last. It rises 16 clocks at the latest after the write of a new mode or modulo has been acknowledged. It does not rise for a CPU write of the address, which also ends "the Copper named it",
nor for a mode or modulo that is the one before. While `scr_all` is high, `scr_n[0]` says whether `ext_busy` is high for a picture: `scr_all` is high all day when nobody but a driver has named one, and a job of the other unit must not make everything write-through then.

**A unit that reads memory line by line** (`EXT_SOUND`, off by default, a sound unit; `tb_extw SOUND=1`). It asks for each 64 bytes before it reads them: `snd_req` high with `snd_ln` until `snd_ok`; the core writes the line back if it is
dirty (it stays, clean), and answers when every store into that line that it had taken before the question is out of the core. Nothing is marked. It uses the instruction fill's check and waits for one: 2 clocks, or about 15 and the writes. The unit then
reads behind the stores that the memory controller has posted.
Where the CPU is held, the line is looked at beside it (T089): in a push of everything or of a page (CPUSHA, CPUSHP, the pushes for the units) between two ways of a set, while the CPU waits for a read that takes no line, for room in the store buffer
or for a miss, and in front of a fill. The push then goes on where it was. The sound goes in front of a fetch, and one that waits for the store buffer makes room: a stream of stores could keep both waiting.
*Stores in front of a question:* only those into its own line go first, a store that crosses lines with both halves; the line, if it is dirty, overtakes the others in the store buffer. That is what copyback allows anyway: a dirty line may leave at any time.
A question while the CPU runs stops it for some clocks, unless the store buffer is empty and nothing of the set is dirty.
*How long an answer takes* (the whole machine, `sim/kick/natty.sh wait` of MinimigAGA_TC64): 32,092 questions, step by step 2 to 92 clocks on average, 653 at most (a CPUSHA of 64 KB, behind a fill and a fetch). Beside stores into chip RAM with 16 channels at 60 kHz 187 at most.
*The gap between two questions* may be anything: a push does a way at least between two answers, and what the CPU waits for goes on in the clock behind each.
**What stays:** a *dirty* line cannot leave while the CPU waits for such a read, for the core has one memory port: the answer comes when the read ends, behind a blit with BLTPRI up to 5.6 ms. A program that plays samples it has just written pushes them (CPUSH, CacheClearU)
before it starts the blit, or does without BLTPRI while it reads chip RAM. Clean lines are answered at once there.
A store into the line of the question that waits behind others, or behind such a blit, holds up the answer too, and so does a fill or a fetch that is on the bus (653 clocks at most in `wait`).

**Resets.** The 68040's reset leaves the data cache alone and its RESET instruction touches neither cache (UM 8.2.1, 4.1; `t_halt` 5 checks the first). On the Amiga both
take the Zorro RAM from its address, Kickstart starts with CINVA BC, and the host may write memory while `rst_n` is low. A dirty line that waits for the program would be lost, or
written over something newer. So:

| | Data cache | Instruction cache |
|---|---|---|
| RESET instruction | dirty lines are written and the cache is emptied, before `nresetout` falls | kept |
| `rst_req`, before a reset (keyboard, OSD, button) | the same, between two instructions; then nothing is issued. `rst_ack` when the last write is done | kept |
| `rst_n` | emptied, nothing is written | emptied |

The wrapper raises `rst_req`, waits for `rst_ack` (with a limit: a bus that does not answer never gives it), and only then pulls `rst_n` and resets the autoconfig chain. At worst
16,384 long words (64 KB) go out, 0.59 ms (measured in the superproject's simulation, T040). Without `rst_req` a keyboard reset loses dirty lines, as it does on the AP68040 today.

## 5. The port to the superproject

Stage 1 of the plan keeps today's port so that the wrapper `TG68K.vhd` does not change:

```
mem_req, mem_write, mem_instr, mem_size[1:0], mem_line, mem_addr[31:0], mem_wdata[31:0], mem_fc[2:0], mem_cach   (out)
mem_ack, mem_burst, mem_rdata[31:0], mem_berr                                                                    (in)
ipl_n[2:0], ipl_v20, snoop_stb, snoop_addr[31:0], region inputs (z2ram_ena, z3ram_*, ichip_ena, chip8m, slow_cfg, z3ram_rtg) (in)
nresetout, cacr_out, vbr_out, cache_maint, debug_*                                                               (out)
```

Handshake as documented at the top of `rtl/soc/ap68040_minimig.sv`: `mem_req` is a level, `mem_ack` one clock
pulse with the data, `mem_burst` marks the four beats of a 16-byte line read. The new core's bus unit
(`ap68080_biu`) speaks this port directly; the 68040 pin bus (TS/TA/TBI/TCI, arbitration, snooping) is not built,
and the bridge module disappears.

The rules, as today's bridge and `TG68K.vhd` keep them. `tb/mem_port_model.sv` answers by them and reports a core that
breaks one:

- `mem_req` rises with all fields valid; they do not change until the last answer. The core drops `mem_req` on the clock
  edge at which it takes that answer, so it is low for at least one clock between two requests. Between two stores that wait
  in a row it is low for three clocks, with `STORE_B2B=1` for two; the parts of one misaligned store follow after one. Each store
  is a request of its own in either case, in program order, and behind a bus error the next one takes the longer way.
- `mem_size`: 0 byte, 1 word, 2 long. Words are on even addresses, long words on multiples of 4: the core splits
  misaligned accesses. Write data and read data are right-aligned; read bits above the operand are not defined.
- `mem_line` comes only with a long-word read. Answered as a burst: four `mem_ack` with `mem_burst` high, the addressed
  long word first, then upwards, wrapping inside the 16 bytes; there may be clocks between them. Answered with one
  `mem_ack` and `mem_burst` low: only the addressed long word was read, and the core asks for the other three.
- `mem_blk` (`LONG_LINE=1`; else always 0): 0 is a request as above. All ones, only with `mem_line`, asks for the whole
  64-byte line: `mem_addr` is long word 0 of the 16 bytes that hold the wanted one, and the answer is 16 `mem_ack` with
  `mem_burst` high, upwards and wrapping inside the 64 bytes, with clocks between them wherever the memory likes. One
  `mem_ack` with `mem_burst` low refuses that: it is the addressed long word, the core reads the other three of its 16
  bytes one by one and the rest of the line with 16-byte requests. A core or a memory without `mem_blk` works with one
  that has it. Behind such a line `mem_req` is low for three clocks (the Minimig's wrapper needs two).
- `mem_berr` for one clock in place of a `mem_ack` ends the request, in a burst at any beat. (The design ties it low today.)
- Lines are written as four long-word requests for each dirty block of 16 bytes; with `LINE_WB=1` in one job, if the memory takes it:
  `mem_lreq` is a level, never together with `mem_req`, with `mem_addr` in the line. The memory answers with a pulse of
  `mem_lroom` for each 16 bytes it has room for, at least five clocks apart, or, in place of the first one, with a pulse of `mem_lno`: it does
  not do that, nothing has been written, and the core sends this line as long-word requests. For every `mem_lroom` come
  four long words, one a clock, upwards, with `mem_wv` on `mem_addr` and `mem_wdata`, a fixed seven clocks behind it; a block comes once, only if it is
  dirty, and the lowest first. `mem_lreq` falls in the clock behind the last `mem_lroom`. The next `mem_req` or `mem_lreq` comes behind
  the last `mem_wv`. There is no bus error for them: a memory that could give one has to refuse. The store counts as done when its last
  `mem_wv` has been there, so what asks "is it in memory" (`snd_ok`, `rst_ack`, a fence) must also look at what the memory still holds.

Clock: the core runs on the design's `clk_114` (113.44 MHz), or on a slower output of the same MMCM if the
gate of T012 says so (the choices and their bus consequences: `BUDGET.md`, section "Clock choices"). On
`clk_114` the port is synchronous with the SDRAM and DDR3 controllers and the ratio logic of today's wrapper
(`cpu_r2.xdc`, the phase marker) is not needed. On any other clock the port gets a request/acknowledge
handshake through two-flop synchronisers; it costs two to three clocks per cache miss and nothing on a hit.

What may have to change in the Amiga design, and only on branch `openaars-080-114MHz`:

| Change | Why | Task |
|---|---|---|
| Wrapper generic for the new core, clock mux to `clk_114` | integration | T040 |
| 64-byte bursts from the DDR3 and SDRAM controllers (one request, 16 beats) | miss time; today four requests | T045, after measurements |
| The SDRAM controller's second-level CPU cache (1,048 LUTs) | the 64 KB data cache makes it redundant for reads; it also does write combining and coherency for chip RAM (project note `lutsave-branch`), so it stays until measured | ideas I205 |
| No Agnus change | rule: verification first | - |
