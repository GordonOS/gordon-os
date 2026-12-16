"""py65 benchmark of the Prolog interpreter on the corpus in tests/prolog/bench.

Each case is a program (NAME.pl), the queries asked of it (NAME.q) and the answers it
must print (NAME.expected), typed at the prompt and answered exactly as
prolog_corpus.py does. The benchmark adds two things to that: it checks that the
answers stay the same (a faster interpreter must still be right), and it times every
query.

The time is counted by py65's MPU: `processorCycles` is read at each prompt (the
`kReadString` trap), so the cycles between two prompts are the cycles the query and
its answer took, in the interpreter's own instructions. The kernel calls the harness
serves in Python (printing) are not charged, so the figures are a lower bound. At 1
MHz -- 985,248 cycles a second on a PAL C64 -- the cycles give the seconds.

LIPS (logical inferences a second) is printed where the benchmark's own call count
has a formula: naive reverse of n is n(n+1)/2 append/3 calls and n+1 nrev/2 calls;
the doubly recursive fib(n) is 2*fib(n+1)-1 calls. The query's own setup (findall
over between/3, the length check) is inside the measured time, so that figure is a
lower bound as well.

Usage: python tests/py65/prolog_bench.py [root] [--quick]
       --quick runs the first query of every case only (for a fast check)
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, DEFAULT_FONTS, sample_files  # noqa: E402

BENCH = os.path.join(ROOT, "tests", "prolog", "bench")
FILES = dict(DEFAULT_FONTS, **sample_files(ROOT))
PAL_HZ = 985248
QUICK = "--quick" in sys.argv
LIMIT = 4000000000

fails = 0


def source_lines(path):
    """The clause or query lines of a bench file: blank and `%` lines dropped."""
    out = []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line and not line.startswith("%"):
                out.append(line)
    return out


def assert_goal(clause):
    """A clause line as the goal that asserts it: a rule needs its own parentheses."""
    body = clause[:-1] if clause.endswith(".") else clause
    if ":-" in body:
        body = "(" + body + ")"
    return "assert(%s)." % body


def fib_py(n):
    a, b = 0, 1
    for _ in range(n):
        a, b = b, a + b
    return a


def inferences(query):
    """The benchmark program's own predicate calls, where the count is a formula."""
    if not query or "(" not in query:
        return None
    inner = query[query.find("(") + 1:query.rfind(")")]
    args = [a.strip() for a in inner.split(",")]
    if not args or not args[0].isdigit():
        return None
    n = int(args[0])
    if query.startswith("nrev_bench("):
        return n * (n + 1) // 2 + n + 1      # app/3 and nrev/2 calls
    if query.startswith("fib("):
        return 2 * fib_py(n + 1) - 1          # the naive fib's calls
    if query.startswith("trib("):
        return n + 1                          # the tail-recursive fib's calls
    return None


names = sorted(f[:-2] for f in os.listdir(BENCH) if f.endswith(".q"))
print("%-9s %-24s %12s %9s %10s" % ("case", "query", "cycles", "seconds", "LIPS"))
for name in names:
    clauses = source_lines(os.path.join(BENCH, name + ".pl"))
    queries = source_lines(os.path.join(BENCH, name + ".q"))
    expected = source_lines(os.path.join(BENCH, name + ".expected"))
    if QUICK:
        queries = queries[:1]
        expected = expected[:1]
    gone = len(queries)
    lines = [assert_goal(c) for c in clauses] + queries + ["halt.", "halt."]
    marks = []

    def on_read(sess, i, marks=marks):
        marks.append(sess.mpu.processorCycles)

    try:
        s = Session(lines, files=FILES, on_read=on_read)
        s.run(limit=LIMIT)
    except Exception as exc:                       # noqa: BLE001 -- one case must not
        print("FAIL %-9s %s" % (name, exc))        # stop the rest of the run
        fails += 1
        continue
    base = len(clauses)
    got = []
    for reply in s.replies[base:base + len(queries)]:
        got.extend(l.rstrip() for l in reply.strip("\n").splitlines() if l.strip())
    if got != expected:
        fails += 1
        print("FAIL %-9s the answers changed" % name)
        for g, e in zip(got + ["(none)"] * len(expected), expected):
            if g != e:
                print("     expected: %s" % e)
                print("     printed:  %s" % g)
    for j, q in enumerate(queries):
        cycles = marks[base + 1 + j] - marks[base + j]
        li = inferences(q)
        lips = ("%10.0f" % (li * PAL_HZ / cycles) if li and cycles else "%10s" % "-")
        print("%-9s %-24s %12d %8.2fs %10s"
              % (name, q, cycles, cycles / float(PAL_HZ), lips))

print("bench: %d case(s), %d failed" % (len(names), fails))
sys.exit(1 if fails else 0)
