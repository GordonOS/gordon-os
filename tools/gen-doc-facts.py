#!/usr/bin/env python3
"""gen-doc-facts.py -- maintain marked generated facts in docs/*.md.

Docs contain a small number of figures that change when the kernel, libraries
or C runtime change.  Those figures are wrapped in marker comments:

  <!-- BEGIN GENERATED:key -->value<!-- END GENERATED:key -->

gen-doc-facts.py fills every marker from the same measured report used by
tool/check-budgets.py and gordon_facts.py.  -Check verifies the markers without
writing; malformed/unknown markers fail loudly.  Prose and design rationale
stay hand-written; only marked values are generated.

Run in the build/verification path after build/size-report.json exists, or let
it run tools/report-sizes.py itself when --report is omitted.
"""

import argparse
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
if str(ROOT / "tools") not in sys.path:
    sys.path.insert(0, str(ROOT / "tools"))
import gordon_facts as gf

REPORT_TOOL = ROOT / "tools" / "report-sizes.py"
MANIFEST = ROOT / "tools" / "tasks.json"
MAIN_ASM = ROOT / "src" / "main.asm"
START = r"<!-- BEGIN GENERATED:([A-Za-z0-9_.-]+) -->"
END = r"<!-- END GENERATED:([A-Za-z0-9_.-]+) -->"
MARKER_RE = re.compile(
    r"<!--\s*BEGIN GENERATED:([A-Za-z0-9_.-]+)\s*-->(.*?)"
    r"<!--\s*END GENERATED:\1\s*-->", re.S)


def comma(n):
    return format(int(n), ",")


def number_word(n):
    words = ("zero", "one", "two", "three", "four", "five", "six", "seven",
             "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen",
             "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty")
    return words[n] if 0 <= n < len(words) else str(n)


def run_report(args):
    with __import__("tempfile").TemporaryDirectory(prefix="gos-facts-") as td:
        out = pathlib.Path(td) / "report.json"
        cmd = [sys.executable, str(REPORT_TOOL), "--json", str(out)]
        if args.kernel_json:
            cmd += ["--kernel-json", str(args.kernel_json)]
        if args.pool_json:
            cmd += ["--pool-json", str(args.pool_json)]
        r = subprocess.run(cmd, cwd=str(ROOT), text=True, capture_output=True)
        if r.returncode != 0:
            detail = (r.stdout + "\n" + r.stderr).strip().splitlines()[-15:]
            raise SystemExit("gen-doc-facts: report-sizes.py failed:\n  "
                             + "\n  ".join(detail))
        return json.loads(out.read_text(encoding="utf-8"))


def count_inventory_addresses():
    total = 0
    for name in ("docs/kernel-call-inventory.md", "docs/library-call-inventory.md"):
        lines = (ROOT / name).read_text(encoding="utf-8").splitlines()
        current = ""
        for line in lines:
            m = re.match(r"^###\s+`?(k\w+)`?\s*$", line)
            if m:
                current = m.group(1)
                continue
            if line.startswith("|"):
                cells = line.split("|")
                if len(cells) >= 4 and re.search(r"`(k\w+)`", cells[1]):
                    if (re.search(r"\$[0-9A-Fa-f]{4}", cells[2])
                            or re.search(r"`(k\w+)`", cells[2])):
                        total += 1
                continue
            if current and re.search(r"\$[0-9A-Fa-f]{4}", line):
                total += 1
                current = ""
    return total


def facts_from(rep):
    k = rep["kernel"]
    lib = rep["libraries"]
    ct = rep["c_totals"]
    abi = rep["abi"]
    jumps_detail = gf.parse_jumptable(root=ROOT)
    direct = sum(1 for x in jumps_detail.values() if not x["alias"])
    aliases = len(jumps_detail) - direct
    tables = gf.lib_tables(root=ROOT)
    lib_count = len(lib)
    lib_calls = len(tables.call_rows)
    cap_m = re.search(r"^\.const\s+LIB_CALLS\s*=\s*(\d+)",
                      (ROOT / "src/main.asm").read_text(encoding="utf-8"), re.M)
    if not cap_m:
        raise SystemExit("gen-doc-facts: LIB_CALLS not found in src/main.asm")
    capacity = int(cap_m.group(1))
    calls_free = capacity - lib_calls
    lib_ids = gf.lib_ids(root=ROOT)
    shipped_ids = {n: v for n, v in lib_ids.items()
                   if n[4:].lower() in lib}
    last_id = max(shipped_ids.values())
    gos_rows = gf.gos_spec_rows(root=ROOT)
    shapes = {s: sum(1 for r in gos_rows if r["shape"] == s)
              for s in gf.SHAPES}
    libc_count = len(gf.libc_bindings(root=ROOT))
    stdio = lib["stdio"]
    stdio_id = lib_ids["LIB_STDIO"]
    stdio_mask = 1 << stdio_id
    free_runs = sorted(k.get("free_runs", []),
                       key=lambda r: (-int(r["size"]), r["range"]))
    stdio_entry_names = ", ".join("`%s`" % e for e in stdio.get("entries", []))

    pool_rows = ["| Library | Code | Pool pages | Headroom |",
                 "|---|---:|---:|---:|"]
    for lib_name in abi["lib_names"]:
        key = lib_name[4:].lower()
        x = lib.get(key)
        if x is None:
            continue
        pool_rows.append("| `%s.lib` | %s B | %d | %d B |"
                         % (key, comma(x["code_bytes"]), x["code_pages"],
                            x["code_headroom_bytes"]))

    facts = {
        "kernel.free_bytes": str(k["free_bytes"]),
        "kernel.asserts": str(k.get("asserts_made")),
        "kernel.pockets": str(k["pockets"]),
        "kernel.free_summary": "%s bytes across %s pockets"
                               % (k["free_bytes"], k["pockets"]),
        "kernel.free_space_summary": "%s B across %s pockets"
                                     % (k["free_bytes"], k["pockets"]),
        "kernel.free_b_summary": "%sB across %s pockets"
                                 % (k["free_bytes"], k["pockets"]),
        "kernel.free_total_phrase": "**%sB free in total** across **%s pockets**"
                                    % (k["free_bytes"], k["pockets"]),
        "kernel.largest_size": str(free_runs[0]["size"]) if free_runs else "0",
        "kernel.largest_range": ("$" + free_runs[0]["range"].replace("-", "-$")
                                 if len(free_runs) and "-" in free_runs[0]["range"]
                                 else ""),
        "lib.count": str(lib_count),
        "lib.count_word": number_word(lib_count),
        "lib.call_entries": str(lib_calls),
        "lib.calls_capacity": str(capacity),
        "lib.calls_used": str(lib_calls),
        "lib.calls_free": str(calls_free),
        "lib.calls_used_range": ("0-%d" % (lib_calls - 1)) if lib_calls else "none",
        "lib.calls_free_range": ("%d-%d" % (lib_calls, capacity - 1))
                                if calls_free > 0 else "none",
        "lib.jump_rows_used": str(lib_calls),
        "lib.jump_rows_free": str(calls_free),
        "lib.max_ids": str(abi.get("max_libs")),
        "lib.ids_used": str(len(shipped_ids)),
        "lib.ids_last": str(last_id),
        "lib.ids_range": "0-%d" % last_id,
        "published.entries": str(direct),
        "published.resident": str(direct - lib_calls),
        "published.library": str(lib_calls),
        "jump.entries": str(direct),
        "jump.aliases": str(aliases),
        "jump.total": str(len(jumps_detail)),
        "documented.addresses": str(count_inventory_addresses()),
        "gos.entries": str(len(gos_rows)),
        "gos.alias": str(shapes["alias"]),
        "gos.shim": str(shapes["shim"]),
        "gos.unbound": str(shapes["unbound"]),
        "libc.bindings": str(libc_count),
        "stdio.code_bytes": comma(stdio["code_bytes"]),
        "stdio.code_bytes_plain": str(stdio["code_bytes"]),
        "stdio.pages": str(stdio["code_pages"]),
        "stdio.headroom": str(stdio["code_headroom_bytes"]),
        "stdio.fixups": str(stdio["fixups"]),
        "stdio.entries": str(stdio["entry_count"]),
        "stdio.entries_word": number_word(int(stdio["entry_count"])),
        "stdio.summary_shared": "%s B shared (%d pool pages)"
                                % (comma(stdio["code_bytes"]), stdio["code_pages"]),
        "stdio.size_line": "%s bytes of code \u2014 %d pool pages, %d fixups"
                           % (comma(stdio["code_bytes"]), stdio["code_pages"],
                              stdio["fixups"]),
        "stdio.lib_id": str(stdio_id),
        "stdio.id_mask": "%d / `$%04X`" % (stdio_id, stdio_mask),
        "stdio.entry_names": stdio_entry_names,
        "c.task_count": str(ct["task_count"]),
        "c.task_count_word": number_word(int(ct["task_count"])),
        "c.task_count_title": number_word(int(ct["task_count"])).capitalize(),
        "c.total_bytes": comma(ct["binary_bytes"]),
        "c.total_bytes_plain": str(ct["binary_bytes"]),
        "c.code_bytes": comma(ct["code_bytes"]),
        "c.code_bytes_plain": str(ct["code_bytes"]),
        "c.fixups": comma(ct["fixups"]),
        "c.fixups_plain": str(ct["fixups"]),
        "library.pool_table": "\n" + "\n".join(pool_rows) + "\n",
    }
    tasks = gf.manifest_tasks(root=ROOT)
    tsk_count = sum(1 for t in tasks if str(t.get("fsName", "")).endswith(".tsk"))
    com_count = sum(1 for t in tasks if str(t.get("fsName", "")).endswith(".com"))
    manifest_libs = sum(1 for t in tasks if t.get("kind") == "lib")
    music_mus = len(list((ROOT / "music").glob("*.mus")))
    music_str = len(list((ROOT / "music").glob("*.str")))
    anim_chunks = len(list((ROOT / "assets" / "anim").rglob("*.anm")))
    facts["manifest.task_count"] = str(tsk_count)
    facts["manifest.command_count"] = str(com_count)
    facts["manifest.library_count"] = str(manifest_libs)
    facts["music.mus_count"] = str(music_mus)
    facts["music.mus_count_word"] = number_word(music_mus)
    facts["music.pair_count"] = str(music_str)
    facts["music.pair_count_word"] = number_word(music_str)
    facts["music.other_count_word"] = number_word(music_mus - 3)
    facts["anim.chunk_count"] = str(anim_chunks)
    for i in range(4):
        if i < len(free_runs):
            size = str(free_runs[i]["size"])
            rng = free_runs[i]["range"]
            facts["kernel.top%d_size" % i] = size
            facts["kernel.top%d_range" % i] = "$" + rng.replace("-", "-$")
        else:
            facts["kernel.top%d_size" % i] = "0"
            facts["kernel.top%d_range" % i] = ""
    top_parts = []
    for i in range(min(5, len(free_runs))):
        top_parts.append("**%s B** at `$%s`" % (free_runs[i]["size"],
                                              free_runs[i]["range"].replace("-", "-$")))
    facts["kernel.top_pockets_sentence"] = ", ".join(
        top_parts[:-1]) + " and " + top_parts[-1] if len(top_parts) > 1 else (
            top_parts[0] if top_parts else "none")
    free_rows = ["| Size | Range |", "|---:|---|"]
    for r in sorted(free_runs, key=lambda x: (-int(x["size"]), x["range"])):
        free_rows.append("| %s B | `$%s` |" % (
            r["size"], r["range"].replace("-", "-$")))
    facts["kernel.free_runs_table"] = "\n" + "\n".join(free_rows) + "\n"
    for lib_name in abi["lib_names"]:
        key = lib_name[4:].lower()
        x = lib.get(key)
        if x is None:
            continue
        facts["library.%s.code_bytes" % key] = comma(x["code_bytes"])
        facts["library.%s.pages" % key] = str(x["code_pages"])
        facts["library.%s.headroom" % key] = str(x["code_headroom_bytes"])
        facts["library.%s.fixups" % key] = str(x["fixups"])
        facts["library.%s.entries" % key] = str(x["entry_count"])
        facts["library.%s.code_pages" % key] = "%s B = %d pool pages" % (
            comma(x["code_bytes"]), x["code_pages"])
    return facts


def update_markers(path, text, facts, check):
    begins = len(re.findall(r"<!--\s*BEGIN GENERATED:", text))
    ends = len(re.findall(r"<!--\s*END GENERATED:", text))
    matches = list(MARKER_RE.finditer(text))
    if begins != ends or len(matches) != begins:
        raise SystemExit("gen-doc-facts: %s has unbalanced generated markers"
                         % path.relative_to(ROOT))
    problems = []

    def repl(m):
        key = m.group(1)
        if key not in facts:
            raise SystemExit("gen-doc-facts: %s: unknown generated fact %s"
                             % (path.relative_to(ROOT), key))
        old = m.group(2)
        new = facts[key]
        if check and old != new:
            problems.append("%s:%s: %r != %r"
                            % (path.relative_to(ROOT), key, old, new))
        return "<!-- BEGIN GENERATED:%s -->%s<!-- END GENERATED:%s -->" % (
            key, new, key)

    new_text = MARKER_RE.sub(repl, text)
    return new_text, problems


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-Check", action="store_true", help="verify without writing")
    ap.add_argument("--report", help="use this size-report JSON")
    ap.add_argument("--kernel-json", help="forward to report-sizes.py")
    ap.add_argument("--pool-json", help="forward to report-sizes.py")
    args = ap.parse_args()
    if args.report:
        p = pathlib.Path(args.report)
        if not p.is_absolute():
            p = ROOT / p
        try:
            rep = json.loads(p.read_text(encoding="utf-8"))
        except OSError as exc:
            raise SystemExit("gen-doc-facts: cannot read %s: %s" % (p, exc))
    else:
        rep = run_report(args)
    tc = rep.get("toolchain", {})
    if tc and not tc.get("canonical"):
        print("gen-doc-facts: note: this report is labelled non-canonical "
              "(not the pinned GordonOS cc65 fork v2.19-gos12 / KickAssembler 5.25)")
    facts = facts_from(rep)
    changed = []
    problems = []
    for path in sorted((ROOT / "docs").glob("*.md")):
        with open(path, encoding="utf-8", newline="") as fh:
            text = fh.read()
        if "BEGIN GENERATED:" not in text and "END GENERATED:" not in text:
            continue
        new_text, probs = update_markers(path, text, facts, args.Check)
        problems += probs
        if new_text != text:
            changed.append(path.relative_to(ROOT))
            if not args.Check:
                with open(path, "w", encoding="utf-8", newline="") as fh:
                    fh.write(new_text)
    if args.Check:
        if problems:
            for p in problems:
                print("STALE " + p)
            print("gen-doc-facts: %d stale generated fact(s)" % len(problems))
            return 1
        print("gen-doc-facts: %d generated fact definitions, all markers current"
              % len(facts))
        return 0
    if changed:
        print("gen-doc-facts: updated " + ", ".join(str(p) for p in changed))
    else:
        print("gen-doc-facts: all markers current")
    return 0


if __name__ == "__main__":
    sys.exit(main())
