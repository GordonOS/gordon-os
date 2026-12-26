#!/usr/bin/env python3
"""measure-codegen.py -- broad size + cycle report for compiler/codegen changes.

This is the Step 12 optimizer foundation. It measures more than the csprdm
pair:

* sizes: every `lang: "c"` entry in tools/tasks.json (tasks and C libraries,
  auto-discovered, so new manifest entries are included automatically), plus
  the shared `stdio.lib` summary. Metrics: binary bytes, code bytes, code
  pages, fixups, live pool pages and the aggregate c_totals.
* cycles: every C task that can run under the py65c default kernel traps
  with a small scripted input (tasks/specials below), plus deterministic
  synthetic compiler benchmarks in tests/bench/ (int, long, calls, control,
  memory/strings/stdlib, text conversion/formatting). Tasks whose kernel traps are not implemented by
  py65c are reported as skipped with the reason; csprdm1/csprdm2 run the same
  120-frame trace as tests/py65/c_sprdem.py.

The default run rebuilds every C manifest entry with tools/cc-build.py first,
then measures sizes and cycles; --no-build skips the rebuild.

Usage:
  python tools/measure-codegen.py                    # rebuild all C tasks, compare with baseline
  python tools/measure-codegen.py --update-baseline  # deliberately rewrite it
  python tools/measure-codegen.py --sizes-only
  python tools/measure-codegen.py --cycles-only --no-build
  python tools/measure-codegen.py --baseline FILE

Exit status: 0 when the candidate is within the baseline (or on successful
--update-baseline); 1 on a new/removed C task, a size increase, a cycle
increase, or a missing/broken benchmark. New tasks must be deliberately added
with --update-baseline; the report always covers all C manifest entries.
"""
import argparse
import contextlib
import importlib.util
import io
import json
import pathlib
import struct
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
TESTS = ROOT / "tests"
BENCH_DIR = TESTS / "bench"
DEFAULT_BASELINE = TOOLS / "codegen-baseline.json"
REPORT_SIZES = TOOLS / "report-sizes.py"

if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

from py65c import CTask                     # noqa: E402
from py65prolog import to_screen            # noqa: E402


def load_cc_build():
    spec = importlib.util.spec_from_file_location("cc_build_mod", str(TOOLS / "cc-build.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def read(path):
    return pathlib.Path(path).read_text(encoding="utf-8")


# --- scenarios for existing C tasks ------------------------------------------------

QUIT = to_screen("q")[0]
SPRDEM_KEYS = [0] * 120 + [QUIT]

TASK_SCENARIOS = {
    "hello": {"is_com": True, "args": "a b"},
    "ctsk": {"is_com": False, "args": "one two"},
    "cgets": {"is_com": True,
              "keys": list(to_screen("ab")) + [0x80] + list(to_screen("c")) + [0x00, 0x81]},
    "cstring": {"is_com": True, "lines": ["hi"]},
    "csprdm1": {"is_com": False, "keys": SPRDEM_KEYS, "frame_clock": True},
    "csprdm2": {"is_com": False, "keys": SPRDEM_KEYS, "frame_clock": True},
}

BENCHMARKS = ["bench_int", "bench_long", "bench_calls", "bench_ctrl", "bench_mem",
              "bench_text"]


def c_manifest():
    m = json.loads(read(TOOLS / "tasks.json"))
    return [t for t in m["tasks"] if t.get("lang") == "c"]


def run_sizes():
    """Size metrics for every C manifest entry and stdio.lib via report-sizes."""
    with tempfile.TemporaryDirectory(prefix="gos-measure-") as td:
        out = pathlib.Path(td) / "report.json"
        cmd = [sys.executable, str(REPORT_SIZES), "--json", str(out)]
        r = subprocess.run(cmd, cwd=str(ROOT), text=True, capture_output=True)
        if r.returncode != 0:
            raise SystemExit("measure-codegen: report-sizes failed:\n%s%s"
                             % (r.stdout, r.stderr))
        rep = json.loads(out.read_text(encoding="utf-8"))
    tasks = {}
    for name, t in sorted(rep.get("c_tasks", {}).items()):
        tasks[name] = {k: t.get(k) for k in
                       ("binary_bytes", "code_bytes", "code_pages", "fixups",
                        "live_pages", "zp_base", "zp_len", "libmask", "kind")}
    stdio = rep.get("libraries", {}).get("stdio", {})
    sizes = {
        "c_tasks": tasks,
        "c_totals": rep.get("c_totals", {}),
        "stdio": {k: stdio.get(k) for k in
                  ("binary_bytes", "code_bytes", "code_pages", "fixups", "entry_count")},
    }
    return sizes, rep.get("toolchain", {}).get("cc65", {}).get("version")


@contextlib.contextmanager
def quiet():
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf), contextlib.redirect_stderr(buf):
        yield


def run_cycles(cc65_dir=None, whole_program=False, gos_stack_opt=False, gos_peephole=False):
    """Cycles for existing C tasks (auto-discovered) plus synthetic benchmarks."""
    cb = load_cc_build()
    cb.WHOLE_PROGRAM = whole_program
    cb.GOS_STACK_OPT = gos_stack_opt
    cb.GOS_PEEPHOLE = gos_peephole
    cc65 = cb.find_cc65(cc65_dir)
    manifest = c_manifest()
    tasks = {}
    skipped = {}

    for t in manifest:
        name = t["name"]
        if t.get("kind") == "lib":
            continue
        kw = TASK_SCENARIOS.get(name)
        if kw is None:
            kw = {"is_com": t.get("kind", "") == "com"}
            if t.get("kind", "") != "tsk":
                kw.setdefault("lines", ["hello", "a", "b"])
            kw.setdefault("keys", [QUIT])
        # Keep a copy: CTask may treat keys/lines as lists; it copies internally.
        try:
            run = CTask(str(ROOT), name, page=0x60, slot=1, **kw)
            limit = 30000000 if name in ("csprdm1", "csprdm2") else 5000000
            run.run(limit=limit)
            tasks[name] = {"cycles": int(run.mpu.processorCycles),
                           "calls": len(run.calls)}
        except Exception as exc:
            skipped[name] = str(exc).split("\n", 1)[0][:160]

    # Benchmarks use the same default per-task compiler options as ordinary C
    # manifest entries (minus build-only options such as float-printf).
    bench_opts = []
    for t in manifest:
        if t.get("kind") != "lib" and t.get("ccOpt"):
            bench_opts = [o for o in t["ccOpt"] if o != "float-printf"]
            break

    benchmarks = {}
    created = []
    try:
        for name in BENCHMARKS:
            src = BENCH_DIR / (name + ".c")
            if not src.exists():
                raise SystemExit("measure-codegen: missing benchmark %s" % src)
            t = {
                "name": name,
                "source": str(src),
                "kind": "com",
                "lang": "c",
                "origin": "$5000",
                "dataSize": 128,
                "zpBase": "$02",
                "zpLen": "$50",
                "ccOpt": list(bench_opts),
            }
            with quiet():
                rc = cb.build_one(t, cc65, False, False)
            if rc:
                raise SystemExit("measure-codegen: benchmark %s failed to build" % name)
            created.append(ROOT / "tasks-out" / (name + ".bin"))
            lm = ROOT / "tasks-out" / (name + ".lbl")
            if lm.exists():
                created.append(lm)
            run = CTask(str(ROOT), name, page=0x60, slot=1, is_com=True)
            run.run(limit=10000000)
            benchmarks[name] = {"cycles": int(run.mpu.processorCycles),
                                "calls": len(run.calls)}
    finally:
        for p in created:
            try:
                p.unlink()
            except OSError:
                pass
    return {"tasks": tasks, "benchmarks": benchmarks, "skipped": skipped}


def flatten_sizes(sizes):
    """(key, metric) -> value for comparison."""
    out = {}
    for name, t in sizes.get("c_tasks", {}).items():
        for k in ("binary_bytes", "code_bytes", "code_pages", "fixups", "live_pages"):
            out[("task", name, k)] = t.get(k)
    for k in ("binary_bytes", "code_bytes", "fixups", "task_count"):
        out[("c_totals", "total", k)] = sizes.get("c_totals", {}).get(k)
    for k in ("binary_bytes", "code_bytes", "code_pages", "fixups"):
        out[("stdio", "stdio", k)] = sizes.get("stdio", {}).get(k)
    return out


def flatten_cycles(cycles):
    out = {}
    for group in ("tasks", "benchmarks"):
        for name, row in cycles.get(group, {}).items():
            out[(group, name, "cycles")] = row.get("cycles")
    return out


def write_baseline(path, sizes, cycles, cc65_version):
    doc = {
        "schema": 1,
        "description": "Step 12 codegen/optimizer baseline: every C manifest entry's "
                       "size metrics, broad C task cycles and tests/bench compiler "
                       "benchmarks. Regenerate deliberately with "
                       "tools/measure-codegen.py --update-baseline.",
        "cc65_version": cc65_version,
        "sizes": sizes,
        "cycles": cycles,
    }
    pathlib.Path(path).write_text(json.dumps(doc, indent=2, sort_keys=True) + "\n",
                                  encoding="utf-8")


def print_report(sizes, cycles, base):
    print("== codegen sizes (all C manifest entries + stdio.lib) ==")
    totals = sizes.get("c_totals", {})
    print("C tasks: %s total %s B, code %s B, fixups %s"
          % (totals.get("task_count"), totals.get("binary_bytes"),
             totals.get("code_bytes"), totals.get("fixups")))
    print("stdio.lib: %s B, code %s B, %s fixups"
          % (sizes.get("stdio", {}).get("binary_bytes"),
             sizes.get("stdio", {}).get("code_bytes"),
             sizes.get("stdio", {}).get("fixups")))
    print("== cycles: existing C tasks + tests/bench ==")
    for name, row in sorted(cycles.get("tasks", {}).items()):
        print("  task   %-20s %10d cycles" % (name, row["cycles"]))
    for name, row in sorted(cycles.get("benchmarks", {}).items()):
        print("  bench  %-20s %10d cycles" % (name, row["cycles"]))
    if cycles.get("skipped"):
        print("  skipped tasks (py65c lacks a trap or a scenario; not a failure):")
        for name, reason in sorted(cycles["skipped"].items()):
            print("    %-20s %s" % (name, reason))

    problems = []
    if base is not None:
        old_sizes = flatten_sizes(base.get("sizes", {}))
        new_sizes = flatten_sizes(sizes)
        for key, val in sorted(new_sizes.items()):
            if key not in old_sizes:
                if key[0] in ("task", "stdio") and key[2] in ("binary_bytes", "code_bytes"):
                    problems.append("new size entry not in baseline: %s=%s "
                                    "(run --update-baseline deliberately)" % (key, val))
                continue
            old = old_sizes[key]
            if val is not None and old is not None and val > old:
                problems.append("size regression %s: %s -> %s"
                                % ("/".join(key), old, val))
        old_tasks = set(base.get("sizes", {}).get("c_tasks", {}))
        new_tasks = set(sizes.get("c_tasks", {}))
        for name in sorted(new_tasks - old_tasks):
            if ("task", name, "binary_bytes") not in new_sizes or \
                    ("task", name, "binary_bytes") not in old_sizes:
                if not any(p.startswith("new size entry") and ("'%s'" % name) in p
                           for p in problems):
                    problems.append("new C task not in baseline: %s "
                                    "(run --update-baseline deliberately)" % name)
        for name in sorted(old_tasks - new_tasks):
            problems.append("C task missing from build: %s" % name)

        old_cycles = flatten_cycles(base.get("cycles", {}))
        new_cycles = flatten_cycles(cycles)
        for key, val in sorted(new_cycles.items()):
            if key in old_cycles and old_cycles[key] is not None and val > old_cycles[key]:
                problems.append("cycle regression %s/%s: %s -> %s"
                                % (key[0], key[1], old_cycles[key], val))
            elif key not in old_cycles:
                problems.append("new cycle entry not in baseline: %s/%s "
                                "(run --update-baseline deliberately)" % (key[0], key[1]))
        if problems:
            print("== regressions vs baseline ==")
            for p in problems:
                print("  " + p)
        else:
            print("== no regressions vs baseline ==")
    return problems


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--baseline", default=str(DEFAULT_BASELINE))
    ap.add_argument("--update-baseline", action="store_true",
                    help="write the measured numbers as the new baseline")
    ap.add_argument("--sizes-only", action="store_true")
    ap.add_argument("--cycles-only", action="store_true")
    ap.add_argument("--cc65", help="cc65 bin directory (normally CC65_DIR/settings)")
    ap.add_argument("--no-build", action="store_true",
                    help="do not rebuild all C manifest entries with cc-build.py first")
    ap.add_argument("--whole-program", action="store_true",
                    help="build C with the fork's opt-in --whole-program mode")
    ap.add_argument("--gos-stack-opt", action="store_true",
                    help="build C with the fork's opt-in --gos-stack-opt mode")
    ap.add_argument("--gos-peephole", action="store_true",
                    help="build C with the fork's opt-in --gos-peephole mode")
    args = ap.parse_args()
    if args.sizes_only and args.cycles_only:
        ap.error("--sizes-only and --cycles-only are mutually exclusive")

    if not args.no_build:
        cmd = [sys.executable, str(TOOLS / "cc-build.py")]
        if args.whole_program:
            cmd += ["--whole-program"]
        if args.gos_stack_opt:
            cmd += ["--gos-stack-opt"]
        if args.gos_peephole:
            cmd += ["--gos-peephole"]
        if args.cc65:
            cmd += ["--cc65", args.cc65]
        r = subprocess.run(cmd, cwd=str(ROOT), text=True, capture_output=True)
        if r.returncode != 0:
            raise SystemExit("measure-codegen: C task build failed:\n%s%s"
                             % (r.stdout, r.stderr))

    base = None
    base_path = pathlib.Path(args.baseline)
    if base_path.exists():
        base = json.loads(base_path.read_text(encoding="utf-8"))
    elif not args.update_baseline:
        raise SystemExit("measure-codegen: baseline %s missing; run with "
                         "--update-baseline" % base_path)

    sizes = cycles = None
    version = None
    if not args.cycles_only:
        sizes, version = run_sizes()
    if not args.sizes_only:
        cycles = run_cycles(args.cc65, args.whole_program, args.gos_stack_opt, args.gos_peephole)

    if args.update_baseline:
        if sizes is None:
            sizes = base.get("sizes", {}) if base else {}
        if cycles is None:
            cycles = base.get("cycles", {}) if base else {}
        write_baseline(base_path, sizes, cycles, version or (base or {}).get("cc65_version"))
        print("measure-codegen: baseline updated: %s" % base_path)
        return 0

    if sizes is None:
        sizes = base.get("sizes", {})
    if cycles is None:
        cycles = base.get("cycles", {})
    problems = print_report(sizes, cycles, base)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
