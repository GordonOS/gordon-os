"""Run every py65 test in tests/py65 against the current build (build/ and tasks-out/).

    python tests/run_py65.py                 # the current build only
    python tests/run_py65.py --base DIR      # also the differential and base comparisons
    python tests/run_py65.py --shard 2/3     # only the second of three shares of the tests

DIR holds gordon-os.prg + main.sym of an earlier build (copy them from build/ before
a change). Prints one line per test, with its time, and exits non-zero if any test fails.

--shard I/N splits the tests into N shares of about equal running time and runs share I,
so CI can run the shares as parallel jobs. Each test goes, longest first, to the share
with the least time so far, using the times in WEIGHT (seconds on a developer machine);
a test not listed counts as one second. Every test is in exactly one share.
"""
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
PY65 = os.path.join(HERE, "py65")

# Tests that take more than a few seconds; the rest count as one second each.
WEIGHT = {
    "loader_failure.py": 2,
    "c_runtime.py": 12,
    "c_sprdem.py": 5,
    "prolog_dungeon.py": 713, "prolog_dbfile.py": 646, "prolog_bench.py": 318,
    "prolog_gc.py": 278, "prolog_limits.py": 203, "prolog_corpus.py": 95,
    "prolog_read.py": 80, "prolog_files.py": 52, "prolog_console.py": 45,
    "prolog_builtins.py": 41, "prolog_db.py": 28, "prolog_solve.py": 22,
    "prolog_dcg.py": 20, "pool_alloc.py": 20, "prolog_font.py": 18,
    "sprmult_collide.py": 16, "prolog_arith.py": 10, "prolog_cells.py": 10,
    "prolog_streams.py": 10, "prolog_comments.py": 9, "prolog_io.py": 7,
    "stack_dma.py": 7,
}


def shard_of(names, n):
    """The share index (0..n-1) of each test name."""
    load = [0] * n
    share = {}
    for name in sorted(names, key=lambda s: (-WEIGHT.get(s, 1), s)):
        i = load.index(min(load))
        share[name] = i
        load[i] += WEIGHT.get(name, 1)
    return share


args = sys.argv[1:]
base = None
if "--base" in args:
    base = args[args.index("--base") + 1]

names = sorted(n for n in os.listdir(PY65) if n.endswith(".py"))
if "--shard" in args:
    spec = args[args.index("--shard") + 1]
    try:
        i, n = (int(x) for x in spec.split("/"))
        assert 1 <= i <= n
    except (ValueError, AssertionError):
        sys.exit("--shard wants I/N with 1 <= I <= N, not %r" % spec)
    share = shard_of(names, n)
    names = [s for s in names if share[s] == i - 1]
    print("shard %d/%d: %d tests" % (i, n, len(names)), flush=True)

failed = []
for name in names:
    cmd = [sys.executable, os.path.join(PY65, name)]
    if name == "diff_relocated.py":
        if not base:
            print("%-24s skipped (needs --base)" % name, flush=True)
            continue
        cmd += [base, ROOT]
    elif name == "sprite_slots.py":
        cmd += (["--base", base] if base else []) + [ROOT]
    else:
        cmd += [ROOT]
    t0 = time.time()
    r = subprocess.run(cmd, capture_output=True, text=True)
    secs = time.time() - t0
    last = (r.stdout.strip().splitlines() or ["(no output)"])[-1]
    print("%-24s %s %6.1fs  %s" % (name, "ok  " if r.returncode == 0 else "FAIL", secs, last))
    if r.returncode != 0:
        failed.append(name)
        sys.stdout.write("".join("    " + l + "\n" for l in r.stdout.splitlines() if not l.startswith("ok")))
        sys.stdout.write(r.stderr)
    sys.stdout.flush()

print("%d failed" % len(failed) if failed else "all passed")
sys.exit(1 if failed else 0)
