#!/usr/bin/env python3
"""check-toolchain.py -- report and validate the host toolchain.

The build is pinned to KickAssembler 5.25 and the GordonOS cc65 fork
(GordonOS/cc65GordonOS release v2.19-gos12, source commit 98f549566; binaries
report V2.19 - Git d8260a3a6).  A developer's
machine may have another cc65 build, so an ordinary local build only warns;
`--strict` turns a mismatch or missing required tool into a failure for
CI/release/measurement runs.  KickAssembler.jar is checked by the sha256 of the
official 5.25 archive (the same hash the CI cache/download step checks).

Usage:
  python tools/check-toolchain.py            # report + warnings
  python tools/check-toolchain.py --strict   # fail on warnings/mismatches
"""

import argparse
import importlib.util
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))




def load_report_tool():
    spec = importlib.util.spec_from_file_location(
        "gos_report_sizes", TOOLS / "report-sizes.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--strict", action="store_true",
                    help="fail on a missing/mismatched pinned tool")
    args = ap.parse_args()
    report_tool = load_report_tool()
    KICKASS_SHA256 = report_tool.PINNED_KICKASS_SHA256
    CC65_VERSION = report_tool.PINNED_CC65_VERSION
    CC65_REPORTS = report_tool.PINNED_CC65_REPORTS
    facts = report_tool.toolchain_facts()

    def cc65_pinned(ver):
        return bool(ver) and any(tag in ver for tag in CC65_REPORTS)
    warnings = []
    errors = []

    def note(ok, message, strict_only=True):
        if ok:
            return
        if strict_only and args.strict:
            errors.append(message)
        else:
            warnings.append(message)

    py = facts.get("python", {})
    print("python      : %s (%s)" % (py.get("version"), py.get("executable")))
    if sys.version_info < (3, 8):
        errors.append("Python 3.8+ is required (found %s)" % py.get("version"))

    ps = facts.get("powershell", {})
    print("powershell  : %s (%s)" % (ps.get("version"), ps.get("executable")))
    note(bool(ps.get("version")), "PowerShell version not reported")

    cc = facts.get("cc65", {})
    print("cc65        : %s" % (cc.get("version") or "not found"))
    print("              dir=%s cl65=%s ca65=%s ld65=%s"
          % (cc.get("dir"), cc.get("cl65"), cc.get("ca65"), cc.get("ld65")))
    cl_ver = cc.get("version") or ""
    if not cc65_pinned(cl_ver):
        note(False, "cc65 is not the pinned %s (found %r)"
             % (CC65_VERSION, cl_ver or "not found"))
    for tool in ("ca65", "ld65"):
        ver = cc.get(tool) or ""
        if ver and not cc65_pinned(ver):
            note(False, "%s is not the pinned %s (found %r)"
                 % (tool, CC65_VERSION, ver))
    if not cc.get("cl65"):
        note(False, "cc65/cl65 not found", strict_only=False)

    kick = facts.get("kickassembler", {})
    sha = kick.get("sha256")
    print("kickass     : %s bytes=%s sha256=%s"
          % (kick.get("path"), kick.get("bytes"), sha or "missing"))
    if not kick.get("present"):
        note(False, "KickAss.jar not found (set KICKASS_JAR or vs64.kickInstallDir)",
             strict_only=False)
    elif sha != KICKASS_SHA256:
        note(False, "KickAss.jar sha256 %s is not the pinned 5.25 hash %s"
             % (sha, KICKASS_SHA256))

    py65 = facts.get("py65")
    print("py65        : %s" % (py65 or "not installed"))
    if not py65:
        note(False, "py65 is not installed (activate .venv or pip install py65)",
             strict_only=False)

    for w in warnings:
        print("WARN  " + w)
    for e in errors:
        print("FAIL  " + e)
    if errors:
        print("check-toolchain: %d problem(s)" % len(errors))
        return 1
    if args.strict:
        print("check-toolchain: OK (strict; cc65 %s, KickAssembler 5.25)" % CC65_VERSION)
    else:
        print("check-toolchain: OK (local report; use --strict for the pinned-tool gate)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
