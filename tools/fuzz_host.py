#!/usr/bin/env python3
"""fuzz_host.py -- deterministic host-side parser fuzzing.

Mutation tests for the host parsers that inspect task binaries, overlay files,
REU filesystem directories and build manifests.  Each seeded iteration mutates
a valid fixture and asserts the parser either returns a result/refusal cleanly or
raises its documented error -- never an uncaught traceback and never unbounded
work.  This complements the py65 failure-path tests; it does not replace them.

Usage:
  python tools/fuzz_host.py                       # quick fixed-seed batch
  python tools/fuzz_host.py --iterations 500 --seed 1729
  python tools/fuzz_host.py --quick               # for gates.yml
"""

import argparse
import contextlib
import copy
import importlib.util
import io
import json
import os
import pathlib
import random
import struct
import sys
import tempfile
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOOLS = ROOT / "tools"
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))
import gordon_facts as gf  # noqa: E402
import reufs  # noqa: E402


def to_screen(text):
    return bytes(ord(c) - 0x60 if "a" <= c <= "z" else ord(c) for c in text)


def load_tool(name, file):
    spec = importlib.util.spec_from_file_location(name, TOOLS / file)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


cc_build = load_tool("fuzz_ccbuild", "cc-build.py")
task_headers = load_tool("fuzz_taskheaders", "check-task-headers.py")
HDR_INC = ROOT / "src" / "kernel" / "task-header.inc"
CONSTS = gf.numeric_consts_file(HDR_INC)


def valid_task_binary():
    code = bytes((i * 9 + 1) & 0xFF for i in range(24))
    fixups = [1, 5, 17]
    h = 256
    name = to_screen("fz")
    header = bytearray(256)
    struct.pack_into("<H", header, 0, CONSTS["HDR_MAGIC"])
    header[CONSTS["HDR_FLAGS"]] = CONSTS["KF_RELOCATABLE"]
    struct.pack_into("<H", header, CONSTS["HDR_ORIGIN"], 0x5000)
    struct.pack_into("<H", header, CONSTS["HDR_CODE_SIZE"], len(code))
    header[CONSTS["HDR_NAME_LEN"]] = len(name)
    ns = CONSTS["HDR_NAME_LEN"] + 1
    header[ns:ns + len(name)] = name
    trailer = ns + len(name)
    struct.pack_into("<H", header, trailer, len(fixups))
    struct.pack_into("<H", header, trailer + 2, h + len(code))
    header[CONSTS["HDR_ABI"]] = CONSTS["TASK_ABI"]
    table = b"".join(struct.pack("<H", o) for o in fixups) + b"\xff\xff"
    return bytes(header) + code + table


VALID_BIN = valid_task_binary()


def valid_overlay():
    body = bytes((i * 5 + 2) & 0xFF for i in range(8))
    entry_off = 8 + 9
    table_off = entry_off + len(body)
    return (b"OV" + struct.pack("<H", 0xBEEF) + bytes([1, 0]) +
            struct.pack("<H", 64) + bytes([1]) +
            struct.pack("<BHHHH", 0, entry_off, len(body), table_off, 1) +
            body + struct.pack("<H", 2) + b"\xff\xff")


def fuzz_reufs(rng, iterations):
    """Mutate a REU filesystem directory through reufs.ReuImage's real readers."""
    size = reufs.DIR_BASE + reufs.SLOT_COUNT * reufs.ENTRY_SIZE + 2048
    data = bytearray(size)
    data[reufs.DIR_BASE + 1] = reufs.SIGNATURE
    img = object.__new__(reufs.ReuImage)
    img.path = "fuzz.bin"
    img.data = data
    img.dirty = False
    failures = []
    for i in range(iterations):
        # start from a plausible directory and mutate a few bytes inside it
        base = bytearray(size)
        base[reufs.DIR_BASE + 1] = reufs.SIGNATURE
        for slot in range(1, 6):
            off = reufs.DIR_BASE + slot * reufs.ENTRY_SIZE
            base[off + reufs.E_NAME:off + reufs.E_NAME + 5] = to_screen("f%03d" % slot)
            struct.pack_into("<H", base, off + reufs.E_SIZE, 10 + slot)
            base[off + reufs.E_OFFSET:off + reufs.E_OFFSET + 3] = bytes([0, 0, 0])
        for _ in range(rng.randint(1, 6)):
            slot = rng.randrange(0, 16)
            off = reufs.DIR_BASE + slot * reufs.ENTRY_SIZE + rng.randrange(0, 32)
            base[off] = rng.randrange(256)
        img.data = base
        try:
            entries = img.entries(include_deleted=bool(i & 1))
            img.raw_entry(rng.randrange(0, reufs.SLOT_COUNT))
            img.find(rng.choice(["f001", "", "x" * 20, "f002"]))
            for e in entries[:3]:
                if 0 <= e.offset < size and e.offset + e.size <= size:
                    img.get(e.name)
        except reufs.FsError:
            pass
        except Exception as exc:  # noqa: BLE001 - this is the assertion
            failures.append("reufs iteration %d: %s: %s"
                            % (i, type(exc).__name__, exc))
            break
    # name helpers on arbitrary bytes
    for i in range(iterations):
        raw = bytes(rng.randrange(256) for _ in range(16))
        try:
            s = reufs.decode_name(raw)
            reufs.check_name(s)
            reufs.clean_name(s)
            reufs.fit_name(s)
            reufs.store_name(s)
        except reufs.FsError:
            pass
        except Exception as exc:  # noqa: BLE001
            failures.append("reufs name iteration %d: %s: %s"
                            % (i, type(exc).__name__, exc))
            break
    return failures


def fuzz_task_headers(rng, iterations):
    failures = []
    with tempfile.TemporaryDirectory(prefix="gos-fuzz-hdr-") as td:
        tmp = pathlib.Path(td)
        target = tmp / "fz.bin"
        old_argv = sys.argv
        try:
            for i in range(iterations):
                data = bytearray(VALID_BIN)
                mode = rng.randrange(4)
                if mode == 0:                       # flip random bytes
                    for _ in range(rng.randint(1, 5)):
                        data[rng.randrange(len(data))] = rng.randrange(256)
                elif mode == 1:                     # truncate/extend
                    cut = rng.randrange(0, len(data))
                    data = data[:cut]
                elif mode == 2:                     # break a named header field
                    off = rng.choice([0, 2, 3, 5, 7, 8, 9, 10, 12, 255])
                    data[off] = rng.randrange(256)
                else:                               # break trailer/table
                    off = rng.randrange(256, len(data))
                    data[off] = rng.randrange(256)
                target.write_bytes(data)
                out = io.StringIO()
                err = io.StringIO()
                sys.argv = ["check-task-headers.py", "--dir", str(tmp), "--quiet"]
                with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                    rc = task_headers.main()
                if rc not in (0, 1):
                    raise AssertionError("unexpected exit code %r" % rc)
        except Exception as exc:  # noqa: BLE001
            failures.append("task-header iteration %d: %s: %s"
                            % (i, type(exc).__name__, exc))
        finally:
            sys.argv = old_argv
    return failures


def fuzz_overlays(rng, iterations):
    failures = []
    with tempfile.TemporaryDirectory(prefix="gos-fuzz-ovl-") as td:
        tmp = pathlib.Path(td)
        p = tmp / "fz.ovl"
        try:
            for i in range(iterations):
                data = bytearray(valid_overlay())
                for _ in range(rng.randint(1, 4)):
                    data[rng.randrange(len(data))] = rng.randrange(256)
                p.write_bytes(data)
                count, why = task_headers.check_overlay_files(p)
                if not (0 <= count <= 31) or (count and why):
                    raise AssertionError("bad overlay result (%r, %r)" % (count, why))
        except Exception as exc:  # noqa: BLE001
            failures.append("overlay iteration %d: %s: %s"
                            % (i, type(exc).__name__, exc))
    return failures


def fuzz_manifest(rng, iterations):
    failures = []
    base_manifest = json.loads((ROOT / "tools" / "tasks.json").read_text(
        encoding="utf-8"))
    base_task = {
        "name": "fuzz", "kind": "com", "fsName": "fuzz.com",
        "overlays": {"size": 128, "files": [
            [{"source": "x.c", "entry": "x0"}],
            [{"source": "y.c", "entry": "y1"}]]},
    }
    try:
        for i in range(iterations):
            m = copy.deepcopy(base_manifest)
            choice = rng.randrange(5)
            if choice == 0:
                m["crtZpReserved"] = rng.choice([None, "x", [], [{}],
                                                 [{"base": "$01", "len": 1}],
                                                 [{"base": "$90", "len": 999}]])
            elif choice == 1:
                m["tasks"][rng.randrange(len(m["tasks"]))]["zpReserved"] = \
                    rng.choice([None, "x", [], [{"base": "$95", "len": 70}]])
            elif choice == 2:
                m["tasks"] = rng.choice([None, "x", []])
            elif choice == 3:
                t = copy.deepcopy(base_task)
                t["overlays"]["size"] = rng.choice([0, -1, 5000, "x", None])
                try:
                    cc_build.parse_c_overlays(t)
                except (SystemExit, ValueError, TypeError):
                    pass
                continue
            else:
                t = copy.deepcopy(base_task)
                t["overlays"]["files"] = rng.choice(
                    [[], "x", [[]], [[{}]], [{"not": "list"}]])
                try:
                    cc_build.parse_c_overlays(t)
                except (SystemExit, ValueError, TypeError):
                    pass
                continue
            try:
                cc_build.fixed_zp_layout(m)
            except (SystemExit, TypeError, ValueError):
                pass
    except Exception as exc:  # noqa: BLE001
        failures.append("manifest iteration %d: %s: %s"
                        % (i, type(exc).__name__, exc))
    return failures


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--iterations", type=int, default=64)
    ap.add_argument("--seed", type=int, default=1729)
    ap.add_argument("--quick", action="store_true",
                    help="fixed small batch for gates.yml")
    args = ap.parse_args()
    if args.quick:
        args.iterations, args.seed = 24, 1729
    if args.iterations <= 0:
        raise SystemExit("fuzz_host: --iterations must be positive")
    rng = random.Random(args.seed)
    t0 = time.time()
    failures = []
    failures += fuzz_reufs(rng, args.iterations)
    failures += fuzz_task_headers(rng, args.iterations)
    failures += fuzz_overlays(rng, args.iterations)
    failures += fuzz_manifest(rng, args.iterations)
    elapsed = time.time() - t0
    if failures:
        for f in failures:
            print("FAIL " + f)
        print("fuzz_host: %d failure(s)" % len(failures))
        return 1
    print("fuzz_host: OK -- %d iterations each (seed %d) in %.2fs"
          % (args.iterations, args.seed, elapsed))
    if elapsed > 30:
        print("fuzz_host: WARNING -- batch took %.1fs" % elapsed)
    return 0


if __name__ == "__main__":
    sys.exit(main())
