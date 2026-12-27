#!/usr/bin/env python3
"""report-sizes.py -- one machine-readable size/layout/toolchain report.

This is the measurement source for the maintainability plan rather than a
replacement for the existing build gates:

  * kernel facts come from tools/verify-map.ps1 -Json (so the console map parser
    stays the single authority), or from --kernel-json when that step has just
    written one;
  * task-pool facts come from tools/check-pool-budget.ps1 -Json, or from
    --pool-json;
  * library and C-task facts are read directly from the built task/library
    binaries and tools/tasks.json using the constants in
    src/kernel/task-header.inc;
  * the ABI section records the task ABI, library ids and call-row order derived
    from the same kernel sources.

Output is deterministic JSON (no timestamp) so a baseline diff is meaningful.
Toolchain discovery is deliberately best-effort for reporting; the enforcement
step is a separate toolchain check.

Usage:
  python tools/report-sizes.py
  python tools/report-sizes.py --json build/size-report.json
  python tools/report-sizes.py --kernel-json build/layout-facts.json
  python tools/report-sizes.py --baseline tools/hardening-baseline.json
"""

import argparse
import hashlib
import json
import math
import os
import pathlib
import re
import shutil
import struct
import subprocess
import sys
import tempfile


ROOT = pathlib.Path(__file__).resolve().parent.parent
if str(ROOT / "tools") not in sys.path:
    sys.path.insert(0, str(ROOT / "tools"))
import gordon_facts as gf
TOOLS = ROOT / "tools"
OUT_DIR = ROOT / "tasks-out"
MANIFEST = TOOLS / "tasks.json"
HEADER_INC = ROOT / "src" / "kernel" / "task-header.inc"
PINNED_CC65_VERSION = "GordonOS cc65 fork v2.19-gos12 (Git d8260a3a6)"
# The pinned GordonOS cc65 fork (GordonOS/cc65GordonOS release v2.19-gos12,
# source commit 98f5495661e7fb604344c8e81a65cddc27eb87d0) keeps cc65's V2.19
# version string and pins its VERSION file to d8260a3a6, so binaries report
# "V2.19 - Git d8260a3a6".
PINNED_CC65_REPORTS = ("V2.19 - Git d8260a3a6",)
PINNED_KICKASS_VERSION = "5.25"
PINNED_KICKASS_SHA256 = "9592a39336e73a1db8b4a7749256d62d29b113b1c7f0f6c86ea43870ebd9ae1f"
KERNEL_INC = ROOT / "src" / "kernel" / "kernel.inc"
SHARED_INC = ROOT / "src" / "kernel" / "kernel-shared.inc"
JUMPS_INC = ROOT / "src" / "kernel" / "jumptable.inc"
MAIN_ASM = ROOT / "src" / "main.asm"


def read(path):
    with open(path, encoding="utf-8", newline="") as fh:
        return fh.read()


def parse_consts(*paths):
    """Named numeric .const values merged from the given assembler files."""
    out = {}
    for path in paths:
        try:
            out.update(gf.numeric_consts_file(path))
        except gf.FactsError as exc:
            raise SystemExit("report-sizes: %s" % exc)
    return out


def shell_exe():
    for name in ("pwsh", "powershell"):
        exe = shutil.which(name)
        if exe:
            return exe
    raise SystemExit("report-sizes: PowerShell (pwsh or powershell) not found")


def run_ps_json(script, extra_args=()):
    """Run one tools/*.ps1 script with -Json <temp> and return the JSON object."""
    with tempfile.TemporaryDirectory(prefix="gos-report-") as td:
        out = pathlib.Path(td) / "facts.json"
        cmd = [shell_exe(), "-NoProfile", "-File", str(TOOLS / script)]
        cmd += list(extra_args) + ["-Json", str(out)]
        r = subprocess.run(cmd, cwd=str(ROOT), text=True, capture_output=True)
        if r.returncode != 0:
            detail = (r.stdout + "\n" + r.stderr).strip().splitlines()[-20:]
            raise SystemExit("report-sizes: %s failed (exit %d):\n  %s"
                             % (script, r.returncode, "\n  ".join(detail)))
        return json.loads(out.read_text(encoding="utf-8"))


def load_json(path):
    p = pathlib.Path(path)
    if not p.is_absolute():
        p = ROOT / p
    try:
        return json.loads(p.read_text(encoding="utf-8"))
    except OSError as exc:
        raise SystemExit("report-sizes: cannot read %s: %s" % (p, exc))


def strip_jsonc_comments(text):
    """Remove // and /* */ comments outside JSON strings."""
    out = []
    i = 0
    in_string = False
    escape = False
    while i < len(text):
        c = text[i]
        if in_string:
            out.append(c)
            if escape:
                escape = False
            elif c == "\\":
                escape = True
            elif c == '"':
                in_string = False
            i += 1
        elif c == '"':
            in_string = True
            out.append(c)
            i += 1
        elif c == "/" and i + 1 < len(text) and text[i + 1] == "/":
            while i < len(text) and text[i] not in "\r\n":
                i += 1
        elif c == "/" and i + 1 < len(text) and text[i + 1] == "*":
            i += 2
            while i + 1 < len(text) and not (text[i] == "*" and text[i + 1] == "/"):
                i += 1
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def vscode_settings():
    p = ROOT / ".vscode" / "settings.json"
    if not p.exists():
        return {}
    try:
        return json.loads(strip_jsonc_comments(read(p)))
    except ValueError:
        return {}


def exe_in_dir(path, name):
    if not path:
        return None
    p = pathlib.Path(str(path))
    for cand in (p, p / "bin"):
        for suffix in ("", ".exe"):
            q = cand / (name + suffix)
            if q.is_file():
                return q
    return None


def first_version_line(exe, flag="--version"):
    try:
        r = subprocess.run([str(exe), flag], text=True, capture_output=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return None
    for line in (r.stdout + "\n" + r.stderr).splitlines():
        if line.strip():
            return line.strip()
    return None


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def toolchain_facts():
    settings = vscode_settings()
    cc65_dir = (os.environ.get("CC65_DIR") or os.environ.get("CC65_BIN")
                or settings.get("vs64.cc65InstallDir"))
    cl65 = exe_in_dir(cc65_dir, "cl65")
    if cl65 is None:
        found = shutil.which("cl65")
        cl65 = pathlib.Path(found) if found else None
    def tool_exe(name):
        exe = exe_in_dir(cc65_dir, name)
        if exe is None:
            found = shutil.which(name)
            exe = pathlib.Path(found) if found else None
        return exe

    cc65 = {
        "dir": str(cc65_dir) if cc65_dir else (str(cl65.parent) if cl65 else None),
        "cl65": str(cl65) if cl65 else None,
        "version": first_version_line(cl65) if cl65 else None,
        "ca65": first_version_line(tool_exe("ca65")) if tool_exe("ca65") else None,
        "ld65": first_version_line(tool_exe("ld65")) if tool_exe("ld65") else None,
    }
    jar = os.environ.get("KICKASS_JAR")
    if not jar and settings.get("vs64.kickInstallDir"):
        jar = str(pathlib.Path(settings["vs64.kickInstallDir"]) / "KickAss.jar")
    kick = {"path": jar or None, "present": False}
    if jar and pathlib.Path(jar).is_file():
        p = pathlib.Path(jar)
        kick.update({"present": True, "bytes": p.stat().st_size,
                     "sha256": sha256_file(p)})
    py65_version = None
    try:
        import importlib.metadata
        py65_version = importlib.metadata.version("py65")
    except Exception:
        try:
            import py65
            py65_version = getattr(py65, "__version__", None)
        except Exception:
            pass
    ps_version = None
    try:
        r = subprocess.run([shell_exe(), "-NoProfile", "-Command",
                            "$PSVersionTable.PSVersion.ToString()"],
                           text=True, capture_output=True, timeout=10)
        if r.returncode == 0:
            ps_version = r.stdout.strip() or None
    except (OSError, subprocess.TimeoutExpired):
        pass
    try:
        git_head = subprocess.run(["git", "-C", str(ROOT), "rev-parse", "HEAD"],
                                  text=True, capture_output=True, timeout=10)
        git_head = git_head.stdout.strip() if git_head.returncode == 0 else None
    except (OSError, subprocess.TimeoutExpired):
        git_head = None
    cc65_ok = all(any(tag in (cc65.get(k) or "") for tag in PINNED_CC65_REPORTS)
                  for k in ("version", "ca65", "ld65"))
    kick_ok = (kick.get("present") and
               kick.get("sha256") == PINNED_KICKASS_SHA256)
    return {
        "python": {"executable": sys.executable, "version": sys.version.split()[0],
                   "implementation": sys.implementation.name},
        "powershell": {"executable": shell_exe(), "version": ps_version},
        "cc65": cc65,
        "kickassembler": kick,
        "py65": py65_version,
        "pins": {"cc65": PINNED_CC65_VERSION,
                 "kickassembler": PINNED_KICKASS_VERSION,
                 "kickassembler_sha256": PINNED_KICKASS_SHA256},
        "canonical": bool(cc65_ok and kick_ok),
        "git_head": git_head,
    }


def parse_jumptable():
    try:
        return gf.jumptable_addresses(root=ROOT)
    except gf.FactsError as exc:
        raise SystemExit("report-sizes: %s" % exc)


def parse_lib_tables():
    jumps = parse_jumptable()
    try:
        tables = gf.lib_tables(root=ROOT)
    except gf.FactsError as exc:
        raise SystemExit("report-sizes: %s" % exc)
    rows = []
    for row in tables.call_rows:
        rows.append({
            "index": row.index,
            "entry": row.entry,
            "library": row.library,
            "address": ("$%04X" % jumps[row.entry]) if row.entry in jumps else None,
        })
    return list(tables.names), list(tables.entry_counts), rows, list(tables.eager)


def abi_facts():
    consts = parse_consts(HEADER_INC, KERNEL_INC, SHARED_INC)
    lib_ids = {}
    for name, value in consts.items():
        if name.startswith("LIB_") and name != "LIB_COUNT":
            lib_ids[name] = value
    lib_names, counts, rows, eager = parse_lib_tables()
    m = re.search(r'\.const\s+VERSION\s*=\s*"([^"]*)"', read(KERNEL_INC))
    return {
        "version": m.group(1) if m else None,
        "task_abi": consts.get("TASK_ABI"),
        "lib_count": consts.get("LIB_COUNT"),
        "max_libs": consts.get("MAX_LIBS"),
        "lib_ids": dict(sorted(lib_ids.items())),
        "lib_names": lib_names,
        "lib_entry_counts": counts,
        "lib_eager": eager,
        "lib_jump_rows": rows,
        "jumptable_entries": len(parse_jumptable()),
    }


def binary_facts(path, consts):
    raw = path.read_bytes()
    if len(raw) < 256:
        raise SystemExit("report-sizes: %s is shorter than a header page" % path)
    code_size = struct.unpack_from("<H", raw, consts["HDR_CODE_SIZE"])[0]
    nlen = raw[consts["HDR_NAME_LEN"]]
    trailer = consts["HDR_NAME_LEN"] + 1 + nlen
    if trailer + 4 > 256:
        raise SystemExit("report-sizes: %s has an invalid header trailer" % path)
    fixups = struct.unpack_from("<H", raw, trailer)[0]
    fixup_offset = struct.unpack_from("<H", raw, trailer + 2)[0]
    pages = int(math.ceil(code_size / 256.0))
    headroom = pages * 256 - code_size
    return {
        "binary_bytes": len(raw),
        "code_bytes": code_size,
        "code_pages": pages,
        "code_headroom_bytes": headroom,
        "fixups": fixups,
        "fixup_bytes": 2 * fixups,
        "fixup_offset": fixup_offset,
        "header_bytes": 256,
        "data_size": raw[consts["HDR_DATA_SIZE"]],
        "zp_base": raw[consts["HDR_ZP_BASE"]],
        "zp_len": raw[consts["HDR_ZP_LEN"]],
        "libmask": int.from_bytes(raw[consts["HDR_LIBMASK"]:consts["HDR_LIBMASK"] + 3], "little"),
        "task_abi": raw[consts["HDR_ABI"]],
        "magic": struct.unpack_from("<H", raw, 0)[0],
        "origin": struct.unpack_from("<H", raw, consts["HDR_ORIGIN"])[0],
    }


def manifest_tasks():
    try:
        return gf.manifest_tasks(root=ROOT)
    except gf.FactsError as exc:
        raise SystemExit("report-sizes: %s" % exc)


def report():
    consts = parse_consts(HEADER_INC, KERNEL_INC, SHARED_INC)
    kernel = load_json(args.kernel_json) if args.kernel_json else run_ps_json("verify-map.ps1")
    pool = load_json(args.pool_json) if args.pool_json else run_ps_json("check-pool-budget.ps1")
    pool_by_task = {row["task"]: row for row in pool.get("rows", [])}
    tasks = manifest_tasks()
    libraries = {}
    c_tasks = {}
    all_libs = [t for t in tasks if t.get("kind") == "lib"]
    all_c = [t for t in tasks if t.get("lang") == "c" and t.get("kind") != "lib"]
    abi = abi_facts()
    for t in sorted(all_libs, key=lambda x: x["name"]):
        name = t["name"]
        out = OUT_DIR / (t.get("out") or (name + ".bin"))
        if not out.exists():
            raise SystemExit("report-sizes: %s is missing -- run tools/build-tasks.ps1" % out)
        facts = binary_facts(out, consts)
        fs_name = t.get("fsName") or (name + ".lib")
        lib_key = fs_name.split(".")[0]
        lib_id = "LIB_" + lib_key.upper()
        entries = t.get("entries")
        if not isinstance(entries, list) or not entries:
            entries = [r["entry"] for r in abi["lib_jump_rows"]
                       if r["library"] == lib_id]
        facts.update({
            "name": name,
            "fs_name": fs_name,
            "library": lib_key,
            "entries": list(entries),
            "entry_count": len(entries),
        })
        libraries[lib_key] = facts
    for t in sorted(all_c, key=lambda x: x["name"]):
        name = t["name"]
        out = OUT_DIR / (t.get("out") or (name + ".bin"))
        if not out.exists():
            raise SystemExit("report-sizes: %s is missing -- run tools/build-tasks.ps1" % out)
        facts = binary_facts(out, consts)
        facts.update({"name": name, "kind": t.get("kind"), "fs_name": t.get("fsName")})
        p = pool_by_task.get(name)
        if p:
            facts.update({"live_pages": p["pages"], "pool_margin": p["margin"],
                          "pool_parts": p["parts"]})
        c_tasks[name] = facts
    totals = {
        "task_count": len(c_tasks),
        "library_count": len(libraries),
        "binary_bytes": sum(x["binary_bytes"] for x in c_tasks.values()),
        "code_bytes": sum(x["code_bytes"] for x in c_tasks.values()),
        "fixups": sum(x["fixups"] for x in c_tasks.values()),
        "fixup_bytes": sum(x["fixup_bytes"] for x in c_tasks.values()),
        "header_bytes": sum(x["header_bytes"] for x in c_tasks.values()),
    }
    return {
        "schema": 1,
        "abi": abi,
        "kernel": {
            "asserts_made": kernel.get("asserts_made"),
            "asserts_failed": kernel.get("asserts_failed"),
            "free_bytes": kernel.get("free_bytes"),
            "pockets": kernel.get("pockets"),
            "free_runs": kernel.get("free_runs", []),
            "ok": kernel.get("ok"),
        },
        "libraries": libraries,
        "c_tasks": c_tasks,
        "c_totals": totals,
        "pool": {
            "pool_pages": pool.get("pool_pages"),
            "pool_bytes": pool.get("pool_bytes"),
            "page_bytes": pool.get("page_bytes"),
            "ok": pool.get("ok"),
            "rows": pool.get("rows", []),
        },
        "toolchain": toolchain_facts(),
    }


def baseline_from(rep):
    """The stable, deliberately-reviewable part of a report."""
    libs = {}
    for name, x in rep["libraries"].items():
        libs[name] = {
            "code_bytes": x["code_bytes"],
            "code_pages": x["code_pages"],
            "code_headroom_bytes": x["code_headroom_bytes"],
            "fixups": x["fixups"],
            "entry_count": x["entry_count"],
            "entries": x["entries"],
        }
    c = {}
    for name, x in rep["c_tasks"].items():
        c[name] = {
            "binary_bytes": x["binary_bytes"],
            "code_bytes": x["code_bytes"],
            "code_pages": x["code_pages"],
            "fixups": x["fixups"],
            "live_pages": x.get("live_pages"),
        }
    abi = dict(rep["abi"])
    abi.pop("version", None)       # release string is not a size/ABI ratchet
    return {
        "schema": 1,
        "description": "Size/layout/ABI ratchet baseline; regenerate deliberately with "
                       "tools/report-sizes.py --baseline tools/hardening-baseline.json",
        "abi": abi,
        "kernel": {
            "free_bytes": rep["kernel"]["free_bytes"],
            "pockets": rep["kernel"]["pockets"],
            "largest_pocket_bytes": (rep["kernel"]["free_runs"][0]["size"]
                                     if rep["kernel"]["free_runs"] else 0),
        },
        "libraries": dict(sorted(libs.items())),
        "c_tasks": dict(sorted(c.items())),
        "c_totals": {"task_count": rep["c_totals"]["task_count"],
                     "binary_bytes": rep["c_totals"]["binary_bytes"],
                     "code_bytes": rep["c_totals"]["code_bytes"],
                     "fixups": rep["c_totals"]["fixups"]},
        "pool": {"pool_pages": rep["pool"]["pool_pages"],
                 "pool_bytes": rep["pool"]["pool_bytes"],
                 "page_bytes": rep["pool"]["page_bytes"]},
    }


def print_deltas(base, rep, label):
    lines = []
    bk, rk = base.get("kernel", {}), rep.get("kernel", {})
    for key in ("free_bytes", "pockets"):
        a, b = bk.get(key), rk.get(key)
        if a != b:
            lines.append("kernel %s: %s -> %s" % (key, a, b))
    for name in sorted(set(base.get("libraries", {})) | set(rep.get("libraries", {}))):
        bl = base.get("libraries", {}).get(name, {})
        rl = rep.get("libraries", {}).get(name, {})
        for key in ("code_bytes", "code_pages", "code_headroom_bytes", "fixups",
                    "entry_count"):
            a, b = bl.get(key), rl.get(key)
            if a != b:
                lines.append("library %s %s: %s -> %s" % (name, key, a, b))
    for name in sorted(set(base.get("c_tasks", {})) | set(rep.get("c_tasks", {}))):
        bt = base.get("c_tasks", {}).get(name, {})
        rt = rep.get("c_tasks", {}).get(name, {})
        for key in ("binary_bytes", "code_bytes", "code_pages", "fixups", "live_pages"):
            a, b = bt.get(key), rt.get(key)
            if a != b:
                lines.append("task %s %s: %s -> %s" % (name, key, a, b))
    print("delta vs %s:" % label)
    if not lines:
        print("  no size/layout changes")
    else:
        for line in lines:
            print("  " + line)


def print_summary(rep):
    k = rep["kernel"]
    print("kernel: %s bytes free across %s pockets; asserts %s/%s failed"
          % (k["free_bytes"], k["pockets"], k["asserts_failed"], k["asserts_made"]))
    print("libraries (%d):" % len(rep["libraries"]))
    for name, x in rep["libraries"].items():
        print("  %-10s %5d B  %2d pages  headroom %3d  %3d fixups  %d entries"
              % (name, x["code_bytes"], x["code_pages"], x["code_headroom_bytes"],
                 x["fixups"], x["entry_count"]))
    t = rep["c_totals"]
    tc = rep.get("toolchain", {})
    pinned = tc.get("pins", {})
    status = ("canonical" if tc.get("canonical") else "NON-CANONICAL")
    print("toolchain: %s -- cc65 %s (pinned %s), KickAssembler %s"
          % (status, (tc.get("cc65") or {}).get("version") or "missing",
             pinned.get("cc65"), pinned.get("kickassembler")))
    print("C tasks (%d): %s B total, %s code, %s fixups"
          % (t["task_count"], t["binary_bytes"], t["code_bytes"], t["fixups"]))
    for name, x in sorted(rep["c_tasks"].items(),
                          key=lambda kv: (-kv[1]["binary_bytes"], kv[0])):
        live = x.get("live_pages")
        print("  %-10s %5d B  %2d code pages  %3d fixups  live %s"
              % (name, x["binary_bytes"], x["code_pages"], x["fixups"],
                 ("%d pages" % live) if live is not None else "-"))


def main():
    global args
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--json", help="write the full report JSON to this path")
    ap.add_argument("--baseline", help="write the ratchet baseline JSON to this path")
    ap.add_argument("--kernel-json", help="use this verify-map.ps1 -Json file")
    ap.add_argument("--pool-json", help="use this check-pool-budget.ps1 -Json file")
    ap.add_argument("--compare", help="print a delta against this baseline JSON")
    args = ap.parse_args()
    rep = report()
    if args.json:
        p = pathlib.Path(args.json)
        if not p.is_absolute():
            p = ROOT / p
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps(rep, indent=2) + "\n", encoding="utf-8")
    if args.baseline:
        p = pathlib.Path(args.baseline)
        if not p.is_absolute():
            p = ROOT / p
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(json.dumps(baseline_from(rep), indent=2, sort_keys=True) + "\n",
                     encoding="utf-8")
    print_summary(rep)
    compare_path = args.compare
    if not compare_path:
        default_base = ROOT / "tools" / "hardening-baseline.json"
        if default_base.exists() and not args.baseline:
            compare_path = str(default_base)
    if compare_path:
        print_deltas(load_json(compare_path), rep, compare_path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
