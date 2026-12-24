#!/usr/bin/env python3
"""check-budgets.py -- ratchet gate for the measured size/layout baseline.

Reads tools/hardening-baseline.json and a current report from
tools/report-sizes.py, then refuses accidental growth of the resource envelope
without refusing legitimate, deliberate changes: updating the baseline file is
the explicit review step.

Checks:
  * ABI: TASK_ABI, library ids/names, entry counts and call-row ordering;
  * kernel: free bytes cannot fall below baseline and the pocket count cannot rise;
  * libraries: no library grows in code/pages/fixups, loses headroom, changes its
    entry list, or appears/disappears without a baseline update;
  * C tasks: per-task binary/code growth beyond --task-tolerance (default 0),
    fixup growth beyond --fixup-tolerance (default 0), page-count growth, live
    pool-page growth, and task-set changes;
  * C totals and pool geometry must not exceed the baseline.

Usage:
  python tools/check-budgets.py
  python tools/check-budgets.py --report build/size-report.json
  python tools/check-budgets.py --kernel-json build/layout-facts.json
"""

import argparse
import json
import pathlib
import subprocess
import sys
import tempfile


ROOT = pathlib.Path(__file__).resolve().parent.parent
BASELINE = ROOT / "tools" / "hardening-baseline.json"
REPORT_TOOL = ROOT / "tools" / "report-sizes.py"


def load(path):
    p = pathlib.Path(path)
    if not p.is_absolute():
        p = ROOT / p
    try:
        return json.loads(p.read_text(encoding="utf-8"))
    except OSError as exc:
        raise SystemExit("check-budgets: cannot read %s: %s" % (p, exc))
    except ValueError as exc:
        raise SystemExit("check-budgets: invalid JSON in %s: %s" % (p, exc))


def current_report(args):
    if args.report:
        return load(args.report)
    with tempfile.TemporaryDirectory(prefix="gos-budgets-") as td:
        out = pathlib.Path(td) / "report.json"
        cmd = [sys.executable, str(REPORT_TOOL), "--json", str(out)]
        if args.kernel_json:
            cmd += ["--kernel-json", str(args.kernel_json)]
        if args.pool_json:
            cmd += ["--pool-json", str(args.pool_json)]
        r = subprocess.run(cmd, cwd=str(ROOT), text=True, capture_output=True)
        if r.returncode != 0:
            detail = (r.stdout + "\n" + r.stderr).strip().splitlines()[-15:]
            raise SystemExit("check-budgets: report-sizes.py failed:\n  "
                             + "\n  ".join(detail))
        return json.loads(out.read_text(encoding="utf-8"))


def compare(base, rep, args):
    errors = []

    def bad(category, message):
        errors.append("%s: %s" % (category, message))

    # --- ABI / ordering -----------------------------------------------------
    b_abi, r_abi = base.get("abi", {}), rep.get("abi", {})
    for key in ("task_abi", "lib_count", "max_libs", "lib_ids", "lib_names",
                "lib_entry_counts", "lib_eager", "lib_jump_rows",
                "jumptable_entries"):
        if b_abi.get(key) != r_abi.get(key):
            bad("abi", "%s changed (%r -> %r)" % (key, b_abi.get(key), r_abi.get(key)))

    # --- kernel -------------------------------------------------------------
    bk, rk = base.get("kernel", {}), rep.get("kernel", {})
    if rk.get("ok") is not True or rk.get("asserts_failed") != 0:
        bad("kernel", "kernel report is not ok (asserts made %r, failed %r)"
            % (rk.get("asserts_made"), rk.get("asserts_failed")))
    if (rk.get("free_bytes") or 0) < (bk.get("free_bytes") or 0):
        bad("kernel", "free bytes fell from %s to %s"
            % (bk.get("free_bytes"), rk.get("free_bytes")))
    if (rk.get("pockets") or 0) > (bk.get("pockets") or 0):
        bad("kernel", "pocket count rose from %s to %s"
            % (bk.get("pockets"), rk.get("pockets")))

    # --- libraries ----------------------------------------------------------
    bl, rl = base.get("libraries", {}), rep.get("libraries", {})
    for name in sorted(set(bl) | set(rl)):
        if name not in rl:
            bad("library", "%s disappeared from the built libraries" % name)
            continue
        if name not in bl:
            bad("library", "%s is not in the baseline (update the baseline deliberately)" % name)
            continue
        b, r = bl[name], rl[name]
        for field in ("code_bytes", "code_pages", "fixups"):
            if (r.get(field) or 0) > (b.get(field) or 0):
                bad("library", "%s %s rose from %s to %s"
                    % (name, field, b.get(field), r.get(field)))
        if (r.get("code_headroom_bytes") or 0) < (b.get("code_headroom_bytes") or 0):
            bad("library", "%s page headroom fell from %s to %s"
                % (name, b.get("code_headroom_bytes"), r.get("code_headroom_bytes")))
        if r.get("entries") != b.get("entries"):
            bad("library", "%s entries changed (%r -> %r)"
                % (name, b.get("entries"), r.get("entries")))
        if (r.get("entry_count") or 0) != (b.get("entry_count") or 0):
            bad("library", "%s entry_count changed (%s -> %s)"
                % (name, b.get("entry_count"), r.get("entry_count")))

    # --- C tasks and totals -------------------------------------------------
    bt, rt = base.get("c_tasks", {}), rep.get("c_tasks", {})
    task_tol = args.task_tolerance
    fix_tol = args.fixup_tolerance
    for name in sorted(set(bt) | set(rt)):
        if name not in rt:
            bad("task", "%s disappeared from the C tasks" % name)
            continue
        if name not in bt:
            bad("task", "%s is not in the baseline (update the baseline deliberately)" % name)
            continue
        b, r = bt[name], rt[name]
        if (r.get("binary_bytes") or 0) > (b.get("binary_bytes") or 0) + task_tol:
            bad("task", "%s binary grew %s -> %s B (tolerance %d)"
                % (name, b.get("binary_bytes"), r.get("binary_bytes"), task_tol))
        if (r.get("code_bytes") or 0) > (b.get("code_bytes") or 0) + task_tol:
            bad("task", "%s code grew %s -> %s B (tolerance %d)"
                % (name, b.get("code_bytes"), r.get("code_bytes"), task_tol))
        if (r.get("code_pages") or 0) > (b.get("code_pages") or 0):
            bad("task", "%s code pages rose %s -> %s"
                % (name, b.get("code_pages"), r.get("code_pages")))
        if (r.get("fixups") or 0) > (b.get("fixups") or 0) + fix_tol:
            bad("task", "%s fixups rose %s -> %s (tolerance %d)"
                % (name, b.get("fixups"), r.get("fixups"), fix_tol))
        if (r.get("live_pages") or 0) > (b.get("live_pages") or 0):
            bad("task", "%s live pool pages rose %s -> %s"
                % (name, b.get("live_pages"), r.get("live_pages")))

    bt_total = base.get("c_totals", {})
    rt_total = rep.get("c_totals", {})
    if rt_total.get("task_count") != bt_total.get("task_count"):
        bad("totals", "C task count changed %s -> %s"
            % (bt_total.get("task_count"), rt_total.get("task_count")))
    count = max(1, int(bt_total.get("task_count") or 0))
    if (rt_total.get("binary_bytes") or 0) > (bt_total.get("binary_bytes") or 0) + task_tol * count:
        bad("totals", "C binary total rose %s -> %s B"
            % (bt_total.get("binary_bytes"), rt_total.get("binary_bytes")))
    if (rt_total.get("code_bytes") or 0) > (bt_total.get("code_bytes") or 0) + task_tol * count:
        bad("totals", "C code total rose %s -> %s B"
            % (bt_total.get("code_bytes"), rt_total.get("code_bytes")))
    if (rt_total.get("fixups") or 0) > (bt_total.get("fixups") or 0) + fix_tol * count:
        bad("totals", "C fixup total rose %s -> %s"
            % (bt_total.get("fixups"), rt_total.get("fixups")))

    # --- pool geometry ------------------------------------------------------
    bp, rp = base.get("pool", {}), rep.get("pool", {})
    for key in ("pool_pages", "pool_bytes", "page_bytes"):
        if bp.get(key) != rp.get(key):
            bad("pool", "%s changed %r -> %r" % (key, bp.get(key), rp.get(key)))
    if rp.get("ok") is not True:
        bad("pool", "pool-budget report is not ok")
    return errors


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--baseline", default=str(BASELINE))
    ap.add_argument("--report")
    ap.add_argument("--kernel-json", help="forward to report-sizes.py")
    ap.add_argument("--pool-json", help="forward to report-sizes.py")
    ap.add_argument("--task-tolerance", type=int, default=0,
                    help="allowed per-task binary/code growth in bytes (default 0)")
    ap.add_argument("--fixup-tolerance", type=int, default=0,
                    help="allowed per-task fixup growth (default 0)")
    args = ap.parse_args()
    base = load(args.baseline)
    rep = current_report(args)
    errors = compare(base, rep, args)
    if errors:
        for e in errors:
            print("FAIL  " + e)
        print("\ncheck-budgets: %d violation(s) against %s"
              % (len(errors), args.baseline))
        return 1
    k = rep["kernel"]
    t = rep["c_totals"]
    print("check-budgets: OK -- kernel %s B free / %s pockets, %d libraries, "
          "%d C tasks (%s B, %s fixups)"
          % (k.get("free_bytes"), k.get("pockets"), len(rep.get("libraries", {})),
             t.get("task_count"), t.get("binary_bytes"), t.get("fixups")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
