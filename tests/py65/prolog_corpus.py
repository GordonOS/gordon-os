"""py65 test of the Prolog corpus in tests/prolog (see tests/prolog/README.md).

Each case is a program (NAME.pl), its queries (NAME.q) and the answers it must print
(NAME.expected). The program's clauses are typed first, each as an `assert(...)` goal,
then each query (a query may load/1 one of the image's sample programs, src/prolog/), each through the built tasks-out/prolog.bin and the kernel API served
by tools/py65prolog.py. A case whose .expected file is empty is not answered yet and is
skipped -- the corpus grows one case at a time, with the step that makes it pass, so
this test reports the cases it ran rather than failing on the ones the interpreter
cannot answer yet.

Usage: python tests/py65/prolog_corpus.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, DEFAULT_FONTS, sample_files  # noqa: E402

CORPUS = os.path.join(ROOT, "tests", "prolog")
FILES = dict(DEFAULT_FONTS, **sample_files(ROOT))   # what load/1 finds: the image's samples
fails = 0


def source_lines(path):
    """The clause or query lines of a corpus file: blank and `%` lines dropped."""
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


names = sorted(f[:-2] for f in os.listdir(CORPUS) if f.endswith(".q"))
ran = answers = 0

for name in names:
    clauses = source_lines(os.path.join(CORPUS, name + ".pl"))
    queries = source_lines(os.path.join(CORPUS, name + ".q"))
    expected = source_lines(os.path.join(CORPUS, name + ".expected"))
    if not expected:
        print("skip %-8s %d clauses, %d queries: no expected answers yet"
              % (name, len(clauses), len(queries)))
        continue
    if len(expected) != len(queries):
        print("FAIL %-8s %d expected answer lines for %d queries"
              % (name, len(expected), len(queries)))
        fails += 1
        continue
    ran += 1
    lines = [assert_goal(c) for c in clauses] + queries + ["halt.", "halt."]
    try:
        s = Session(lines, files=FILES)
        s.run(limit=400000000)      # a case that collects runs long
    except Exception as exc:                       # noqa: BLE001 -- a failing case must
        print("FAIL %-8s %s" % (name, exc))        # not stop the rest of the corpus
        fails += 1
        continue
    got = []
    for reply in s.replies[len(clauses):len(clauses) + len(queries)]:
        got.extend(l.rstrip() for l in reply.strip("\n").splitlines() if l.strip())
    if got == expected:
        answers += len(queries)
        print("ok   %-8s %d answers" % (name, len(queries)))
        continue
    fails += 1
    print("FAIL %-8s" % name)
    for i in range(max(len(got), len(expected))):
        g = got[i] if i < len(got) else "(no answer)"
        e = expected[i] if i < len(expected) else "(no expectation)"
        if g != e:
            print("     query %d: %s" % (i + 1, queries[i] if i < len(queries) else "?"))
            print("       expected: %s" % e)
            print("       printed:  %s" % g)

print("cases: %d run, %d answers, %d failed" % (ran, answers, fails))
sys.exit(1 if fails else 0)
