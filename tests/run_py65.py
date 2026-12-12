"""Run every py65 test in tests/py65 against the current build (build/ and tasks-out/).

    python tests/run_py65.py                 # the current build only
    python tests/run_py65.py --base DIR      # also the differential and base comparisons

DIR holds gordon-os.prg + main.sym of an earlier build (copy them from build/ before
a change). Prints one line per test and exits non-zero if any test fails.
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
PY65 = os.path.join(HERE, "py65")

args = sys.argv[1:]
base = None
if "--base" in args:
    base = args[args.index("--base") + 1]

failed = []
for name in sorted(os.listdir(PY65)):
    if not name.endswith(".py"):
        continue
    cmd = [sys.executable, os.path.join(PY65, name)]
    if name == "diff_relocated.py":
        if not base:
            print("%-24s skipped (needs --base)" % name)
            continue
        cmd += [base, ROOT]
    elif name == "sprite_slots.py":
        cmd += (["--base", base] if base else []) + [ROOT]
    else:
        cmd += [ROOT]
    r = subprocess.run(cmd, capture_output=True, text=True)
    last = (r.stdout.strip().splitlines() or ["(no output)"])[-1]
    print("%-24s %s  %s" % (name, "ok  " if r.returncode == 0 else "FAIL", last))
    if r.returncode != 0:
        failed.append(name)
        sys.stdout.write("".join("    " + l + "\n" for l in r.stdout.splitlines() if not l.startswith("ok")))
        sys.stdout.write(r.stderr)

print("%d failed" % len(failed) if failed else "all passed")
sys.exit(1 if failed else 0)
