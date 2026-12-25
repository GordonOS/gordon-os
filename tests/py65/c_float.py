"""py65 regression test for native C float/double, math.h and task-local %f.

Builds tests/py65/c_float_probe.c with the task-local float-printf option and
runs it with the real fp.lib loaded and kFpCall redirected to fpExec.
"""
import contextlib
import importlib.util
import io
import os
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


probe_bin = os.path.join(ROOT, "tasks-out", "c_float_probe.bin")
probe_lbl = os.path.join(ROOT, "tasks-out", "c_float_probe.lbl")
try:
    spec = importlib.util.spec_from_file_location(
        "ccbuild", os.path.join(ROOT, "tools", "cc-build.py"))
    ccbuild = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(ccbuild)
    task = {
        "name": "c_float_probe",
        "source": os.path.join(ROOT, "tests", "py65", "c_float_probe.c"),
        "origin": "$5000",
        "kind": "com",
        "dataSize": 192,
        "zpBase": "$02",
        "zpLen": "$C4",
        "lang": "c",
        "ccOpt": ["whole-program", "gos-stack-opt", "float-printf"],
    }
    with contextlib.redirect_stdout(io.StringIO()):
        ccbuild.build_one(task, ccbuild.find_cc65(None), keep=False, verbose=False)

    t = CTask(ROOT, "c_float_probe", page=0x60, is_com=True)
    load_fp(t)
    t.run()
    out = "".join(t.out)

    # Native float arithmetic without float-printf still pulls LIB_FP (from
    # compiler helpers) but stays small; a window that misses $90-$C5 is refused.
    min_bin = os.path.join(ROOT, "tasks-out", "c_float_min_probe.bin")
    min_task = {
        "name": "c_float_min_probe",
        "source": os.path.join(ROOT, "tests", "py65", "c_float_min_probe.c"),
        "origin": "$5000",
        "kind": "com",
        "dataSize": 128,
        "zpBase": "$02",
        "zpLen": "$C4",
        "lang": "c",
        "ccOpt": ["whole-program", "gos-stack-opt"],
    }
    with contextlib.redirect_stdout(io.StringIO()):
        ccbuild.build_one(min_task, ccbuild.find_cc65(None), keep=False, verbose=False)
    b = open(min_bin, "rb").read()
    code_size = struct.unpack_from("<H", b, 5)[0]
    libmask = struct.unpack_from("<H", b, 10)[0]
    small_ok = False
    try:
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            ccbuild.build_one(dict(min_task, zpLen="$50"), ccbuild.find_cc65(None),
                              keep=False, verbose=False)
    except SystemExit:
        small_ok = True
finally:
    for path in (probe_bin, probe_lbl,
                 os.path.join(ROOT, "tasks-out", "c_float_min_probe.bin"),
                 os.path.join(ROOT, "tasks-out", "c_float_min_probe.lbl")):
        if os.path.exists(path):
            os.remove(path)

expected = [
    "ok arith",
    "ok neg_casts",
    "ok compare_sign",
    "ok aggregates",
    "ok functions",
    "ok assign_inc",
    "ok logic_ternary",
    "ok math_basic",
    "ok math_trans",
    "ok unsigned_casts",
    "ok sprintf_f",
    "ok snprintf_f",
    "ok f_zero",
    "ok f_prec0",
    "ok f_trunc",
    "ok f_clamp",
    "ok f_space",
    "ok f_zero_flag",
    "ok f_prec_cap",
    "ok f_vararg",
    "f=1.500000 2.25 +0003.50",
    "FAILS 0",
]
lines = out.splitlines()
check("c_float probe ran every self-check", lines == expected,
      repr([l for l in lines if l not in expected] or lines[-5:]))
check("float arithmetic without float-printf pulls LIB_FP and stays small",
      (libmask & (1 << 3)) != 0 and code_size < 1500,
      "libmask=%#06x code_size=%d" % (libmask, code_size))
check("a ZP window missing LIB_FP's $90-$C5 is refused", small_ok)

print("FAILS:", fails)
sys.exit(1 if fails else 0)
