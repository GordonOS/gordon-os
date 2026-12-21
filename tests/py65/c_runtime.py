"""py65: the hand-written C runtime surfaces.

The probe is compiled with tools/cc-build.py, run with the real fp.lib loaded,
and checks:

* puts, including an embedded newline;
* sprintf, snprintf, vsprintf and vsnprintf: flags, width, precision, %n,
  truncation, size zero, NULL buffer, EINVAL and ERANGE;
* atoi/atol: whitespace, sign, 32-bit wrap and atoi's low-word result;
* every gos_fp_* wrapper (including the error path) and gos_fp_to_str.

Usage: python tests/py65/c_runtime.py [root]
"""
import contextlib
import importlib.util
import io
import os
import pathlib
import struct
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65c import CTask  # noqa: E402
from py65prolog import jumptable  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def load_fp(t):
    blob = open(os.path.join(ROOT, "tasks-out", "fp.bin"), "rb").read()
    origin = struct.unpack_from("<H", blob, 3)[0]
    code_size = struct.unpack_from("<H", blob, 5)[0]
    nlen = blob[12]
    nfix = struct.unpack_from("<H", blob, 13 + nlen)[0]
    fixoff = struct.unpack_from("<H", blob, 15 + nlen)[0]
    base = (t.base + t.code_size + 0xFF) & ~0xFF
    delta = ((base >> 8) - ((origin >> 8) + 1)) & 0xFF
    body = bytearray(blob[256:256 + code_size])
    for i in range(nfix):
        off = struct.unpack_from("<H", blob, fixoff + 2 * i)[0]
        body[off] = (body[off] + delta) & 0xFF
    for i, byte in enumerate(body):
        t.mem[base + i] = byte
    fp_exec = t.mem[base] | (t.mem[base + 1] << 8)
    t.traps[jumptable(ROOT)["kFpCall"]] = lambda: setattr(t.mpu, "pc", fp_exec)


probe_bin = os.path.join(ROOT, "tasks-out", "c_runtime_probe.bin")
probe_lbl = os.path.join(ROOT, "tasks-out", "c_runtime_probe.lbl")
try:
    spec = importlib.util.spec_from_file_location(
        "ccbuild", os.path.join(ROOT, "tools", "cc-build.py"))
    ccbuild = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ccbuild)
    task = {
        "name": "c_runtime_probe",
        "source": os.path.join(ROOT, "tests", "py65", "c_runtime_probe.c"),
        "origin": "$5000",
        "kind": "com",
        "dataSize": 192,
        "zpBase": "$02",
        "zpLen": "$C4",
    }
    with contextlib.redirect_stdout(io.StringIO()):
        ccbuild.build_one(task, ccbuild.find_cc65(None), keep=False, verbose=False)

    t = CTask(ROOT, "c_runtime_probe", page=0x60, is_com=True)
    load_fp(t)
    t.run()
    out = "".join(t.out)
finally:
    for path in (probe_bin, probe_lbl):
        if os.path.exists(path):
            os.remove(path)

lines = out.splitlines()
check("puts writes a line and turns an embedded newline into kNewline",
      lines[:3] == ["puts-line", "puts-embed", "second"], repr(lines[:5]))

ok_lines = [l for l in lines if l.startswith("ok ")]
check("the runtime probe ran every self-check",
      len(ok_lines) == 49 and lines[-1] == "FAILS 0" and
      not any(l.startswith("FAIL ") for l in lines),
      repr([l for l in lines if l.startswith("FAIL ") or l == "FAILS 0"]))
check("printf %n is reached and reports the current count",
      "PN" in lines and "ok printf_count" in ok_lines, repr(lines[:15]))

print("FAILS:", fails)
sys.exit(1 if fails else 0)
