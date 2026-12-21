"""py65: the C ZP layout respects linked libraries' fixed ZP ranges.

* csid (sid.lib) reserves $02-$0A; C's ZEROPAGE segment starts at $0B, and the
  task window ($02/$50) covers both the reservation and the C runtime.
* cfp (fp.lib) reserves $90-$C5; the C segment stays at $02, clear of it, and
  the task window ($02/$C4) covers the fp range.
* A C task that uses sid.lib without printf still gets its C ZP moved above
  $02-$0A (the original bug: without fmtvars occupying that range, sp was at
  $02 and sid.lib's scratch would clobber it).
* Tasks that link neither library keep the plain $02 start.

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


# --- csid: sid.lib reserves $02-$0A -------------------------------------------
zb, zl = header_zp("csid")
syms = labels("csid")
check("csid: the task window covers sid.lib's $02-$0A",
      zb == 0x02 and zb + zl >= 0x0B, "%02X/%02X" % (zb, zl))
check("csid: cc65's ZEROPAGE starts at $0B, clear of the sid reservation",
      syms.get("__ZP_START__") == 0x0B and not in_range(syms, 0x02, 9),
      "start=%s in-range=%s" % (syms.get("__ZP_START__"), in_range(syms, 0x02, 9)))
check("csid: the C stack pointer is outside the sid reservation",
      syms.get("sp", 0) >= 0x0B, hex(syms.get("sp", 0)))

# --- cfp: fp.lib reserves $90-$C5, C ZP stays at $02 ---------------------------
zb, zl = header_zp("cfp")
syms = labels("cfp")
check("cfp: the task window covers fp.lib's $90-$C5",
      zb == 0x02 and zb + zl >= 0x90 + 54, "%02X/%02X" % (zb, zl))
check("cfp: cc65's ZEROPAGE stays at $02, clear of the fp window",
      syms.get("__ZP_START__") == 0x02 and not in_range(syms, 0x90, 54),
      "start=%s in-range=%s" % (syms.get("__ZP_START__"), in_range(syms, 0x90, 54)))

# --- a task with neither library keeps the plain $02 start ---------------------
check("hello: no reserved library leaves the C ZEROPAGE at $02",
      labels("hello").get("__ZP_START__") == 0x02)
syms = labels("hello")
check("hello: the 16-byte register bank ends before the formatter ZP",
      syms.get("regbank") == 0x16 and
      syms.get("regbank", 0) + 16 <= syms.get("pfBase", 0),
      "regbank=%s pfBase=%s" % (syms.get("regbank"), syms.get("pfBase")))
zb, zl = header_zp("hello")
check("hello: the declared ZP window covers the formatter state",
      syms.get("pfTotal", 0) < zb + zl,
      "pfTotal=%s end=%s" % (syms.get("pfTotal"), zb + zl))

# --- a no-printf C task linking sid.lib must still be protected ----------------
spec = importlib.util.spec_from_file_location("ccbuild", os.path.join(ROOT, "tools", "cc-build.py"))
ccbuild = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ccbuild)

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
            "zpLen": "$40",
        }
        with contextlib.redirect_stdout(io.StringIO()):
            ccbuild.build_one(task, ccbuild.find_cc65(None), keep=False, verbose=False)
    syms = labels(probe_name)
    zb, zl = header_zp(probe_name)
    check("no-printf sid task: the C ZEROPAGE is moved above sid's $02-$0A",
          syms.get("__ZP_START__") == 0x0B and
          not in_range(syms, 0x02, 9) and syms.get("sp", 0) >= 0x0B and
          zb == 0x02 and zb + zl >= 0x0B,
          "start=%s sp=%s in-range=%s" % (syms.get("__ZP_START__"),
                                          syms.get("sp"), in_range(syms, 0x02, 9)))
finally:
    for p in (probe_bin, probe_lbl):
        if p.exists():
            p.unlink()

print("FAILS:", fails)
sys.exit(1 if fails else 0)
