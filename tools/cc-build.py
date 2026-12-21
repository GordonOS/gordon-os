#!/usr/bin/env python3
"""cc-build.py -- build a C task into a relocatable GordonOS task binary.

A C task is an ordinary task binary: the same 256-byte header, the same code
body at file offset 256, the same high-byte fixup table after it. Nothing of
the loader, the ABI or the syscalls changes.

The fixups are derived the way the assembly pipeline derives them, by diffing
links -- which is why the compiler needs no relocatable format of its own:

  1. compile the task's .c files and the runtime (src/clib/) with cl65's
     `none` target,
  2. link three times with ld65 and the generated config, at origin + 256
     (where the body runs), + $100 and + $200,
  3. trim each image to the map's highest segment end (ld65's `fill = yes`
     writes the whole MEMORY area, 40,960 B for a $A000 area),
  4. every byte that moved by +1 between the first two is a fixup; the third
     link must be +2 at exactly those and equal everywhere else,
  5. the libraries the program calls come from the map's imports -- the
     bindings are absolute symbols, so a referenced one is a call -- and
     become the header's libMask,
  6. write the header, the body, the table and the $FFFF sentinel.

  usage: cc-build.py [--only NAME] [--out DIR] [--verbose] [--keep]
                     [--cc65 DIR] [--selftest]

Exit 0 on success, 1 on a build failure (a message names the offset or the
missing tool).
"""

import argparse
import json
import os
import pathlib
import re
import shutil
import struct
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "tools/tasks.json"
OUT_DIR = ROOT / "tasks-out"
WORK = ROOT / "temp/cc"
HDR_INC = ROOT / "src/kernel/task-header.inc"
JUMPS = ROOT / "src/kernel/jumptable.inc"
MAIN_ASM = ROOT / "src/main.asm"
CLIB = ROOT / "src/clib"

CLIB_SRCS = ["crt0.s", "args.s", "start.c", "errno.c", "write.s", "read.s", "charset.s",
             "conv.s", "heap.s", "fp.s", "fpstr.s", "fmtvars.s",
             "printf.s", "sprintf.s", "puts.s", "atoi.s", "gos.s"]

# the library the kernel's library call rows belong to, in id order
LIBNAMES = ["LIB_TIME", "LIB_FSWRITE", "LIB_GFX", "LIB_FP", "LIB_STRING", "LIB_SID",
            "LIB_IPC", "LIB_SPRITE", "LIB_MOUSE", "LIB_FSREAD", "LIB_JOY",
            "LIB_SCREEN", "LIB_SPRMULT", "LIB_OVERLAY"]


def read(path):
    with path.open(encoding="utf-8", newline="") as fh:
        return fh.read()


def parse_consts(path):
    out = {}
    for m in re.finditer(r"^\.const\s+([A-Z0-9_]+)\s*=\s*(\$[0-9A-Fa-f]+|\d+)", read(path), re.M):
        raw = m.group(2)
        out[m.group(1)] = int(raw[1:], 16) if raw.startswith("$") else int(raw)
    return out


def parse_jumptable():
    raw = {}
    for m in re.finditer(r"^\.const\s+(k\w+)\s*=\s*(\$[0-9A-Fa-f]+|k\w+)", read(JUMPS), re.M):
        raw[m.group(1)] = m.group(2)
    resolved = {}
    for name in raw:
        v, seen = raw[name], {name}
        while not v.startswith("$") and v in raw and v not in seen:
            seen.add(v)
            v = raw[v]
        if v.startswith("$"):
            resolved[name] = int(v[1:], 16)
    return resolved


def parse_lib_rows():
    """{address: LIB_* name} for the library call rows (libJumpLo order)."""
    text = read(MAIN_ASM)
    counts = [int(x) for x in
              re.search(r"libEntryCount:\s*\n\s*\.byte ([0-9,\s]+)", text).group(1)
              .split("//")[0].replace(",", " ").split()]
    names = re.findall(r"<(k\w+)", re.search(r"^libJumpLo:\n(.*?)^libJumpHi:", text,
                                             re.S | re.M).group(1))
    jumps = parse_jumptable()
    out = {}
    i = 0
    for lib, cnt in zip(LIBNAMES, counts):
        for _ in range(cnt):
            if names[i] in jumps:
                out[jumps[names[i]]] = lib
            i += 1
    return out


def screen_code(ch):
    """The header's name is screencode_mixed: $01-$1A are a-z."""
    if "a" <= ch <= "z":
        return ord(ch) - ord("a") + 1
    if "A" <= ch <= "Z":
        return ord(ch) - ord("A") + 0x41
    return ord(ch)


def find_cc65(explicit):
    for cand in [explicit, os.environ.get("CC65_DIR"),
                 os.environ.get("CC65_BIN")]:
        if cand:
            p = pathlib.Path(cand)
            if (p / "cl65.exe").exists() or (p / "cl65").exists():
                return p
            if (p / "bin" / "cl65.exe").exists() or (p / "bin" / "cl65").exists():
                return p / "bin"
    # .vscode/settings.json (gitignored; the sample names the key)
    try:
        s = json.loads(read(ROOT / ".vscode/settings.json"))
        d = s.get("vs64.cc65InstallDir")
        if d:
            p = pathlib.Path(d)
            if (p / "bin").exists():
                return p / "bin"
            return p
    except (OSError, ValueError):
        pass
    raise SystemExit("cc-build: cc65 not found -- install it and set "
                     "vs64.cc65InstallDir in .vscode/settings.json, or set CC65_DIR")


def exe(cc65dir, name):
    p = pathlib.Path(cc65dir) / (name + ".exe")
    return str(p if p.exists() else p.with_suffix(""))


def run(cmd, cwd=None):
    r = subprocess.run(cmd, capture_output=True, text=True, cwd=cwd)
    if r.returncode:
        sys.stderr.write(r.stdout)
        sys.stderr.write(r.stderr)
        raise SystemExit("cc-build: failed: %s" % " ".join(str(c) for c in cmd))
    return r


def linker_config(start, main_size, zp_base, zp_len):
    return "\n".join([
        "MEMORY {",
        "    ZP:   file = \"\", define = yes, start = $%04X, size = $%04X;" % (zp_base, zp_len),
        "    MAIN: file = %%O, start = $%04X, size = $%04X, fill = yes, fillval = $00;"
        % (start, main_size),
        "}",
        "SEGMENTS {",
        "    ZEROPAGE: load = ZP,   type = zp;",
        "    STARTUP:  load = MAIN, type = ro, optional = yes;",
        "    LOWCODE:  load = MAIN, type = ro, optional = yes;",
        "    ONCE:     load = MAIN, type = ro, optional = yes;",
        "    CODE:     load = MAIN, type = rw;",
        "    RODATA:   load = MAIN, type = rw;",
        "    DATA:     load = MAIN, type = rw;",
        "    BSS:      load = MAIN, type = bss, define = yes;",
        "}",
        "FEATURES {",
        "    CONDES: type    = constructor,",
        "            label   = __CONSTRUCTOR_TABLE__,",
        "            count   = __CONSTRUCTOR_COUNT__,",
        "            segment = ONCE;",
        "    CONDES: type    = destructor,",
        "            label   = __DESTRUCTOR_TABLE__,",
        "            count   = __DESTRUCTOR_COUNT__,",
        "            segment = RODATA;",
        "}",
        "",
    ])


def body_length(map_text, start):
    """The end of the highest MAIN segment -- ld65 wrote the whole memory area."""
    seg = re.search(r"Segment list:\n-+\nName\s+Start\s+End\s+Size.*?\n-+\n(.*?)\n\n",
                    map_text, re.S).group(1)
    ends = [int(l.split()[2], 16) for l in seg.splitlines()
            if l.strip() and int(l.split()[1], 16) >= start]
    if not ends:
        raise SystemExit("cc-build: no segment was placed at $%04X" % start)
    return max(ends) - start + 1


#  Runtime modules that are assembly adapters for a library call. They are
#  pulled from the archive only when the program calls their C wrapper, so
#  their direct library import belongs to the program's libMask.
LIB_ADAPTER_OBJS = {"fp_s.o"}


def referenced_libs(map_text, task_objs, addr_libs, jumps):
    """The libraries whose call rows the task's own code refers to.

    The map's imports list names each symbol and the modules that import it,
    so a symbol imported by one of the task's own objects is a call the
    program makes. Other runtime modules are excluded: they are linked whole,
    and a shim's reference is not a call by this program. A library adapter
    module is the exception: it is only linked when its wrapper is called.
    """
    m = re.search(r"^Imports list:\n-+\n(.*?)(?:\n\n|\Z)", map_text, re.S | re.M)
    if not m:
        return set()
    libs = set()
    cur = None
    for line in m.group(1).splitlines():
        if line and not line[0].isspace():
            cur = line.split(" (")[0].strip()
        elif cur:
            imp = os.path.basename(line.split()[0].replace("\\", "/"))
            if imp in task_objs or imp.startswith("shim_") or imp in LIB_ADAPTER_OBJS:
                name = cur[1:] if cur.startswith("_") else cur
                if name.startswith("gos_"):        # the shim's own reference
                    name = name[4:]
                addr = jumps.get(name)
                if addr is not None and addr in addr_libs:
                    libs.add(addr_libs[addr])
    return libs


def split_shims(path, work):
    """One assembly file per shim: the archive then pulls only the shims the
    program calls, and the linker map names each one, which is how the libraries
    a C task needs are derived. Every chunk starts with the file's prologue (the
    imports and the ZP constants) above its first .export."""
    text = read(path).replace("\r\n", "\n")
    lines = text.splitlines(True)
    idx = [i for i, l in enumerate(lines) if l.startswith(".export ")]
    prologue = "".join(lines[:idx[0]])
    out = []
    for k, i in enumerate(idx):
        end = idx[k + 1] if k + 1 < len(idx) else len(lines)
        name = lines[i].split()[1].lstrip("_")
        p = work / ("shim_%s.s" % name)
        p.write_text(prologue + "".join(lines[i:end]), encoding="utf-8", newline="\n")
        out.append(p)
    return out


class NotRelocatable(Exception):
    pass


def derive_fixups(base, shift, check):
    """The fixup offsets of three links at origin, +$100 and +$200.

    Every byte must be either unchanged in both or +1 in the shift link and +2 in
    the check link (the high byte of an absolute address). Anything else would not
    run at another pool page, so it is refused.
    """
    if not (len(base) == len(shift) == len(check)):
        raise NotRelocatable("the three links differ in length (%d/%d/%d)"
                             % (len(base), len(shift), len(check)))
    fixups = []
    for i in range(len(base)):
        d1 = (shift[i] - base[i]) & 0xFF
        d2 = (check[i] - base[i]) & 0xFF
        if d1 == 1:
            if d2 != 2:
                raise NotRelocatable("offset %d moves by 1 but not by 2 in the "
                                     "check link -- not relocatable" % i)
            fixups.append(i)
        elif d1 != 0 or d2 != 0:
            raise NotRelocatable("offset %d is not position independent "
                                 "(base %02X, +1 page %02X, +2 pages %02X)"
                                 % (i, base[i], shift[i], check[i]))
    return fixups


def build_one(t, cc65, keep, verbose):
    name = t["name"]
    origin = int(str(t["origin"]).replace("$", ""), 16)
    start = origin + 256
    data_size = int(t.get("dataSize", 255))
    zp_base = int(str(t.get("zpBase", "$02")).replace("$", ""), 16)
    zp_len = int(str(t.get("zpLen", "$20")).replace("$", ""), 16)
    out_name = t.get("out") or (name + ".bin")
    is_com = t.get("kind", "") == "com"

    work = WORK / name
    if work.exists():
        shutil.rmtree(work)
    work.mkdir(parents=True)

    consts = parse_consts(HDR_INC)
    jumps = parse_jumptable()
    addr_libs = parse_lib_rows()

    # --- compile -----------------------------------------------------------
    cc65_lib = pathlib.Path(cc65).parent / "lib" / "none.lib"
    if not cc65_lib.exists():
        cc65_lib = pathlib.Path(cc65) / "lib" / "none.lib"
    if not cc65_lib.exists():
        raise SystemExit("cc-build: none.lib not found beside %s" % cc65)

    inc = ["-I", str(CLIB), "-I", str(CLIB / "include")]
    defs = ["-D", "GOS_COM=1"] if is_com else []
    objs = []
    clib_objs = []
    task_objs = []

    srcs = [pathlib.Path(t["source"])]
    if isinstance(t.get("extraSources"), list):
        srcs += [pathlib.Path(s) for s in t["extraSources"]]

    def check_c_source(src):
        #  cl65 names its intermediate assembler file <stem>.s beside the C source
        #  (at least on Unix), so a sibling .s with the same stem would be overwritten
        #  and then deleted. Never place a .c and a .s with the same stem together.
        sibling = src.with_suffix(".s")
        if sibling != src and sibling.exists():
            raise SystemExit("cc-build: %s shares its stem with %s; cl65 would overwrite "
                             "the hand-written file with its intermediate .s" % (src, sibling))

    for src in srcs:
        check_c_source(src)
        obj = work / (src.stem + ".o")
        run([exe(cc65, "cl65"), "-t", "none", "-c", "-o", str(obj)] + inc + defs + [str(src)])
        objs.append(obj)
        task_objs.append(obj.name)

    for src in CLIB_SRCS:
        p = CLIB / src
        obj = work / (src.replace(".", "_") + ".o")
        if src == "crt0.s":
            cmd = [exe(cc65, "ca65"), "-t", "none", "-o", str(obj),
                   "-D", "GOS_DATA_SIZE=%d" % data_size]
        elif p.suffix == ".s":
            cmd = [exe(cc65, "ca65"), "-t", "none", "-o", str(obj)] + defs
        else:
            check_c_source(p)
            cmd = [exe(cc65, "cl65"), "-t", "none", "-c", "-o", str(obj)] + inc + defs
        cmd += ["-I", str(CLIB)]
        run(cmd + [str(p)])
        objs.append(obj)
        clib_objs.append(obj)

    # Every runtime module goes into one archive, so a program pays only for what it
    # reaches (a hello that reads no input should not carry read.s). ld65 scans a
    # library once, in the order given, and the runtime and none.lib import from each
    # other -- cc65's fwrite.o imports our _write, our modules import pushax and
    # subeqysp -- so the two libraries are listed twice: the second round resolves
    # what the first round's pulls imported.
    shim_objs = []
    for s in split_shims(CLIB / "shims.s", work):
        obj = work / (s.stem + ".o")
        run([exe(cc65, "ca65"), "-t", "none", "-o", str(obj), str(s)])
        shim_objs.append(obj)
        objs.append(obj)
        clib_objs.append(obj)

    clib_lib = work / "clib.lib"
    if clib_lib.exists():
        clib_lib.unlink()
    for o in clib_objs:
        if o.name != "crt0_s.o":
            run([exe(cc65, "ar65"), "a", str(clib_lib), str(o)])
    link_objs = [work / "crt0_s.o"] + [work / (pathlib.Path(s).stem + ".o") for s in srcs]
    libs_tail = [str(clib_lib), str(cc65_lib), str(clib_lib), str(cc65_lib)]

    # --- link three times ---------------------------------------------------
    cfg = work / "task.cfg"
    main_size = 0xC600 - start
    bodies, maps = {}, {}
    for tag, delta in (("base", 0), ("shift", 0x100), ("check", 0x200)):
        c = work / ("task_%s.cfg" % tag)
        c.write_text(linker_config(start + delta, main_size, zp_base, zp_len), encoding="ascii")
        out = work / ("body_%s.bin" % tag)
        mp = work / ("link_%s.map" % tag)
        cmd = [exe(cc65, "ld65"), "-C", str(c), "-m", str(mp), "-o", str(out)]
        if tag == "base":
            cmd += ["-Ln", str(work / "base.lbl")]
        run(cmd + [str(o) for o in link_objs] + libs_tail)
        maps[tag] = read(mp).replace("\r\n", "\n")
        raw = out.read_bytes()
        n = body_length(maps[tag], start + delta)
        bodies[tag] = raw[:n]
        out.unlink()

    base, shift, check = bodies["base"], bodies["shift"], bodies["check"]
    try:
        fixups = derive_fixups(base, shift, check)
    except NotRelocatable as exc:
        raise SystemExit("cc-build: %s: %s" % (name, exc))

    libs = referenced_libs(maps["base"], set(task_objs), addr_libs, jumps)
    declared = t.get("libraries")
    if isinstance(declared, list):
        want = set(declared)
        if want != libs:
            raise SystemExit("cc-build: %s: the manifest declares %s, the link calls %s"
                             % (name, sorted(want), sorted(libs)))
    libmask = 0
    for lib in libs:
        libmask |= 1 << consts[lib]
    # A .tsk gets its arguments from the loader, which copies them into the
    # instance buffer when the header asks for them (KF_TAKES_ARGS). A .com
    # reads the shell's cmdArgsBuf instead -- the shell passes it an empty args
    # field to kDynLoad, so the flag would buy nothing.
    flags = consts["KF_RELOCATABLE"]
    if not is_com and consts.get("KF_TAKES_ARGS"):
        flags |= consts["KF_TAKES_ARGS"]

    # --- the binary ---------------------------------------------------------
    code_size = len(base)
    if code_size > 0xFFFF:
        raise SystemExit("cc-build: %s: %d bytes of code is over the 64 KB a task "
                         "header can describe" % (name, code_size))
    hdr = bytearray(256)
    struct.pack_into("<H", hdr, 0, consts["HDR_MAGIC"])
    hdr[consts["HDR_FLAGS"]] = flags
    struct.pack_into("<H", hdr, consts["HDR_ORIGIN"], origin)
    struct.pack_into("<H", hdr, consts["HDR_CODE_SIZE"], code_size)
    hdr[consts["HDR_DATA_SIZE"]] = data_size
    hdr[consts["HDR_ZP_BASE"]] = zp_base
    hdr[consts["HDR_ZP_LEN"]] = zp_len
    struct.pack_into("<H", hdr, consts["HDR_LIBMASK"], libmask)
    nlen = consts["HDR_NAME_LEN"]
    hdr[nlen] = len(name)
    for i, ch in enumerate(name):
        hdr[nlen + 1 + i] = screen_code(ch)
    trailer = nlen + 1 + len(name)
    struct.pack_into("<H", hdr, trailer, len(fixups))
    struct.pack_into("<H", hdr, trailer + 2, 256 + code_size)
    if trailer + 4 > 255:
        raise SystemExit("cc-build: %s: the header does not fit the page" % name)
    hdr[consts["HDR_ABI"]] = consts["TASK_ABI"]

    blob = bytearray()
    blob += hdr
    blob += base
    for o in fixups:
        blob += struct.pack("<H", o)
    blob += struct.pack("<H", 0xFFFF)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / out_name).write_bytes(bytes(blob))
    lbl = work / "base.lbl"
    if lbl.exists():
        shutil.copyfile(str(lbl), str(OUT_DIR / (name + ".lbl")))

    if verbose or True:
        print("%-10s %5d B = %2d pages, %3d fixups, zp $%02X/%d, data %3d, libs %s"
              % (name, code_size, -(-code_size // 256), len(fixups), zp_base, zp_len,
                 data_size, ",".join(sorted(libs)) or "-"))
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


def selftest():
    """derive_fixups on a synthetic body: the valid difference and the refusals."""
    fails = 0

    def check(name, cond, detail=""):
        nonlocal fails
        print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
        if not cond:
            fails += 1

    base = bytes([0xAD, 0x00, 0x20, 0x41, 0xEA, 0x34, 0x12, 0x60])
    shift = bytearray(base)
    shift[2], shift[6] = 0x21, 0x13
    check_ = bytearray(base)
    check_[2], check_[6] = 0x22, 0x14
    check("two absolute high bytes are fixups",
          derive_fixups(base, shift, check_) == [2, 6])

    def refuses(name, b, s, c, want):
        try:
            derive_fixups(b, s, c)
        except NotRelocatable as exc:
            check(name, want in str(exc), str(exc))
        else:
            check(name, False, "not refused")

    bad = bytearray(shift)
    bad[3] = 0x42
    refuses("a byte nudged in the shift link only is refused",
            base, bad, check_, "not by 2")
    bad = bytearray(check_)
    bad[3] = 0x42
    refuses("a non-fixup byte nudged in the check link is refused",
            base, shift, bad, "not position independent")
    bad = bytearray(check_)
    bad[2] = 0x23
    refuses("a fixup moving by 1 but not 2 is refused",
            base, shift, bad, "not by 2")
    refuses("a length mismatch is refused",
            base, shift, check_[:-1], "differ in length")

    print("cc-build selftest: 5 checks, %d failed" % fails)
    return 1 if fails else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only")
    ap.add_argument("--cc65")
    ap.add_argument("--verbose", action="store_true")
    ap.add_argument("--keep", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()

    if args.selftest:
        return selftest()

    cc65 = find_cc65(args.cc65)

    manifest = json.loads(read(MANIFEST))
    tasks = [t for t in manifest["tasks"] if t.get("lang") == "c"]
    if args.only:
        tasks = [t for t in tasks if t["name"] == args.only]
    if not tasks:
        print("cc-build: no C tasks in the manifest")
        return 0

    rc = 0
    for t in tasks:
        rc |= build_one(t, cc65, args.keep, args.verbose)
    return rc


if __name__ == "__main__":
    sys.exit(main())
