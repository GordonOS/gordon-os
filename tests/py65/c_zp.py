"""py65: the C ZP layout follows the generic fixed-ZP map.

* the runtime's fixed block (zeropage.s + fmtvars.s) is allocated from the
  manifest's fixed-ZP claims (crtZpReserved plus every library's zpReserved)
  and sits at the same addresses in every C task and shared runtime library;
* csid (sid.lib reserves $02-$0A) and cfp (fp.lib reserves $90-$C5) keep clear
  of the fixed runtime block and of the linked library's range;
* task-private ZEROPAGE is placed in a free run of the task window that avoids
  every fixed claim.

Usage: python tests/py65/c_zp.py [root]
"""
import contextlib
import importlib.util
import io
import os
import re
import sys
import tempfile
import pathlib

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

OUT = pathlib.Path(ROOT) / "tasks-out"
fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def labels(name):
    out = {}
    for line in open(OUT / (name + ".lbl"), encoding="utf-8"):
        m = re.match(r"al ([0-9A-Fa-f]+) \.(\S+)$", line)
        if m:
            n = m.group(2)
            if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", n) and not re.match(r"^L\d+$", n):
                out.setdefault(n, int(m.group(1), 16))
    return out


def header_zp(name):
    b = (OUT / (name + ".bin")).read_bytes()
    return b[8], b[9]


def in_range(syms, base, length):
    return [(n, a) for n, a in syms.items()
            if not n.startswith("__") and base <= a < base + length]


spec = importlib.util.spec_from_file_location("ccbuild", os.path.join(ROOT, "tools", "cc-build.py"))
ccbuild = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ccbuild)

layout = ccbuild.fixed_zp_layout()
crt_base, crt_len = layout["CRT"][0]
check("the manifest's fixed-ZP layout allocates the C runtime block once",
      len(layout.get("CRT", [])) == 1 and crt_len == 67,
      repr(layout.get("CRT")))
check("the current fixed claims put the runtime at $0B-$4D",
      (crt_base, crt_len) == (0x0B, 0x43) and
      layout.get("LIB_SID") == [(0x02, 9)] and layout.get("LIB_FP") == [(0x90, 54)],
      "%s CRT=%r SID=%r FP=%r" % (hex(crt_base), layout.get("CRT"),
                                  layout.get("LIB_SID"), layout.get("LIB_FP")))


def fixed_layout_checks(name, sid=False, fp=False):
    syms = labels(name)
    zb, zl = header_zp(name)
    check("%s: CRT_ZP is the globally allocated fixed block" % name,
          syms.get("__CRTZP_START__") == crt_base and
          syms.get("__CRTZP_SIZE__") == crt_len,
          "start=%s size=%s" % (syms.get("__CRTZP_START__"), syms.get("__CRTZP_SIZE__")))
    check("%s: sp and regbank are at their fixed CRT_ZP addresses" % name,
          syms.get("sp") == crt_base and
          syms.get("regbank") == crt_base + 20 and
          syms.get("regbank", 0) + 16 == crt_base + 36,
          "sp=%s regbank=%s" % (syms.get("sp"), syms.get("regbank")))
    check("%s: the formatter state is fixed after the runtime layout" % name,
          syms.get("pfY") == crt_base + 36 and
          syms.get("pfTotal") == crt_base + crt_len - 1,
          "pfY=%s pfTotal=%s" % (syms.get("pfY"), syms.get("pfTotal")))
    check("%s: the task window covers the fixed runtime block" % name,
          zb <= crt_base and crt_base + crt_len <= zb + zl and
          syms.get("pfTotal", 0) < zb + zl,
          "window=%02X/%02X CRT=%02X-%02X" % (zb, zl, crt_base, crt_base + crt_len - 1))
    if sid:
        check("%s: no C symbol lies in sid.lib's $02-$0A" % name,
              in_range(syms, 0x02, 9) == [],
              repr(in_range(syms, 0x02, 9)))
    if fp:
        check("%s: no C symbol lies in fp.lib's $90-$C5" % name,
              in_range(syms, 0x90, 54) == [],
              repr(in_range(syms, 0x90, 54)))


# --- csid links sid.lib ($02-$0A) --------------------------------------------
fixed_layout_checks("csid", sid=True)

# --- cfp links fp.lib ($90-$C5) and has 2 bytes of private fpstr ZP ----------
fixed_layout_checks("cfp", fp=True)

# --- hello links no ZP-reserving library -------------------------------------
fixed_layout_checks("hello")

# --- a no-printf C task linking sid.lib uses the same fixed runtime block -----
probe_name = "zp_noprintf"
probe_c = """#include <gordonos.h>
int main (void)
{
    gos_sid_play cfg;
    cfg.ptr = 0;
    cfg.delay = 1;
    cfg.repeats = 1;
    cfg.transpose_oct = 0;
    cfg.transpose_semi = 0;
    cfg.skip = 0;
    cfg.chip = 0;
    cfg.mode = 0;
    return (int)kSidPlay (&cfg);
}
"""
probe_bin = OUT / (probe_name + ".bin")
probe_lbl = OUT / (probe_name + ".lbl")
try:
    with tempfile.TemporaryDirectory(prefix="c_zp_") as td:
        src = pathlib.Path(td) / "zp_noprintf.c"
        src.write_text(probe_c, encoding="ascii")
        task = {
            "name": probe_name,
            "source": str(src),
            "origin": "$5000",
            "kind": "com",
            "dataSize": 128,
            "zpBase": "$02",
            "zpLen": "$50",
        }
        with contextlib.redirect_stdout(io.StringIO()):
            ccbuild.build_one(task, ccbuild.find_cc65(None), keep=False, verbose=False)
    syms = labels(probe_name)
    zb, zl = header_zp(probe_name)
    check("no-printf sid task: fixed runtime ZP is clear of sid's $02-$0A",
          syms.get("sp") == crt_base and syms.get("__CRTZP_START__") == crt_base and
          in_range(syms, 0x02, 9) == [] and
          zb == 0x02 and zb + zl >= crt_base + crt_len,
          "sp=%s window=%02X/%02X in-range=%s"
          % (syms.get("sp"), zb, zl, in_range(syms, 0x02, 9)))
finally:
    for p in (probe_bin, probe_lbl):
        if p.exists():
            p.unlink()

print("FAILS:", fails)
sys.exit(1 if fails else 0)
