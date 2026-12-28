# Tests

Two kinds of test, both run against what the build produced (`build/` and `tasks-out/`):

- **py65** (`tests/py65`) runs kernel routines and library entries in the
  [py65](https://github.com/mnaberez/py65) 6502 emulator, with the REU emulated by
  `tools/measure-cycles.py`. They need no emulator window; most take seconds, the
  Prolog tests minutes (`--shard I/N` runs one share of them).
- **VICE** (`tests/vice`) boots the system in VICE and drives it through the binary
  monitor, the way a user would: commands, tasks, games, BASIC. They take minutes and
  open a VICE window.

`tools/verify-map.ps1` and the gates in [docs/development.md](../docs/development.md)
check the build itself; these tests check behaviour.

**In VS Code:** install the Python extension (recommended by
`.vscode/extensions.json`); the Testing sidebar discovers `tests/test_project.py` and
exposes **TestBuild**, **TestSourceGates**, **TestCPy65**, **TestPy65** and
**TestViceSmoke** as individually runnable tests. The equivalent CLI is
`python -m unittest discover -s tests -p "test_*.py"`, while `tests/run_py65.py`
remains the sharded runner used locally and in CI.

**The py65 tests run in CI** (`.github/workflows/build.yml`, a three-job matrix, one
share of the tests per job), against the build each job has just made, so a broken
routine cannot reach a pull request as a green one. The headless VICE smoke session
runs nightly under `xvfb-run` (`.github/workflows/vice.yml`); the interactive VICE
drivers need an emulator binary, its ROMs and a window, so they are local only.

## Before you run them

1. A `.venv` with py65 (see [docs/development.md](../docs/development.md) → *One-time
   setup*), on `PATH` or invoked directly:
   `$env:PATH = "$PWD\.venv\Scripts;$env:PATH"` (Windows PowerShell),
   `export PATH="$PWD/.venv/bin:$PATH"` (Linux/macOS; Git Bash on Windows uses
   `Scripts`), or just run `.venv/bin/python tests/run_py65.py`.
2. A current build: `tools/build-kernel.ps1`, then `tools/build-tasks.ps1`.
3. For VICE, a scratch REU image built from that build. **Never boot the tracked
   `reu/REU.bin` or `reu/REU-C64U.bin`.** Build an image under `temp/`:

   ```bash
   pwsh -NoProfile -File tools/build-reu.ps1 -Out temp/REU-test.bin -C64UOut temp/REU-test-c64u.bin                       # Linux/macOS
   powershell -NoProfile -ExecutionPolicy Bypass -File tools/build-reu.ps1 -Out temp/REU-test.bin -C64UOut temp/REU-test-c64u.bin   # Windows
   ```

   The VICE scripts boot a copy of the image you name (in `temp/vicetest/`), so the
   image itself is never written, and they use a scratch VICE config there, never your
   own `vice.ini`. VICE's path comes from `tools/vice-drive.py` (`resolve_vice`). The
   copy is deleted when a session closes; a smoke run that fails its comparison keeps
   it (`kept temp/vicetest/run-<port>.bin`) — that image is the filesystem the failure
   left behind.

## py65

```powershell
python tests/run_py65.py                  # every test against the current build
python tests/run_py65.py --base temp/base # also compare against an earlier build
python tests/run_py65.py --shard 2/3      # only the second of three shares
```

Each test's line shows its running time. `--shard I/N` splits the tests into N shares
of about equal running time (by the times in the runner's `WEIGHT` table; a test not
listed there counts as one second) and runs share I. CI runs the three shares of
`--shard I/3` as parallel jobs. A new test that takes more than a few seconds belongs in
`WEIGHT`, or the shares drift apart.

`--base DIR` is a directory holding `gordon-os.prg` and `main.sym` of another build.
Save them from `build/` **before** a change, then run with `--base` after it: that is
how a layout change (code or data moving) is shown not to change behaviour.

| Test | What it checks |
|---|---|
| `key_wait.py` | `findNextAlive` with tasks parked in `scanOrYield` (who runs, who is skipped), `scanOrYield`'s mark, `zeroSwitchShadow`'s clear |
| `brk_and_input_wait.py` | a `BRK` kills the faulting task and records the crash; a timer IRQ does not; `scanOrYield` with and without a key |
| `break_request.py` | RUN/STOP+RESTORE: which task the NMI names, and what the next tick does with it |
| `switch_block.py` | `kArgDma` saves and restores the 15-byte switch block for all 24 slots; `clearKArgShadow` |
| `stack_dma.py` | `stackDma` save/restore for every slot at four stack depths |
| `init_tcb.py` | `initTCB_ptr` builds a new task's first stack frame correctly in every slot |
| `screen_lib.py` | `screen.lib`'s five entries against the kernel tables they use |
| `header_abi.py` | `dynParseHeader`: every built binary's header parses; a wrong interface version (`TASK_ABI`), bad magic or bad fixup offset is refused with the right error and a balanced stack |
| `musedit_decode.py` | the assembled `muLnDec` against `gen-mus.py`'s decoder: all 256 options of the `$01` family (the 16 REL and 16 DCY values exact), all 20 exact command bytes x 256 options, and the packed P-W/DTN/POR commands across every high nibble |
| `musedit_picker_mouse.py` | the CMD overlay's picker pointer hit test and click edge, with the overlay in the window and `muSample` stubbed: every one of the 49 entries answers its own id from its field's cells, border, gap and past-AUX cells answer 0, the first sample only records the entry in MU_POP_HOV, a move to another entry answers 1, a press edge answers 2 and latches MU_PREVLEFT, held and off-list presses answer 0 |
| `musedit_transpose.py` | TPS and RTP as semitone counts: the resident `muTrDec` against the player's own decode for all 256 raw operands and both transposes, the CMD overlay's `mqTransEncOv` for every magnitude the prompt accepts in both signs, pack and unpack as inverses, and the manual's quoted values (`TPS 46` +2, `TPS 12` +12, `RTP 115` +3, `RTP 91` zero) |
| `sprite_slots.py` | the eight sprite slots: `sprFrameDma` puts each frame in its slot and nothing else, `sprRestoreFrames` fills all eight, `spriteCommit` publishes the pointer bytes; with `--base`, the same frames give the same bytes on both builds |
| `diff_relocated.py` | (`--base` only) `clearSlotShadows`, `sprInstall`, `spriteCommit`, `fontDmaTo`, `fontGlyph`, `dlInstallCursor`, `scrollScreenSlot`, `scrollRegionDown` and pool placement give the same result on both builds, comparing writes by symbol, not by address |
| `allocator.py` | `allocFromPool`/`freeFromPool` against the bitmap — first fit, a hole reused, a free clearing only its own run, the refused requests (0 pages, more than the pool, the per-owner cap) and the top-down direction — and `kMalloc`/`kFree`: the block's table entry and page count, `kFree` of a non-block, and `freeMallocBlocks` freeing one owner's blocks while another owner's stay. Its constants are derived, not restated: the page count from the largest request an empty pool grants, `POOL_BASE` from a block at page 0, the cap from 64 fitting and 65 not |
| `reu_banks.py` | `reuDmaRange` across a bank boundary: bytes land in order, one DMA per bank, `kPtr` comes back as it arrived and `reuFsPtr`/`reuFsRemain`/the length are unchanged. Also a range ending exactly on a boundary, two bytes straddling it, a 16 KB remainder after the split, a range starting on a boundary, and a zero length |
| `poolchk_command.py` | `poolchk.com` recomputes the expected pool bitmap from libraries, normal/shared/swapped dyn tasks, program RAM and malloc blocks, compares it with `poolBitmap` and reports mismatches/free-run stats |
| `c_malloc.py` | Compiles and runs `c_malloc_probe.c`: C `malloc`/`free` slab suballocation over `kMalloc`/`kFree`: tiny and small allocations share one page, freed blocks are reused without another `kMalloc`, 250/253-byte requests still fit slab area, 254/600-byte requests fall back to page-granular `kMalloc`/`kFree`, and only page-granular frees reach `kFree` |
| `ipc_coop.py` | Loads `ipc.lib` in py65 and checks cooperative channel ownership (`IPC_CTL_CLAIM`/`RELEASE`/`OWNER`), role enforcement on byte and block post/pick, mailbox 0 request/reply header convention, conflicting/wrong-role refusals, idempotent/force release and cooperative reclaim |
| `c_stdio_path.py` | Compiles and runs `c_stdio_path_probe.c`: path streams via `fopen_path`/`open_path`/`fopen_sized*_path`, `remove`/`rename` (flat and path), `mkdir`/`rmdir`/`chdir`/`getcwd`, error mapping and the derived `LIB_DIR`+`LIB_FSREAD`+`LIB_FSWRITE` mask |
| `c_stdio_write.py` | Compiles and runs `c_stdio_write_probe.c`: fixed-size writes over `fswrite.lib` (`fopen("r+")`, direct `O_WRONLY`/`O_RDWR`), capacity/read-only errors, `fopen_sized`/`fopen_sized_rw` create and `fopen_sized_append`/`_rw` with explicit logical length, duplicate/zero/invalid/mismatch cases, persisted bytes and the derived library mask |
| `c_stdio.py` | Compiles and runs `c_stdio_probe.c`: read-only C stdio over `fsread.lib` (`fopen("r")`, `fread`, `fgets`, `fgetc`, `fseek`, `ftell`, `rewind`, `fclose`, direct `open`/`read`/`lseek`/`close`), EOF and error cases, screen-coded names and the derived `LIB_FSREAD` mask |
| `textutils.py` | Runs the C text utilities (`more`, `manual`, `hex`, `grep`, `wc`, `sum`) over a virtual FS: ASCII and screen-coded text, short and paged text, `q` at a pause, explicit hex range, 8-byte/39-column hex rows, matches/no-match, word/line/raw-byte counts, deterministic CRC-16/CCITT and missing files |
| `crash_command.py` | `crash.com` reports the pending BRK record (slot, PC, task name), clears it, and reports `CRASH NONE` when there is none |
| `basic_fill_block.py` | EhBASIC `fillBlock` splits `kReuFillReu` at 64 KB bank ends and at the >512 KB bank 7 to 8 step, including an exact bank-start address; verifies the sequence of address/bank/length requests and completion |
| `interrupt_edges.py` | `libLoad` success/missing/corrupt and `libHold` preserve the caller's I flag (`php`/`sei`/`plp`) |
| `restore_stress.py` | repeated `dlEvict`/`dlRestore` cycles on `ctsk.tsk`: code pages, instance-buffer zeroing, library refcounts, SWAPPED/ALIVE state and missing-file refusal |
| `spawn_buffer_reuse.py` | `spawnCore` buffer allocator: a 255-byte spawn fills the remaining heap after the shell's buffer, a zero-dataSize spawn into that slot returns its 255-byte capacity to the free-list, and the next 255-byte spawn reuses it with no heap growth |
| `eviction_stress.py` | `dlEvict` on the real kernel: one victim with code, program RAM, a library and a malloc block; two victims with a shared library released at refcount 0; largest-first selection; NOT_EVICTABLE, SLEEPING and `dlNoSelfEvict` skips; exact pool-bitmap accounting |
| `libhold_masks.py` | `kLibHold`: the low keep mask is stored, libraries outside the low 8 bits (ids 8-23, not expressible in A) are released and the stored high/top mask bytes clear to 0 |
| `fs_dirs_lib.py` | `fsread.lib` returns directory entries (`DIR` flag, size/offset zero, parent slot) and child files; `fswrite.lib` refuses directory names and nested bare names as duplicates without using directory slots; `kReuFindFile`/`kReuOpen` find a nested bare name; `fsxFormat` writes version 2 |
| `fs_dirs_path.py` | `dir.lib`: explicit/rooted/cwd-relative path resolution, `mkdir` (root/nested/duplicate/missing parent), `rmdir` (empty/non-empty/root/cwd), and global cwd get/set persisted in header slot 0 bytes `+24/+25` |
| `directory-commands.py` | VICE end-to-end suite for `pwd`, `mkdir`, `rmdir`, `cd` and `dir <path>`: root/nested creation, duplicate and missing errors, cwd display/refusal, empty/non-empty removal and directory path resolution |
| `dir_commands.py` | `mkdir`/`rmdir`/`cd`/`pwd` command tasks parse complete paths, print success/error messages, call the matching `dir.lib` entry and print the reconstructed path (including nested `/music/sub`) |
| `loader_fuzz.py` | 96 fixed-seed mutated task headers through the real `dynParseHeader`: clean return, balanced stack and documented error codes on every accepted/rejected case |
| `loader_mask24.py` | ABI v10's 3-byte libMask end to end: header parse at +10..+12, eager refcounts for ids 16/18, release, top-byte reload/evict handling and `kLibHold` clearing the top mask byte |
| `loader_pending_error.py` | `dlSelfEvictedExit` parks the loader error (`kArg`) and caller task slot in `dlPendingErr`/`dlPendingSlot` before `dlRestore` (error 12/slot 3 and error 4/slot 2), and both addresses are published kernel labels |
| `find_alive.py` | `findNextAlive`'s gates: `TA_PAUSED`/`TA_SLEEPING`/`TA_DEAD`/`TA_SWAPPED` skipped, a thread child run while its parent is alive/paused/sleeping, and held when the parent is dead, swapped, `$FF` or `$FE` — while a `kDynLoad`ed child of a dead spawner still runs |
| `frame_service.py` | the NMI frame service: `frmTimerInit` on simulated PAL, NTSC and first-NTSC VICs (period, fire line, on-time limit, NMI enabled); `frameService` writes the owner's colours only while the timer says the NMI is on time; `nmiHandler`'s three paths (timer, RUN/STOP+RESTORE with the pool task's I cleared, a swallowed `BRK` to `irqBrk`); `frameCount` counts every frame, late or not, and the sprite commit publishes the shadow when on time and nothing when late or while `sprBusy` is set (the fine scroll still applies); `irqHandler` has no VIC branch; `splitArm` turns a requested line into timer B's count on PAL, NTSC and the first NTSC VIC, consumes the request and arms nothing for a line already passed, a timer B NMI calls the displayed task's hook with the next event (not after a display switch), a frame hook's request arms timer B, and `splitGate` waits only while a split is under 1,280 cycles away; `stackDma` parks SP before the switch-in transfer; `frameScroll` puts the displayed task's own fine-scroll bits into `$D011`/`$D016` (keeping display enable off when the screen is blanked) and the standard ones for a task that never set its own or nothing displayed, a late NMI writes nothing; the frame hook runs after the colours with decimal mode off for the displayed task only, while it is resident (not dead or swapped, not without an address or on a late frame); slot reuse and eviction reset a slot's frame state and leave the others alone; every slot starts standard; the NMI returns A, X, Y intact after a hook that clobbers them |
| `reu_chunks.py` | `reuToC64`, `reuFromC64`, `reuFillC64` and `reuFillReu` at nine lengths (1 to 8,192 bytes, under, at and over one 1 KB piece): the data is what one transfer moves and nothing past it changes, every piece is at most 1 KB and they add up, and X and Y come back as they went in |
| `workspace_bank.py` | `clearSlotWorkspace` for slots 0, 1, 15, 16 and 23: exactly the slot's 4 KB in banks 248-249 is cleared, every other slot's workspace and REU bank 0 are untouched |
| `overlay_load.py` | `overlay.lib` as built, relocated into the pool, driven through `ovltest.com`'s glue (`src/tasks/overlay.inc`) with the task placed at pages `$53` and `$70` and its two overlay files served by `tools/py65overlay.py`: `init` finds the files, checks their heads and stamps and sets the delta; each overlay lands in the window equal to the check assembly or to the base bytes with every fixup moved; a resident overlay costs no read; a change under a live overlay is refused with the window untouched and `reset` clears the guard; out of range is refused; `kPtr`, `srcPtr` and `kArg` survive; a wrong stamp in either file, a missing second file and no files at all disable it; a file cut inside an overlay fails cleanly and the next entry loads; reads across a 512 KB step and a 64 KB bank end land correctly, an overlay 40 KB into its file loads and a read past 64 KB is refused; a change paused mid-way while a second task changes its own overlays resumes correctly |
| `solo_switch.py` | a switch that stays on the task leaves every per-task array, the kArg block and the whole REU shadow byte-identical; the priority-2 shortcut moves only `taskSliceLeft` and runs no DMA; and with two tasks the ZP window travels both ways — the outgoing task's bytes to its own shadow, the incoming task's back into ZP |
| `prolog_bench.py` | the benchmark corpus in [tests/prolog/bench/](prolog/bench/README.md): naive reverse, N-queens, Fibonacci (recursive and tail) and a 100-fact family database, asked at the console like the correctness corpus; the answers are checked and each query is timed by py65's own cycle count between prompts, with the seconds at 1 MHz and LIPS where the benchmark's call count has a formula |
| `prolog_arith.py` | the arithmetic at the console: `is/2` over `+ - * / // mod`, unary `-`, `abs`, `sign` with the operator table's precedence; the INT/LONG edges and canonical results (`X is 2 + 3, X == 5`); values whose upper word is `$0100` or `$8000`; the 32-bit wrap; `//`, `/` and `mod` over every sign combination; division by zero and a bad expression answered with their error; `=:= =\= < > =< >=` across INT and LONG; `succ/2` both ways, `between/3` generating and testing, `length/2` both ways |
| `prolog_boot.py` | the prolog task's boot on `tasks-out/prolog.bin`, with the kernel API served by [tools/py65prolog.py](../tools/py65prolog.py): a fresh run takes a surface and the display and prints `GordonProlog v1.0` on the screen's second line and `?- ` two lines under it; a line that is not `halt.` is answered as a query and the prompt comes back; `halt.` leaves by `SYS_EXIT` with no `kFreeScreen`; a task that gets no surface leaves having printed nothing; a task without `prolog.ovl` says `? no prolog.ovl` and leaves; the text printed for each line is attributed to it with the prompt excluded |
| `prolog_builtins.py` | the built-ins that are not arithmetic, at the console, each query against the line it is answered with: `once/1`, `\+`; the type tests and `is_list/1`; `==`, `\==`, `compare/3` across every kind of term (the standard order), and `@<`, `@>`, `@=<`, `@>=` agreeing with it, read and written back as operators, `@` and the braces ordered as ASCII does; `\=` leaving no binding; `functor/3`, `arg/3`, `=../2` both ways, `copy_term/2` (fresh variables, shared ones kept shared), `term_variables/2`; `findall/3` over a backtracking goal and with none; `bagof/3` once per binding of a free variable and `^` for one bag, `setof/3` sorted without duplicates, both failing on no solution; `sort/2`, `msort/2`, `keysort/2` (stable) across kinds, a non-pair to `keysort` is `? bad argument`; `write`, `writeq`, `print`, `tab` with the answer on its own line; `clause/2` and `retract/1` backtracking, `retractall/1`, `abolish/1` |
| `prolog_console.py` | the console on `tasks-out/prolog.bin` running through its overlays (`prolog.ovl`, served as `overlay.lib` leaves it): `;`, `n` or space for the next answer and any other key ending it with `.`, `false.` after the last answer that left a choice point, `.` at once when none is left; `true.` and `false.`; a query and a list over two lines (the `|:` prompt); a blank line and a comment line; a syntax error and the prompt after it; the list library; a user's `member/2` replacing the library's; `halt/0` inside a query; RUN/STOP breaks off a clause typed over lines and the next prompt reads afresh; 14 queries of 20 trailed bindings each answer (the trail starts empty at every query) |
| `prolog_corpus.py` | the Prolog corpus in [tests/prolog/](prolog/README.md): each case's clauses are typed as `assert(...)`, then its queries (a query may `load/1` one of the image's sample programs in `src/prolog/`, which the harness holds as the image does), and the answer line printed for each is compared with the case's `.expected`; a case with an empty `.expected` is reported as skipped, so the corpus grows one case at a time |
| `prolog_files.py` | `save/1`, `load/1`, `consult/1` and `listing/0,1` with the harness's in-memory files: a save writes each clause's `writeq`, a full stop and CR NUL in screen codes, and a load reads it back to the same database; saving again replaces the file, a read-only file refuses and stays, no temporary is left; hand-written text (comments, blank and indented lines, two clauses on a line, the letter m, a `%` in quotes) loads; a file loaded twice does not double its predicates and leaves the others; a clause that does not read, or is longer than the line, stops the load at its line with the clauses before it kept, and a line past 255 is named right (line 290 of a 300-line file); `? no such file`, `? bad file name`, `? bad argument`; an empty database; `halt` with the database changed warns once, and leaves at once after a save or a load; `run prolog <name>` loads the program at start |
| `prolog_db.py` | the clause database on the booted task (`Machine` in [tools/py65prolog.py](../tools/py65prolog.py)): `assert`, `asserta` and `abolish` by label, `clause/2`, `retract/1` and `retractall/1` as queries through the solver: `assertz` appends and `asserta` prepends; `clause/2` unifies the head and the body (a fact answers `B = true`); `retract(p(b))` removes the clause once; `retract` by head and body matches only the rule whose body also unifies, and `retract(Head)` removes a fact, never a rule; `retractall` empties the predicate and binds nothing; `abolish` drops the predicate and takes its record out of its bucket chain (a predicate in the same bucket then takes the freed record and both lookups end); a number and an unbound variable are refused by `assert`; `assert` stores a copy, so binding the caller's variable leaves the clause alone, and the heap a console line gives back stops above it; the clause order holds across `assertz`, `asserta` and retracts of the last and a middle clause (the record's last-node pointer); the renamer copies compounds, lists, shared variables and LONGs exactly with fresh variables; a 17-variable clause matches and a 33-variable one is refused with "too many variables" |
| `prolog_dbfile.py` | `prolog.db`, the 64 KB REU file the clauses live in: the prelude is in the file at start and the heap holds none of it; 1,500 facts and 400 rules asserted and queried by first argument, the last as fast as the first, and a query's heap room the same with them stored (a 600-element list); `retract`, `abolish(Name/Arity)`, `clause/2` and `listing` over the file; a churning program fills it and a compaction frees the dead records with choice points open across it, one standing on a retracted clause; live clauses that fill it are `? database full` and the session goes on; no filesystem room is `? no room for prolog.db` at start |
| `prolog_dcg.py` | grammar rules and braces at the console: `{T}` reads as `'{}'(T)` and writes back, `{}` and `!` print bare; `listing` shows each rule's translation (`[]`, `!`, terminal lists, `{Goal}`); a grammar consulted from a file parses, fails on a non-sentence, returns a remainder and generates every sentence through `findall`, with `;`, `->`, `\+`, a variable body and `phrase/2,3` on a list; `consult` of a file of grammar rules answers `true.` |
| `prolog_io.py` | keyboard input and character output at the console: `read/1` reads a term at `\|: `, over lines, twice in one query, its variables its own (the query's `X` stays bound), RUN/STOP `end_of_file`, a term that does not read `? syntax error` and the next query answering; `get_char/1` takes a key unechoed (a letter, RETURN `end_of_line`, RUN/STOP `end_of_file`, DEL `del`, a cursor key passed over); `put_char/1` prints one character and refuses anything else, and `put_char(del)` rubs out the character before the cursor, mid-row and across a row's start |
| `prolog_streams.py` | the file streams on the harness's in-memory files: `tell`/`told` send `write`, `writeq`, `nl`, `tab`, `put_char` and `listing` to a file written at exactly the text's size (CR NUL line ends, no temporary left), the answers staying on the screen; `telling`/`seeing` name the file or `user`; `append` adds to a file and `tell` starts it afresh; an empty output is two NULs; `see` makes `read/1` take each term (two on a line, comments skipped) then `end_of_file`, and `get_char/1` each character, `end_of_line` and `end_of_file`; a missing input is `? no such file`; `told` to a read-only file is refused and leaves it; `save` and `consult` with an output file open are refused |
| `prolog_comments.py` | block comments: `/* */` after a full stop, inside a term and before a query read as a space; one over typed lines keeps the clause open (`\|:`) with a `.` and a `%` in it ending nothing; `/*` in a quoted atom is text; an unclosed comment keeps the clause open until the line that closes it; a file with a header comment over lines (a `%` and a quote in it), one after a clause, one inside a clause over two lines, a `/*` and a quote inside a `%` comment (both the comment's), and a quoted `/* */` loads whole; a comment's lines take no room from the clause (six 60-character lines in a file, three long typed lines at the console) |
| `prolog_strings.py` | double-quoted strings at the console and in a consulted file: an answer shows a string quoted and `write/1` prints its text (a `'` in it is text); `""` inside is one `"` and `""` alone is `[]`; strings unify and compare by their text, in lists, in `member/2` and in the database; a `%` in a string is text; `=..` gives a string's character codes and builds one from codes; 63 characters read and 64 are `? syntax error`; a file's strings with an apostrophe, a `%` and a `/*` in them load, and `listing` writes strings back in quotes |
| `prolog_dungeon.py` | the `dungeon.pl` sample (the text adventure), loaded from the image's samples and played with keys typed as a player types them: `consult` answers `true.`; the guardian's question answered; moving (the command typed with two mistakes that DEL rubs out), a refused move listing what is missing, entering a place, picking an object up and dropping it (each said), the inventory and leaving; an unknown sentence and `quit`; a wrong answer to the guardian ending the game; the whole game played to the final boss (every object, both gifts, every location with a requirement, the fullest inventory), checked on everything it printed |
| `prolog_cells.py` | the prolog task's data model, its routines called by label on the booted task: atom interning is idempotent and a name matches only in full; the atom table fills to its cap and then refuses a new name while still finding the ones it holds; a LONG is three cells and its two value words round-trip, 4095 and -4096 are INTs and 4096 and -4097 LONGs; deref follows a three-link chain and leaves an unbound variable alone; the heap fills to its last cell and the next allocation reports it full; and a task that gets no `kMalloc` block prints nothing and leaves |
| `prolog_unify.py` | unification on terms the task's own reader builds: `X = foo` binds and derefs to the atom; `f(X, b) = f(a, Y)` binds both ways; two different atoms do not unify and leave the trail at its mark; a LONG unifies with a LONG of the same value and not with a different one; `f(a)` does not unify with `f(a, b)`; a failed `f(X, b) = f(a, c)` undoes the binding it made; `[H|T] = [1, 2, 3]` takes the list apart; and a trail undo leaves a variable an unbound REF to its own cell |
| `prolog_read.py` | the Prolog reader and writer on `tasks-out/prolog.bin`: a term is read by the task's reader and written back by its `writeq` (called by label); every term of the plan's list (`a`, `X`, `-5`, `100000`, `[a,b|T]`, `foo(bar(1), X)`, `a+b*c`, `(a+b)*c`, `'hello world'`) round-trips, and typing the canonical text again prints the same text; the canonical forms, in standard `writeq` spacing (variables named `_A`.. by first appearance, INT and LONG decimals, lists, operators with the parens their precedence needs, `=..` and `^`, a negative number spaced from a symbolic operator); a `,` chain is right-leaning; a syntax error names its line and the next line still reads; 40 nested `f(` and 46 nested `[` are "term too deep" with the stack kept above its floor, a 25th named variable is "too many variables", and the next line reads after each; a 55-element list and a 20-goal conjunction read; a term deeper than the writer's stack ends in ` ...`; the heap top is the same at every prompt; the corpus files' clauses and queries round-trip |
| `prolog_solve.py` | the solver (`plSolve`/`plSolveNext`, called by label on the booted task; every solution of a query taken in turn and written with the task's own writer): `append/3` forwards, backwards and every split of a list; `member/2` enumerates in order then fails; a cut prunes its own clause's alternatives and not the caller's, a cut then a failure fails the call, a cut in `call/1` is local; `;` order, if-then-else commits to its condition's first solution and takes the else, `\+` and `not/1` bind nothing; naive reverse and a count down a list leave no choice point and no environment frame (the first-argument clause selection); an unknown predicate, a goal that is not callable and a full choice stack stop with their error, a predicate with no clause left fails; the console answers the first solution, `true.`, `false.` and the error lines |
| `prolog_font.py` | the Prolog task's font switch, on the three-byte kernel record only: the record at the first prompt is `prolog.fnt`'s and the exit restores the one the session found; a `setfont` between prompts is put back at the next prompt; a session that starts on `prolog.fnt` (a kill) restores `gordon.fnt`; a missing or short `prolog.fnt` is a message with no switch; and the session writes nothing to the filesystem. Also the shipped font file: `charsets/prolog.fnt` is 2 KB, differs from `gordon.fnt` at `$60`, `$6A`, `$74`, `$A0` and `$DE` only (a baseline bar, `}`, `{`, the mirror of `/` and `gordon.fnt`'s own `@`; `gordon.fnt` repeats its glyphs at `$6A`, `$74` and `$DE` elsewhere), and `gordon.fnt` itself is unchanged |
| `prolog_gc.py` | the collector (overlay G) at the console: a countdown over several heaps' worth of cells runs to its end and `gc_stats/3` counts the collections; a term held in each kind of root survives (a clause's variable in an environment, a choice point's alternative, a trailed binding, `findall`'s solutions so far, an asserted clause, a LONG and an open list in a query variable); backtracking into a choice point made before collections still resets the heap; a deep choice-point tree then a cut; `findall/3` over 500 solutions outgrowing the heap; a `copy_term/2` that runs out part-way runs again; a line whose read runs out is read again after one collection; live data bigger than the heap is `? out of memory` and the next query runs; two collections with nothing between: the second frees and moves nothing, and the atom table and the predicate table's keys are untouched |
| `prolog_limits.py` | each limit driven to its edge by a computed query, its message, and a plain query answering on the same session: the environment stack (a non-tail recursion, a `call/1` recursion, a left-nested conjunction), the choice stack and the trail -- also inside `findall/3`, `\+` and a condition; a left-nested expression too deep to evaluate; a copy, `term_variables/2` and `assert/1` with too many variables; live data bigger than the heap; the sorts past 255 elements (a list whose tails are bound variables as well); a clause over lines that fills the line buffer; the atom table and its name pool full; the predicate table full past 90 of the user's predicates, its predicates and the library still running; a non-tail recursion 100 levels deep runs and 200 fill the stack |

Each test also runs on its own: `python tests/py65/<name>.py`. It prints one line per
check (`ok` or `FAIL` with details) and exits non-zero on a failure. The machine they
run on is [tools/py65kernel.py](../tools/py65kernel.py) — the PRG + REU + symbols
loader and the REU/DMA emulation that `tools/measure-cycles.py` also measures cycles
with — so a test and a cycle figure always describe the same emulated hardware.

## VICE

Every script takes `--image` (required), and `--prg`/`--sym` (default: `build/`),
`--port` (default 6510; give each concurrent run its own) and `--out` (the log file,
default `temp/vice-<name>.txt`).

```powershell
python tests/vice/session.py --image temp/REU-test.bin
python tests/vice/musedit.py --image temp/REU-test.bin
python tests/vice/musedit-pair.py --image temp/REU-test.bin
python tests/vice/basic.py   --image temp/REU-test.bin
python tests/vice/shell.py   --image temp/REU-test.bin
python tests/vice/shell-history.py --image temp/REU-test.bin
python tests/vice/shell-compact.py --image temp/REU-test.bin
python tests/vice/shell-fscheck.py  --image temp/REU-test.bin
python tests/vice/fine-scroll.py --image temp/REU-test.bin --seconds 10
python tests/vice/frame-hook.py --image temp/REU-test.bin
python tests/vice/raster-split.py --image temp/REU-test.bin
python tests/vice/time-ampm.py --image temp/REU-test.bin
python tests/vice/loader-error.py --image temp/REU-test.bin
python tests/vice/gortris-moves.py --image temp/REU-test.bin
python tests/vice/edit-behaviour.py --image temp/REU-test.bin --big --out temp/edit-new.txt
python tests/vice/edit-undo.py --image temp/REU-test.bin
python tests/vice/shot.py    --image temp/REU-test.bin --scene grknoid --png temp/grknoid.png
```

| Script | What it does | Read the result |
|---|---|---|
| `smoke.py` | the headless smoke session: boot, `ver`, `help`, `ps`, `dir *.com`, `dir *.mus`, `attrib`, a refused `del`, `fsinfo`, `run basic` with its `DIR`, three of its messages (an error, an error `in line 10`, `INPUT`'s `extra ignored`) and `exit`, a task with the display switched away and back and a `kill`, a load refused for room (`gortris` pinned, `run grpaint` prints `? no space in pool` and the shell stays), a new `musedit` pair (`run musedit smkpair 2` opens both halves with no `? no scratch`, `V` reaches the right one), then `pool` — and the whole log compared with `tests/vice/golden/smoke.txt` | `smoke: the session matches the golden`, or a unified diff and exit 1; `--update` rewrites the golden, `--selfcheck` proves the comparison catches a changed line without an emulator |
| `session.py` | shell commands, every library, `fstest`, `ws`, `sprdemo` through display changes with a `dir` scrolling behind it, `sidplay`, `gortris`, `grknoid`, `fpdemo`, `grview`, the pool after them | the `--` probe lines should read True; diff the log against another build's |
| `musedit.py` | loads a tune (`--tune`, default `commodo`), plays it, stops, quits | the player's block moves, `sid.lib` is loaded, no "no player"/"no sid.lib" |
| `musedit-pair.py` | the editor on a stereo pair end to end: `axelf` opened as a pair, `V` to half 2, a note entered, `SHIFT`+`S`, `dir`, then `SPACE` playing 1+2 with both chips sampled at the same instant, stop, quit; and a mono tune's `V` refusal plus a mono play that leaves chip 2 silent | seventeen checks print ok, and the pair's play differs in 8 of 8 sampled blocks; it exits 1 on any failure |
| `sidstereo.py` | the two-chip player on its own: a controlled `.mus`+`.str` pair through mode 4 (one chip), mode 3 (a pair, both blocks moving and differing), a kill mid-play (both chips hushed) and mode 5 (the two blocks agreeing register for register), then a one-chip machine with the same pair | every check prints ok and the run ends `all correct`; it exits 1 on any failure |
| `basic.py` | `basic` from a fresh boot: INPUT, a FOR loop, RUN/STOP breaking a running program | `got hello: True; break in line 10: True` |
| `basic-paths.py` | `basic`'s paths for comparing two builds of `basic.tsk`: every graphics statement in program mode, the x/y range errors (hires and multicolour) with BOX and FILLBOX after them, scrolling, FP and string functions, DEF FN, program edits that move blocks both ways, LIST ranges, SAVE/LOAD and their refusals, DIR, the line editor's keys and INPUT | nothing by itself: run it on two images and diff the logs (the commands are in its header); the screen, the colours and a bitmap hash after each step must match |
| `prolog-paths.py` | `prolog`'s console for comparing two builds of `prolog.tsk`: the family-tree clauses typed as `assert(...)`, `ancestor(tom, X)` with `;` for every answer, the list library, `is/2` into a LONG, `findall/3`, `setof/3` with `^`, `msort/2` and `sort/2`, a query over two lines, `functor/3` and `=../2`, `write/1`, then `halt.` (`--keep` leaves VICE running instead) | nothing by itself: run it on two images and diff the logs (the commands are in its header); the screen after each step must match |
| `shell.py` | every message the shell can reach -- `help`, `ver`, `me`, `run` with no argument and with a missing name, the three `runbatch` refusals, `view 9`, `fsinfo`, `pool` and its press-any-key prompt, then `dir`/`type` | the screen after each step; on two builds the message text must be identical, and the `pool` rows show the shell's page count |
| `shell-nofile.py` | the same shell on an image with `shell.msg` deleted (see the script header for how to make one) | the shell starts, says `? no msgs` for a message it cannot read, and still reports a filesystem failure from the text it carries itself |
| `shell-config.py` | `shell.cfg` alias expansion (`l` and `ll`) and `runbatch` `$1`/`$2` argument substitution in VICE |
| `shell-history.py` | the prompt's history and completion: `ver`, `me`, CRSR-up twice and CRSR-down to the empty line (the key codes `keyTable` gives: `$85` up, `$84` down); a line entered twice is kept once; the left arrow on `run gort` (one match), on `run g` (several) and on a line the completion would take past 79 characters; then, with the prompt on the screen's last row, the recall and wipe of a 45-character line and HOME after typing past the last row | sixteen checks print ok; it exits 1 on any failure |
| `shell-compact.py` | `del basic.tsk` (the image's first file) and `compact`, which moves `shell.msg`; then `help` and `pool` | their text reads correctly after the move (the shell resolves `shell.msg` before each command) |
| `shell-fscheck.py` | `compact check` on two images built from the one you name: one with a file deleted, one with an entry's data offset moved below the packed size (`reufs.py`'s `corrupt_offset`). For each it boots a copy, runs the command and compares the filesystem half of the copy VICE wrote with the image it booted | the healthy run reports its file and deleted counts and the reclaimable bytes, the damaged one names the corrupt slot, and both leave the filesystem byte-identical; it exits 1 on any failure |
| `fine-scroll.py` | the B2 demos -- `ticker`, `ticker v`, `pan`, `pan h`, `pan v` -- each alone and beside `spirog`, which draws all the time; between the two, 8 switches to the shell and back; `q`. `--only "pan v"` runs one, `--seconds` sets each measurement's length | the coarse steps per measurement and how many were late (a row written after the beam reached it: that frame tears) -- 0 on a working build; the demo's border modes while displayed, the standard bits on the shell's screen, and the shell's screen keeping its lines; then `ticker` and `pan v` at once, each keeping its own border modes and stepping across switches (`--only two`); it exits 1 on any failure |
| `frame-hook.py` | two 4-byte frame hooks (`inc` a counter each) in gfx.lib's scratch block (`$FF00`), the shell's and `spirog`'s; `help`; `run spirog`; back to the shell; the shell's `taskHookHi = 0` | each hook's calls against `frameCount`: equal while its task is displayed, 0 while the other's is, 0 for both once the hooks are cleared |
| `raster-split.py` | a probe hook (`$FF00`) asks for a split at lines 60, 100, 150, 200 and 240 and records the line it runs on -- on the idle shell, then on BASIC printing and scrolling non-stop | every split reaches the hook on its line or the one before; it exits 1 on any failure (with `splitGate` disabled, BASIC's transfers make about one split in ten land 2-16 lines late) |
| `loader-error.py` | a self-evicted load failure under a fragmented instance heap: `dataHeap` is moved to 64 bytes below its end and recyclable buffers are cleared, then `run grchess` (255-byte instance) and `run prolog` (128-byte instance) are typed | each prints `? instance heap full`, the shell returns to its prompt alive, no task is left alive and `dlPendingErr` is 0; it exits 1 on any failure |
| `time-ampm.py` | `time` with 12-hour arguments (with and without a space before `am`/`pm`), 24-hour arguments, both 12 o'clocks, seven out-of-range arguments, and 11:59:59 AM and PM left to roll over; after each it reads the TOD hours (`$DC0B`, no side effects) and the line `time` prints | the stored hours follow the 6526 datasheet (bit 7 = PM), the printed AM/PM matches them, and bad arguments print the usage line; it exits 1 on any failure |
| `gortris-moves.py` | a game of `gortris` read from the bitmap, one piece per phase: `j`/`k` to each wall and once more against it, `s`/`a` and back in the open well and against both walls, RETURN, `p` twice, SPACE, then pieces spread and hard-dropped until `game over`, and a name typed into the hi-score table when the score makes it | the piece moves one column a press and stays drawn when a wall refuses it, a turn and its reverse give the shape back, RETURN steps it down, the pause text comes and goes, a drop lands on the floor, the game ends and the typed name is drawn; it exits 1 on any failure |
| `edit-behaviour.py` | `edit` on seeded files: typing, a full line's cascade, DEL and the join at column 0, RETURN, the cursor keys, HOME, INST/overtype, scrolling past 24 and 48 lines, mark/copy/cut/paste, clear, write-as, an empty save that deletes, and the font `fonts.map` gives a `.pl` file (installed while open, restored on quit; a `.txt` file leaves it alone); `--big` adds a 63 KB, 2,300-line file edited at its top, middle and end. Saved files are read back out of the image VICE writes | a log of the document window (rows 0-23) after each step and of every saved file: run it on two builds and diff the logs; the saved files must match (a screen row can differ by the blinking cursor cell) |
| `edit-undo.py` | `edit`'s undo and redo and its 64 KB limits. A seeded file is saved as loaded, edited (typing, RETURN, a backspace run across a join, overtype, a full line's cascade, copy and paste, cut, an edit after an undo) and saved; undone until `no undo` and saved; redone until `no redo` and saved. Then, on a file 13 bytes short of 65,535: a paste too big for it, a paste that wraps a full line past it, and a selection held at the clipboard's size. Last, on a file 2 bytes short of it: a key in the last column of the full last line, and one in a full line above a short one | twenty-four PASS lines: the typing run's undo puts the cursor back, an edit after an undo empties the redo stack, the undone file equals the original and the redone one the edit, both pastes are refused whole (`too big`, size and lines unchanged), past the size the cursor stops, the key on the last line is refused with the cursor and document unchanged and no undo step, and the one above the short line pushes a character into it; it exits 1 on any FAIL |
| `edit-folder.py` | `edit` saving in a folder: `cd /music`, open a seeded file, type enough to grow it, save, write-as `copy`, exit, then list `/music` and `/` | the grown file and write-as copy stay in `/music` and never appear at the root; it exits 1 on any failure |
| `edit-ascii.py` | `edit` on ASCII and screen-coded files: detects and preserves each format on save, and `run edit fresh ascii` creates a new ASCII LF file; also checks the filename field hides the second argument | all checks print ok; it exits 1 on any failure |
| `type-ascii.py` | `type`/`more`/`grep`/`wc` on ASCII and screen-coded files, RUN/STOP stopping `type` and normal/paged `dir`, `more` space/q paging | all checks print ok; it exits 1 on any failure |
| `shot.py` | one scene, then an exit screenshot | look at the PNG; compare two builds side by side |

The log holds the screen after each step (`==` lines) and the direct probes (`--`
lines). Comparing two builds:

```powershell
python tests/vice/session.py --image temp/REU-base.bin --prg temp/base/gordon-os.prg --sym temp/base/main.sym --out temp/base.txt
python tests/vice/session.py --image temp/REU-test.bin --out temp/new.txt --port 6511
git diff --no-index temp/base.txt temp/new.txt
```

Expect differences in pool addresses when the pool moves, and in where a `?` or a
half-drawn line falls (keys arrive while the machine runs, so timing varies). Anything
else is a change in behaviour. A baseline image needs the baseline's tasks: build it
from a checkout of that commit (`git worktree add temp/base-wt <commit>`, copy
`.vscode/settings.json` into it for the tool paths, build there with `-Out` under
`temp/`).

## The smoke session and its golden

`smoke.py` is the one VICE session that runs without a human: it types one fixed
script, records the screen after each step, and compares the whole log with
`tests/vice/golden/smoke.txt`. A differing screen is a unified diff and a non-zero
exit, so a change to what the machine prints cannot go unnoticed.

```powershell
python tests/vice/smoke.py --image temp/REU-test.bin              # compare
python tests/vice/smoke.py --image temp/REU-test.bin --update     # rewrite the golden
python tests/vice/smoke.py --selfcheck                            # no emulator: the comparison catches a changed line
```

The golden is the screen text decoded from the character matrix at `$2000` through
`charsets/gordon.fnt`, not pixels: the block cursor is drawn into the framebuffer and
blinks, so a pixel compare would need its cell masked out, while the matrix text is
stable between runs and reads as a diff. Steps wait for the screen to stop changing
(`settle`) after a fixed pause that bridges a task load, so a slow machine takes
longer rather than capturing half a listing.

Regenerate the golden only on purpose: a golden that moved with a change is not a
check. `.github/workflows/vice.yml` runs the session nightly and on request, headless
under `xvfb-run` — it needs an emulator and its ROMs, which is why it is a workflow of
its own and not a step in `build.yml`. The figures a seeded file moves — each
`dir <pattern>` step's `N file(s)` and `$xxxxxx free` — are checked on every pull
request by `tools/check-smoke-golden.py`, which reads the tracked REU image instead of
booting it; a new tune or command that makes the golden stale fails there in seconds.

The emulator comes from Ubuntu's `vice` package, which ships **no C64 ROMs**, so the
workflow unpacks the three it needs — `kernal-901227-03.bin`, `basic-901226-01.bin`
and `chargen-901225-01.bin` — from the repository secret `C64_ROMS_B64`: base64 of a
gzip'd tar holding those three files, dropped into `~/.local/share/vice/C64`. On a
workstation VICE already has them, and nothing else uses the secret. Without it the
workflow's "C64 ROMs for VICE" step fails with that instruction, before the emulator
ever starts.

`tests/vice/vicetest.py` is the shared harness: boot, the binary monitor, keys,
screen capture and display switching. It reads every kernel address from the symbol
file, so the scripts follow the layout of the build they run against.
