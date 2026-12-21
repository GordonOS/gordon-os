#!/usr/bin/env python3
"""check-task-headers.py -- validate the built task/library headers, and report them.

The loader validates a header only when it loads it, and only as far as the load
needs. This is the build-time counterpart: it re-derives every field of every
binary in tasks-out/ straight from the bytes and checks the invariants the ABI
promises, so a header-layout change fails in the build rather than on the C64.

It exists because a layout change is a whole-tree event -- it moves fields
across the generator, the wrappers and the kernel at once -- and the failure
mode is silent: a reader that uses a stale offset loads a plausible but wrong
number.

Checks (any failure exits 1):
  * magic is HDR_MAGIC, not the byte-swapped literal
  * size == 256 + code_size + 2*fixup_count + 2
  * the trailer's fixup_offset word == 256 + code_size
  * the header page is zero from the end of the trailer to byte 254, and
    byte 255 is this build's TASK_ABI (the loader refuses any other value)
  * every fixup offset is < code_size and the table is strictly increasing
  * the table is terminated by the $FFFF sentinel
  * origin is page-aligned
  * every set of overlay files (<name>.ovl, <name>.ov1 .., writing-relocatable-tasks.md
    section 16) is well-formed: the .ovl starts with the directory -- 'O','V', a stamp,
    a count of 1-31, the window size, a file count of 1-10, then per overlay its file,
    body offset, body length, fixup-table offset and fixup count -- every further file
    starts 'O','V' + the same stamp, every body is inside its file and at most the
    window's size, every table right after its body, strictly increasing, inside its
    body and $FFFF-terminated, and each file ends where its last table does
  * an overlay set is refused on a KF_REENTRANT task (its instances share one code
    copy and so one window) and on a library (shared by every task that loads it)
  * KF_REENTRANT is refused on a C task (its mutable globals and runtime buffers
    live in the shared code image; use KF_RE_RUNNABLE or assembly)

Usage:
  python tools/check-task-headers.py            # validate + report
  python tools/check-task-headers.py --quiet    # exit code only
  python tools/check-task-headers.py --dir DIR  # validate another tree
  python tools/check-task-headers.py --selftest # prove the overlay refusals fire
"""

import argparse
import json
import pathlib
import re
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
HDR_INC = ROOT / "src/kernel/task-header.inc"
TASKS_JSON = ROOT / "tools/tasks.json"
OUT_DIR = ROOT / "tasks-out"

PAGE = 256
SENTINEL = 0xFFFF


def task_kinds(path):
    """The manifest's `kind` per output binary, so a library's overlay files can be
    refused: the header cannot tell a library from a task (both are `$01`)."""
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    items = data["tasks"] if isinstance(data, dict) and "tasks" in data else data
    kinds = {}
    for t in items:
        kinds[t.get("out") or (t["name"] + ".bin")] = t.get("kind", "")
    return kinds


def task_langs(path):
    """The manifest's `lang` per output binary (asm unless `lang` says c)."""
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    items = data["tasks"] if isinstance(data, dict) and "tasks" in data else data
    return {t.get("out") or (t["name"] + ".bin"): t.get("lang", "asm")
            for t in items}


def parse_consts(path):
    """Pull the numeric .consts out of task-header.inc, so the tool has no
    second copy of the layout: the header file stays the single source."""
    text = path.read_text(encoding="ascii")
    consts = {}
    for m in re.finditer(r"\.const\s+([A-Z0-9_]+)\s*=\s*(\$[0-9A-Fa-f]+|\d+)", text):
        raw = m.group(2)
        consts[m.group(1)] = int(raw[1:], 16) if raw.startswith("$") else int(raw)
    return consts


def screen_code(c):
    """Header names are screencode_mixed, not PETSCII or ASCII: $01-$1A are the
    lower-case letters and only $20-$3F coincide with ASCII. Decoding them as
    latin-1 yields control characters, which read as blank names."""
    if 1 <= c <= 26:
        return chr(ord("a") + c - 1)
    if 0x20 <= c <= 0x3F:
        return chr(c)
    return "?"


def selftest():
    """Prove the refusals fire, on copies of the built binaries: an unmodified
    ovltest passes, the same binary with KF_REENTRANT fails, a library beside an
    overlay set fails, and a KF_REENTRANT C task is refused."""
    import shutil
    import subprocess
    import tempfile

    c = parse_consts(HDR_INC)
    off_flags, reent = c["HDR_FLAGS"], c["KF_REENTRANT"]
    need = ("ovltest.bin", "ovltest.ovl", "ovltest.ov1", "overlaylib.bin", "hello.bin")
    missing = [n for n in need if not (OUT_DIR / n).exists()]
    if missing:
        print("selftest: %s missing from %s -- build the tasks first"
              % (", ".join(missing), OUT_DIR))
        return False

    def run(d):
        return subprocess.run([sys.executable, __file__, "--dir", str(d), "--quiet"],
                              capture_output=True, text=True)

    ok = True

    def check(name, r, want_fail, needle):
        nonlocal ok
        got = r.returncode != 0
        if got == want_fail and (want_fail and needle in r.stderr or not want_fail):
            print("ok    %s" % name)
        else:
            ok = False
            print("FAIL  %s (exit %d) %s" % (name, r.returncode, r.stderr.strip()))

    def copy(d, names):
        d.mkdir(parents=True, exist_ok=True)
        for n in names:
            shutil.copyfile(OUT_DIR / n, d / n)

    with tempfile.TemporaryDirectory() as tmp:
        tmp = pathlib.Path(tmp)

        a = tmp / "clean"
        copy(a, ("ovltest.bin", "ovltest.ovl", "ovltest.ov1"))
        check("an unmodified ovltest with overlays passes", run(a), False, "")

        b = tmp / "reentrant"
        copy(b, ("ovltest.bin", "ovltest.ovl", "ovltest.ov1"))
        data = bytearray((b / "ovltest.bin").read_bytes())
        data[off_flags] |= reent
        (b / "ovltest.bin").write_bytes(data)
        check("a KF_REENTRANT task with overlays is refused", run(b), True,
              "KF_REENTRANT")

        cdir = tmp / "c_reentrant"
        copy(cdir, ("hello.bin",))
        data = bytearray((cdir / "hello.bin").read_bytes())
        data[off_flags] |= reent
        (cdir / "hello.bin").write_bytes(data)
        check("a KF_REENTRANT C task is refused", run(cdir), True, "C task")

        d = tmp / "library"
        copy(d, ("overlaylib.bin",))
        shutil.copyfile(OUT_DIR / "ovltest.ovl", d / "overlaylib.ovl")
        shutil.copyfile(OUT_DIR / "ovltest.ov1", d / "overlaylib.ov1")
        check("a library with overlay files is refused", run(d), True, "library")
    return ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--quiet", action="store_true", help="print nothing on success")
    ap.add_argument("--dir", default=str(OUT_DIR),
                    help="directory of .bin files to validate (default: tasks-out)")
    ap.add_argument("--selftest", action="store_true",
                    help="prove the overlay refusals fire (needs a built tasks-out/)")
    args = ap.parse_args()

    if args.selftest:
        return 0 if selftest() else 1

    c = parse_consts(HDR_INC)
    c = parse_consts(HDR_INC)
    magic = c["HDR_MAGIC"]
    abi, abi_at = c["TASK_ABI"], c["HDR_ABI"]
    off_flags = c["HDR_FLAGS"]
    off_origin = c["HDR_ORIGIN"]
    off_code = c["HDR_CODE_SIZE"]
    off_data = c["HDR_DATA_SIZE"]
    off_zpb = c["HDR_ZP_BASE"]
    off_zpl = c["HDR_ZP_LEN"]
    off_libmask = c["HDR_LIBMASK"]
    off_namelen = c["HDR_NAME_LEN"]
    name_start = off_namelen + 1
    KF = {v: k[3:] for k, v in c.items() if k.startswith("KF_")}
    LIB = {v: k[4:] for k, v in c.items() if k.startswith("LIB_") and v < 16}

    bins = sorted(pathlib.Path(args.dir).glob("*.bin"))
    if not bins:
        print(f"no binaries in {args.dir} -- build the tasks first", file=sys.stderr)
        return 1
    kinds = task_kinds(TASKS_JSON)
    langs = task_langs(TASKS_JSON)

    problems = []
    rows = []
    for path in bins:
        b = path.read_bytes()
        if len(b) < PAGE:
            problems.append(f"{path.name}: only {len(b)} bytes, shorter than a header page")
            continue

        got_magic = struct.unpack_from("<H", b, 0)[0]
        flags = b[off_flags]
        origin = struct.unpack_from("<H", b, off_origin)[0]
        code = struct.unpack_from("<H", b, off_code)[0]
        data = b[off_data]
        zpb, zpl = b[off_zpb], b[off_zpl]
        libmask = struct.unpack_from("<H", b, off_libmask)[0]
        namelen = b[off_namelen]

        def bad(msg):
            problems.append(f"{path.name}: {msg}")

        if got_magic != magic:
            bad(f"magic is ${got_magic:04X}, expected ${magic:04X} "
                f"(a literal .word ${magic:04X} emits the bytes swapped)")
            continue

        name = "".join(screen_code(c_) for c_ in b[name_start:name_start + namelen])
        trailer = name_start + namelen
        fixcount = struct.unpack_from("<H", b, trailer)[0]
        fixoff = struct.unpack_from("<H", b, trailer + 2)[0]

        if origin % PAGE:
            bad(f"origin ${origin:04X} is not page-aligned")
        if namelen == 0:
            bad("name length is 0")
        if namelen > 11:
            bad(f"name '{name}' is {namelen} chars; the ABI caps names at 11")
        if (name_start + namelen + 4) > PAGE:
            bad("name + fixup trailer does not fit the header page")
        if any(b[trailer + 4:abi_at]):
            bad("header page is not zero-padded after the fixup trailer")
        if b[abi_at] != abi:
            bad(f"byte {abi_at} is {b[abi_at]}, not TASK_ABI ({abi}): the loader would refuse it")
        if fixoff != PAGE + code:
            bad(f"fixup_offset {fixoff} != 256 + code_size ({PAGE + code})")
        base_size = PAGE + code + 2 * fixcount + 2
        if len(b) != base_size:
            bad(f"size {len(b)} != 256 + code({code}) + 2*{fixcount} + 2 ({base_size})")
            continue
        overlays = 0
        if flags & c["KF_REENTRANT"] and langs.get(path.name) == "c":
            bad("KF_REENTRANT on a C task: C globals, statics, BSS and the "
                "runtime's argv/stdio buffers live in the code image, which a "
                "reentrant task shares between instances; use rerunnable or assembly")
        ovl = path.with_suffix(".ovl")
        if ovl.exists():
            overlays, why = check_overlay_files(ovl)
            if why:
                bad(f"its overlay files: {why}")
            if flags & c["KF_REENTRANT"]:
                bad("KF_REENTRANT task has overlay files: its instances share one code copy, "
                    "so they would share the window")
            if kinds.get(path.name) == "lib":
                bad("a library has overlay files: it is shared by every task that loads it")

        table = PAGE + code
        prev = -1
        for i in range(fixcount):
            (o,) = struct.unpack_from("<H", b, table + 2 * i)
            if o >= code:
                bad(f"fixup {i} offset {o} is outside the {code}-byte code body")
                break
            if o <= prev:
                bad(f"fixup {i} offset {o} is not above the previous {prev}")
                break
            prev = o
        (sentinel,) = struct.unpack_from("<H", b, table + 2 * fixcount)
        if sentinel != SENTINEL:
            bad(f"table sentinel is ${sentinel:04X}, expected ${SENTINEL:04X}")

        rows.append(dict(name=name, file=path.name, flags=flags, origin=origin,
                         code=code, data=data, zp=(zpb, zpl), libmask=libmask,
                         fixups=fixcount, size=len(b), pages=-(-code // PAGE),
                         overlays=overlays))

    if not args.quiet:
        print(f"{'name':<10} {'file':<15} {'flags':>5} {'origin':>7} {'code':>6} "
              f"{'data':>4} {'zp':>7} {'pages':>5} {'fixups':>6} {'ovl':>3}  libMask")
        for r in sorted(rows, key=lambda r: r["name"]):
            libs = ",".join(LIB[i] for i in range(16) if r["libmask"] & (1 << i)) or "-"
            zp = f"{r['zp'][0]}/{r['zp'][1]}"
            print(f"{r['name']:<10} {r['file']:<15} ${r['flags']:>4X} ${r['origin']:>6X} "
                  f"{r['code']:>6} {r['data']:>4} {zp:>7} {r['pages']:>5} "
                  f"{r['fixups']:>6} {r['overlays'] or '-':>3}  {libs}")
        total = sum(r["pages"] for r in rows)
        print(f"\n{len(rows)} binaries, {total} code pages total")

    if problems:
        print("", file=sys.stderr)
        for p in problems:
            print(f"FAIL {p}", file=sys.stderr)
        print(f"\n{len(problems)} header problem(s)", file=sys.stderr)
        return 1

    if not args.quiet:
        print(f"headers ok: {len(rows)} binaries validated against "
              f"{HDR_INC.relative_to(ROOT).as_posix()}")
    return 0


def check_overlay_files(first):
    """Validate a task's overlay files; return (overlay count, None) or (0, why)."""
    b = first.read_bytes()
    if len(b) < 8 or b[0:2] != b"OV":
        return 0, f"{first.name} does not start with the 'O','V' directory"
    stamp, count = b[2:4], b[4]
    win = struct.unpack_from("<H", b, 5)[0]
    nfiles = b[7]
    if not 1 <= count <= 31:
        return 0, f"overlay count {count} is not 1-31"
    if not 1 <= nfiles <= 10:
        return 0, f"file count {nfiles} is not 1-10"
    files = [b]
    for f in range(1, nfiles):
        p = first.with_suffix(".ov%d" % f)
        if not p.exists():
            return 0, f"{p.name} is missing"
        d = p.read_bytes()
        if d[0:2] != b"OV" or d[2:4] != stamp:
            return 0, f"{p.name} does not start 'O','V' + the directory's stamp"
        files.append(d)
    pos = [8 + 9 * count] + [4] * (nfiles - 1)
    for k in range(count):
        f, body, length, table, fixups = struct.unpack_from("<B4H", b, 8 + 9 * k)
        if f >= nfiles:
            return 0, f"overlay {k} names file {f} of {nfiles}"
        d = files[f]
        if body != pos[f]:
            return 0, f"overlay {k}'s body is at {body} in file {f}, not {pos[f]}"
        if not 0 < length <= win:
            return 0, f"overlay {k} is {length} bytes; the window is {win}"
        if table != body + length:
            return 0, f"overlay {k}'s table is at {table}, not right after its body"
        end = table + 2 * fixups + 2
        if end > len(d):
            return 0, f"overlay {k}'s table runs past the end of file {f}"
        prev = -1
        for i in range(fixups):
            (o,) = struct.unpack_from("<H", d, table + 2 * i)
            if o >= length or o <= prev:
                return 0, f"overlay {k}'s fixup {i} ({o}) is outside its body or out of order"
            prev = o
        if struct.unpack_from("<H", d, table + 2 * fixups)[0] != SENTINEL:
            return 0, f"overlay {k}'s table is not $FFFF-terminated"
        pos[f] = end
    for f in range(nfiles):
        if pos[f] != len(files[f]):
            return 0, f"{len(files[f]) - pos[f]} bytes follow the last overlay in file {f}"
    return count, None


if __name__ == "__main__":
    sys.exit(main())
