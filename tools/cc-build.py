#!/usr/bin/env python3
"""cc-build.py -- build a C task into a relocatable GordonOS task binary.

A C task is an ordinary task binary: the same 256-byte header, the same code
body at file offset 256, the same high-byte fixup table after it. Nothing of
the loader, the ABI or the syscalls changes.

The fork's ld65 `gos` output format emits the whole binary in one link:

  1. compile the task's .c files and the runtime (src/clib/) with cl65's
     `gos` target and the shared CC_OPT flags,
  2. link with ld65 `-t gos` and the fork's cfg/gos.cfg (header metadata
     passed as -D symbols); the GOS output writer evaluates every expression
     at the base layout and at +$100/+$200 page shifts and writes the
     256-byte header, the body trimmed to the highest segment end, the
     high-byte fixup table and the $FFFF sentinel directly from the linker's
     relocation expressions,
  3. the libraries the program calls come from the map's imports -- the
     bindings are absolute symbols, so a referenced one is a call, and the
     C-name bindings in libc.spec resolve through their kernel entries --
     and become the header's libMask; a first provisional link settles the
     linked libraries and ZP footprint, then the final link uses the final
     ZP free run and libMask,
  4. the fixed C runtime ZP block and the ranges linked libraries declare in
     their manifest `zpReserved` entries must lie inside the task's window;
     cc65's ZEROPAGE segment is moved to the lowest free run that avoids them
     when needed,
  5. a `kind: "lib"` C library entry links its sources with the fixed CRT_ZP
     objects and a generated entry table to the library header format, with
     no writable DATA/BSS,
  6. C overlays link each overlay with cfg/gos-ovl.cfg and the same GOS
     output writer; cc-build.py extracts the body and fixup table from the
     GOS container and packs the overlay files with the stamp.

  usage: cc-build.py [--only NAME] [--out DIR] [--verbose] [--keep]
                     [--cc65 DIR] [--selftest] [--whole-program] [--gos-stack-opt]
                     [--gos-peephole]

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
if str(ROOT / "tools") not in sys.path:
    sys.path.insert(0, str(ROOT / "tools"))
import gordon_facts as gf
MANIFEST = ROOT / "tools/tasks.json"
OUT_DIR = ROOT / "tasks-out"
WORK = ROOT / "temp/cc"
HDR_INC = ROOT / "src/kernel/task-header.inc"
CLIB = ROOT / "src/clib"

# The cc65 optimisation flags every C source is compiled with -- task sources,
# the runtime and C overlays alike.  -O -Oi runs the optimizer and inlines the
# small helpers it can, -Os inlines the standard functions, and -Or enables
# register variables in the zero-page register bank.  The register bank has
# 16 bytes, which is what lets csprdm2 keep its update loop in zero page.
CC_OPT = ["-O", "-Oi", "-Os", "-Or", "--register-space", "16"]
REGISTER_SPACE = int(CC_OPT[CC_OPT.index("--register-space") + 1])
# Opt-in whole-program mode (Step 13): pass --whole-program to cc65 through
# cl65's compiler-argument escape. The default flag list above stays unchanged.
WHOLE_PROGRAM = False
GOS_STACK_OPT = False
# Opt-in Step 15 peephole/helper-result mode (fork --gos-peephole).
GOS_PEEPHOLE = False

# Per-task compiler options allowed in tools/tasks.json "ccOpt". Names map to
# cc65 --long-option flags passed through cl65 -Wc. Unknown names are refused
# so manifest typos fail the build.
CC_OPT_NAMES = {
    "whole-program": "--whole-program",
    "gos-stack-opt": "--gos-stack-opt",
    "gos-peephole": "--gos-peephole",
    "codesize-100": "--codesize,100",
}
CC_BUILD_OPT_NAMES = {
    "float-printf": "task-local printf/sprintf with %f (native float)",
}


def task_cc_opt_names(t):
    raw = t.get("ccOpt", [])
    if raw is None:
        raw = []
    if isinstance(raw, str):
        raw = [raw]
    if not isinstance(raw, list):
        raise SystemExit("cc-build: %s: ccOpt must be a list of option names"
                         % t.get("name", "?"))
    out = []
    for name in raw:
        if not isinstance(name, str):
            raise SystemExit("cc-build: %s: ccOpt entries must be strings"
                             % t.get("name", "?"))
        key = name[2:] if name.startswith("--") else name
        if key not in CC_OPT_NAMES and key not in CC_BUILD_OPT_NAMES:
            raise SystemExit("cc-build: %s: unknown ccOpt option %r (allowed: %s)"
                             % (t.get("name", "?"), name,
                                ", ".join(sorted(list(CC_OPT_NAMES) + list(CC_BUILD_OPT_NAMES)))))
        if key not in out:
            out.append(key)
    return out


def c_compile_flags(opt_names=()):
    flags = list(CC_OPT)
    opts = set(opt_names)
    if WHOLE_PROGRAM or "whole-program" in opts:
        flags += ["-Wc", CC_OPT_NAMES["whole-program"]]
    if GOS_STACK_OPT or "gos-stack-opt" in opts:
        flags += ["-Wc", CC_OPT_NAMES["gos-stack-opt"]]
    if GOS_PEEPHOLE or "gos-peephole" in opts:
        flags += ["-Wc", CC_OPT_NAMES["gos-peephole"]]
    if "codesize-100" in opts:
        flags += ["-Wc", CC_OPT_NAMES["codesize-100"]]
    return flags

def c_compile_flags_cc65(opt_names=()):
    """c_compile_flags() converted for a direct cc65 invocation (no -Wc)."""
    raw = c_compile_flags(opt_names)
    out = []
    i = 0
    while i < len(raw):
        if raw[i] == "-Wc" and i + 1 < len(raw):
            arg = raw[i + 1]; i += 2
            if "," in arg and arg.startswith("--"):
                a, b = arg.split(",", 1)
                out += [a, b]
            else:
                out.append(arg)
        else:
            out.append(raw[i]); i += 1
    return out


# The stripped GordonOS cc65 fork's target and its runtime library.
CC65_TARGET = "gos"
CC65_TARGET_LIB = "gos.lib"

CLIB_SRCS = ["crt0.s", "zeropage.s", "args.s", "start.s", "gosdata.s", "errno.c", "write.s",
             "read.s", "waitkey.s", "fsres.s", "fmtvars.s", "heapvars.s", "heap.s",
             "libc.s", "sprintf.s", "atoi.s", "gos.s", "thread.s", "sem.s",
             "ipc_claim.c", "ipc_release.c", "ipc_owner.c", "math.c",
             "fp_ftoa.c",
             "file_dispatch.c", "file_state.c", "file_util.c", "file_open.c",
             "file_close.c", "file_lseek.c", "file_read.c", "file_write.c",
             "file_sized_util.c", "file_sized.c", "file_sized_rw.c",
             "file_sized_append.c", "file_sized_append_rw.c",
             "file_path_util.c", "file_open_path.c", "file_fopen_path.c",
             "file_sized_path_util.c", "file_sized_path.c",
             "file_sized_rw_path.c", "file_sized_append_path.c",
             "file_sized_append_rw_path.c", "file_remove.c", "file_rename.c",
             "file_mkdir.c", "file_rmdir.c", "file_chdir.c", "file_getcwd.c"]
FIXED_ZP_SRCS = ("zeropage.s", "fmtvars.s")

# Fixed ZP claims live in $02-$EF (the per-task window's addressable range).
ZP_LO = 0x02
ZP_HI = 0xF0

def read(path):
    with path.open(encoding="utf-8", newline="") as fh:
        return fh.read()


def find_target_lib(cc65):
    """Locate the fork's target runtime library beside the cc65 tools."""
    for cand in (pathlib.Path(cc65).parent / "lib" / CC65_TARGET_LIB,
                 pathlib.Path(cc65) / "lib" / CC65_TARGET_LIB):
        if cand.exists():
            return cand
    raise SystemExit("cc-build: %s not found beside %s" % (CC65_TARGET_LIB, cc65))


def gos_link_args(start, crt_base, crt_len, zp_base, zp_len):
    """ld65 target-selector and -D values for cfg/gos.cfg."""
    return ["-t", CC65_TARGET,
            "-D", "__GOS_START__=$%04X" % start,
            "-D", "__GOS_CRT_ZP_BASE__=$%04X" % crt_base,
            "-D", "__GOS_CRT_ZP_LEN__=$%04X" % crt_len,
            "-D", "__GOS_ZP_BASE__=$%04X" % zp_base,
            "-D", "__GOS_ZP_LEN__=$%04X" % zp_len,
            "-D", "__GOS_MAIN_LIMIT__=$C600"]


def find_target_cfg(cc65, cc65_lib, filename):
    """Locate a config file in the fork's cfg/ directory beside the tools."""
    roots = [cc65_lib.parent.parent, pathlib.Path(cc65).parent, pathlib.Path(cc65)]
    seen = set()
    for root in roots:
        if root in seen:
            continue
        seen.add(root)
        p = root / "cfg" / filename
        if p.exists():
            return p
    raise SystemExit("cc-build: cfg/%s not found in the cc65 toolchain "
                     "(need the cc65GordonOS fork with the GOS output format)" % filename)


def gos_ovl_link_args(win_addr, size):
    """ld65 -D values for cfg/gos-ovl.cfg (the window address and size)."""
    return ["-D", "__GOS_OVL_START__=$%04X" % win_addr,
            "-D", "__GOS_OVL_SIZE__=$%04X" % size]


def gos_meta_args(name, flags, data_size, zp_base, zp_len, lib_mask, consts):
    """-D header metadata values for the ld65 GOS output format."""
    if len(name) > 32:
        raise SystemExit("cc-build: %s: task/library name is over 32 bytes" % name)
    args = [
        "-D", "__GOS_HDR_FLAGS__=$%02X" % (flags & 0xFF),
        "-D", "__GOS_HDR_DATA_SIZE__=%d" % data_size,
        "-D", "__GOS_HDR_ZP_BASE__=%d" % zp_base,
        "-D", "__GOS_HDR_ZP_LEN__=%d" % zp_len,
        "-D", "__GOS_HDR_LIBMASK__=$%06X" % (lib_mask & 0xFFFFFF),
        "-D", "__GOS_HDR_ABI__=%d" % consts["TASK_ABI"],
        "-D", "__GOS_HDR_NAME_LEN__=%d" % len(name),
    ]
    for i, ch in enumerate(name):
        args += ["-D", "__GOS_HDR_NAME%d__=$%02X" % (i, screen_code(ch))]
    return args


def gos_binary_info(blob, consts):
    """(code_size, fixup_count) from a ld65 GOS binary; validates its layout."""
    if len(blob) < 256 or blob[:2] != b"GO":
        raise SystemExit("cc-build: GordonOS output has no GO header")
    code_size = struct.unpack_from("<H", blob, consts["HDR_CODE_SIZE"])[0]
    name_len = blob[consts["HDR_NAME_LEN"]]
    trailer = consts["HDR_NAME_LEN"] + 1 + name_len
    fixup_count = struct.unpack_from("<H", blob, trailer)[0]
    fixup_offset = struct.unpack_from("<H", blob, trailer + 2)[0]
    if fixup_offset != 256 + code_size:
        raise SystemExit("cc-build: fixup offset %d != 256 + code_size %d"
                         % (fixup_offset, 256 + code_size))
    expected = fixup_offset + 2 * fixup_count + 2
    if len(blob) != expected:
        raise SystemExit("cc-build: binary length %d != expected %d"
                         % (len(blob), expected))
    if blob[-2:] != b"\xff\xff":
        raise SystemExit("cc-build: fixup table has no $FFFF sentinel")
    return code_size, fixup_count


def gos_binary_fixups(blob, consts):
    """(code_size, fixup offsets) from a ld65 GOS binary."""
    code_size, fixup_count = gos_binary_info(blob, consts)
    name_len = blob[consts["HDR_NAME_LEN"]]
    trailer = consts["HDR_NAME_LEN"] + 1 + name_len
    fixup_offset = struct.unpack_from("<H", blob, trailer + 2)[0]
    fixups = [struct.unpack_from("<H", blob, fixup_offset + 2 * i)[0]
              for i in range(fixup_count)]
    return code_size, fixups


def strip_json_comments(text):
    """Remove // and /* */ comments outside strings (VS Code settings are JSONC)."""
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


def _facts(fn, *args, **kwargs):
    try:
        return fn(*args, **kwargs)
    except gf.FactsError as exc:
        raise SystemExit("cc-build: %s" % exc)


def parse_consts(path):
    return _facts(gf.numeric_consts_file, path)


def parse_jumptable():
    return _facts(gf.jumptable_addresses, root=ROOT)


def parse_lib_rows():
    """{address: LIB_* name} for the library call rows (libJumpLo order)."""
    jumps = parse_jumptable()
    tables = _facts(gf.lib_tables, root=ROOT)
    out = {}
    for row in tables.call_rows:
        if row.entry in jumps:
            out[jumps[row.entry]] = row.library
    return out


def parse_libc_bindings():
    """{C symbol: kernel entry} from src/clib/libc.spec."""
    if not (CLIB / "libc.spec").exists():
        return {}
    return _facts(gf.libc_bindings, root=ROOT)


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
        s = json.loads(strip_json_comments(read(ROOT / ".vscode/settings.json")))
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



def segment_sizes(map_text):
    """{segment name: size} from ld65's map."""
    seg = re.search(r"Segment list:\n-+\nName\s+Start\s+End\s+Size.*?\n-+\n(.*?)\n\n",
                    map_text, re.S).group(1)
    out = {}
    for line in seg.splitlines():
        parts = line.split()
        if len(parts) >= 4:
            out[parts[0]] = int(parts[3], 16)
    return out


def segment_spans(map_text):
    """{segment: (start, end, size)} from ld65's map."""
    seg = re.search(r"Segment list:\n-+\nName\s+Start\s+End\s+Size.*?\n-+\n(.*?)\n\n",
                    map_text, re.S).group(1)
    out = {}
    for line in seg.splitlines():
        parts = line.split()
        if len(parts) >= 4:
            out[parts[0]] = (int(parts[1], 16), int(parts[2], 16), int(parts[3], 16))
    return out


def zp_footprint(map_text):
    """Bytes the task-private ZEROPAGE segment really uses (0 if absent)."""
    return segment_spans(map_text).get("ZEROPAGE", (0, 0, 0))[2]


def label_symbols(path):
    """The global symbol names and addresses in an ld65 -Ln label file."""
    out = {}
    for line in read(path).replace("\r\n", "\n").splitlines():
        m = re.match(r"al ([0-9A-Fa-f]+) \.(\S+)$", line)
        if not m:
            continue
        name, addr = m.group(2), int(m.group(1), 16)
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", name) and not re.match(r"^L\d+$", name):
            out.setdefault(name, addr)
    return out


def parse_c_overlays(t):
    """A C task's overlays object, or None.

    C overlays use the same <stem>.ovl / <stem>.ov1 .. file layout as the
    assembly pipeline, but each source is a C file with one entry function:
        "overlays": { "size": 128,
                      "files": [ [ { "source": "src/c/x-ov0.c", "entry": "x_ov0" } ],
                                 [ { "source": "src/c/x-ov1.c", "entry": "x_ov1" } ] ] }
    or "sources": [ { "source": ..., "entry": ... }, ... ] for one file.
    """
    ov = t.get("overlays")
    if not ov:
        return None
    name = t["name"]
    if t.get("kind") == "lib":
        raise SystemExit("cc-build: %s: a library cannot have overlays" % name)
    size = int(ov.get("size", 0))
    if size < 1 or size > 4096:
        raise SystemExit("cc-build: %s: overlays.size must be 1-4096 bytes" % name)
    if "files" in ov:
        groups = ov["files"]
        if not isinstance(groups, list):
            raise SystemExit("cc-build: %s: overlays.files must be a list" % name)
    elif "sources" in ov:
        groups = [ov["sources"]]
    else:
        raise SystemExit("cc-build: %s: overlays needs files or sources" % name)
    if len(groups) < 1 or len(groups) > 10:
        raise SystemExit("cc-build: %s: 1-10 overlay files (got %d)" % (name, len(groups)))
    entries = []
    for fi, group in enumerate(groups):
        if not isinstance(group, list) or not group:
            raise SystemExit("cc-build: %s: overlay file %d lists no overlay" % (name, fi))
        for item in group:
            if not isinstance(item, dict):
                raise SystemExit("cc-build: %s: each C overlay needs a { source, entry } object"
                                 % name)
            src, entry = item.get("source"), item.get("entry")
            if not src or not entry:
                raise SystemExit("cc-build: %s: a C overlay needs source and entry" % name)
            entries.append({"source": src, "entry": entry, "file": fi})
    if len(entries) > 31:
        raise SystemExit("cc-build: %s: 1-31 overlays (got %d)" % (name, len(entries)))
    stem = str(t.get("fsName", name)).split(".")[0]
    names, outs = [], []
    for fi in range(len(groups)):
        ext = "ovl" if fi == 0 else "ov%d" % fi
        names.append("%s.%s" % (stem, ext))
        outs.append("%s.%s" % (name, ext))
        if len("%s.%s" % (stem, ext)) > 11:
            raise SystemExit("cc-build: %s: the overlay file name %s.%s is over 11 characters"
                             % (name, stem, ext))
    return {"size": size, "entries": entries, "nfiles": len(groups),
            "names": names, "outs": outs}


def overlay_glue_source(ov):
    """Generated C glue for a C task's overlays: window, control block and helpers."""
    size = ov["size"]
    name_bytes = []
    for n in ov["names"]:
        name_bytes += [screen_code(ch) for ch in n] + [0]
    head = [0x4F, 0x56, 0x00, 0x00, len(ov["entries"]),
            size & 0xFF, (size >> 8) & 0xFF, ov["nfiles"]]
    lines = [
        "/* Generated by tools/cc-build.py -- do not edit. */",
        "#include <gordonos.h>",
        "",
        "unsigned char gos_ov_window[%d];" % size,
        "const unsigned char gos_ov_head[8] = { %s };"
        % ", ".join("0x%02X" % b for b in head),
        "static const unsigned char gos_ov_names[%d] = { %s };"
        % (len(name_bytes), ", ".join("0x%02X" % b for b in name_bytes)),
        "static unsigned char gos_ov_block[%d];" % (17 + 5 * ov["nfiles"]),
        "",
        "unsigned char gos_ov_init(void)",
        "{",
        "    unsigned char i;",
        "    unsigned char *b = gos_ov_block;",
        "    b[OVB_RES] = 0xFF;",
        "    b[OVB_DEPTH] = 0;",
        "    b[OVB_OK] = 0;",
        "    b[OVB_DELTA] = 0;",
        "    b[OVB_WANT] = 0;",
        "    b[OVB_WIN] = (unsigned char)((unsigned)gos_ov_window & 0xFF);",
        "    b[OVB_WIN + 1] = (unsigned char)(((unsigned)gos_ov_window >> 8) & 0xFF);",
        "    b[OVB_NAMES] = (unsigned char)((unsigned)gos_ov_names & 0xFF);",
        "    b[OVB_NAMES + 1] = (unsigned char)(((unsigned)gos_ov_names >> 8) & 0xFF);",
        "    for (i = 0; i < 8; ++i) {",
        "        b[OVB_HEAD + i] = gos_ov_head[i];",
        "    }",
        "    for (i = 0; i < %d; ++i) {" % (5 * ov["nfiles"]),
        "        b[OVB_FILE + i] = 0;",
        "    }",
        "    return kOvInit(b);",
        "}",
        "",
        "unsigned char __fastcall__ gos_ov_change(unsigned char overlay)",
        "{",
        "    if (gos_ov_block[OVB_RES] == overlay) {",
        "        return 0;",
        "    }",
        "    if (kOvChange(overlay, gos_ov_block)) {",
        "        return gos_err;",
        "    }",
        "    return 0;",
        "}",
        "",
        "unsigned char __fastcall__ gos_ov_enter(unsigned char overlay)",
        "{",
        "    unsigned char err = gos_ov_change(overlay);",
        "    if (!err) {",
        "        ++gos_ov_block[OVB_DEPTH];",
        "    }",
        "    return err;",
        "}",
        "",
        "void gos_ov_leave(void)",
        "{",
        "    if (gos_ov_block[OVB_DEPTH]) {",
        "        --gos_ov_block[OVB_DEPTH];",
        "    }",
        "}",
        "",
    ]
    return "\n".join(lines)


def build_c_overlays(name, ov, work, cc65, cc65_lib, inc, defs, base, lbl_path, start,
                     out_dir, consts, ccopt=()):
    """Link, relocate and pack a C task's overlay sources; patch its stamp word."""
    syms = label_symbols(lbl_path)
    for sym in ("_gos_ov_window", "_gos_ov_head"):
        if sym not in syms:
            raise SystemExit("cc-build: %s: the overlay glue did not define %s" % (name, sym))
    win_addr, head_addr = syms["_gos_ov_window"], syms["_gos_ov_head"]
    body_end = start + len(base)
    if not (start <= win_addr and win_addr + ov["size"] <= body_end):
        raise SystemExit("cc-build: %s: gos_ov_window is not inside the code body" % name)
    if not (start <= head_addr and head_addr + 8 <= body_end):
        raise SystemExit("cc-build: %s: gos_ov_head is not inside the code body" % name)
    if not (win_addr + ov["size"] <= head_addr or head_addr + 8 <= win_addr):
        raise SystemExit("cc-build: %s: gos_ov_head overlaps the window" % name)
    stamp_off = head_addr - start + 2
    if base[stamp_off] != 0 or base[stamp_off + 1] != 0:
        raise SystemExit("cc-build: %s: gos_ov_head stamp bytes are not zero" % name)

    ov_work = work / "ov"
    ov_work.mkdir(parents=True)
    cfg = find_target_cfg(cc65, cc65_lib, "gos-ovl.cfg")
    body_lo, body_hi = start, body_end

    # Task symbols in the resident body range move with the task page. Export
    # them relative to OVL's __OVL_START__ (a memory-area expression the GOS
    # writer shifts), while fixed addresses (kernel jump rows, ZP, libraries,
    # constants) stay absolute. __GOS_* config/metadata symbols are reserved.
    stub_lines = [".import __OVL_START__"]
    for sym, addr in sorted(syms.items()):
        if sym.startswith("__GOS_"):
            continue
        if body_lo <= addr < body_hi:
            off = addr - win_addr
            if off > 0:
                expr = "__OVL_START__ + $%X" % off
            elif off < 0:
                expr = "__OVL_START__ - $%X" % (-off)
            else:
                expr = "__OVL_START__"
            stub_lines.append(".export %s := %s" % (sym, expr))
        else:
            stub_lines.append(".export %s := $%04X" % (sym, addr))
    stub_s = ov_work / "syms.s"
    stub_s.write_text("\n".join(stub_lines) + "\n", encoding="ascii", newline="\n")
    stub_o = ov_work / "syms.o"
    run([exe(cc65, "ca65"), "-t", CC65_TARGET, "-o", str(stub_o), str(stub_s)])

    meta = gos_meta_args(name, 0, 0, 0, 0, 0, consts)
    built = []
    for k, ent in enumerate(ov["entries"]):
        src = pathlib.Path(ent["source"])
        if not src.exists():
            raise SystemExit("cc-build: %s: overlay %d source %s is missing" % (name, k, src))
        obj = ov_work / ("ov%d.o" % k)
        run([exe(cc65, "cl65"), "-t", CC65_TARGET] + c_compile_flags(ccopt) + ["-c", "-o", str(obj)]
            + inc + defs + [str(src)])
        out = ov_work / ("ov%d.gos" % k)
        mp = ov_work / ("ov%d.map" % k)
        lbl = ov_work / ("ov%d.lbl" % k)
        cmd = ([exe(cc65, "ld65"), "-C", str(cfg)]
               + gos_ovl_link_args(win_addr, ov["size"]) + meta
               + ["--gc-root", "_" + ent["entry"],
                  "-m", str(mp), "-o", str(out), "-Ln", str(lbl),
                  str(obj), str(stub_o), str(cc65_lib), str(cc65_lib)])
        try:
            run(cmd)
        except SystemExit:
            raise SystemExit("cc-build: %s: overlay %d (%s) failed to link"
                             % (name, k, ent["source"]))
        map_text = read(mp).replace("\r\n", "\n")
        sizes = segment_sizes(map_text)
        if sizes.get("DATA", 0) or sizes.get("BSS", 0):
            raise SystemExit("cc-build: %s: overlay %d (%s) has writable DATA/BSS; "
                             "overlays hold no state -- keep it in the resident task"
                             % (name, k, ent["source"]))
        blob = out.read_bytes()
        code_size, fixups = gos_binary_fixups(blob, consts)
        body = blob[256:256 + code_size]
        if not body:
            raise SystemExit("cc-build: %s: overlay %d (%s) has no code" % (name, k, ent["source"]))
        if len(body) > ov["size"]:
            raise SystemExit("cc-build: %s: overlay %d (%s) is %d bytes, window is %d"
                             % (name, k, ent["source"], len(body), ov["size"]))
        entries = label_symbols(lbl) if lbl.exists() else {}
        names = [ent["entry"], "_" + ent["entry"]]
        eaddr = next((entries[n] for n in names if n in entries), None)
        if eaddr is None:
            raise SystemExit("cc-build: %s: overlay %d has no entry symbol %s"
                             % (name, k, ent["entry"]))
        if eaddr != win_addr:
            raise SystemExit("cc-build: %s: overlay %d entry %s is at $%04X, not the window "
                             "start $%04X -- make it the first function in the source"
                             % (name, k, ent["entry"], eaddr, win_addr))
        built.append({"body": body, "fix": fixups, "file": ent["file"],
                      "source": ent["source"], "entry": ent["entry"]})

    stamp = 0
    for b in base:
        stamp = (((stamp << 1) | (stamp >> 15)) + b) & 0xFFFF
    for e in built:
        for b in e["body"]:
            stamp = (((stamp << 1) | (stamp >> 15)) + b) & 0xFFFF
    if stamp == 0:
        stamp = 1

    task_body = bytearray(base)
    task_body[stamp_off] = stamp & 0xFF
    task_body[stamp_off + 1] = (stamp >> 8) & 0xFF

    nf = ov["nfiles"]
    pos = [8 + 9 * len(built)] + [4] * (nf - 1)
    for e in built:
        e["off"] = pos[e["file"]]
        e["tab"] = e["off"] + len(e["body"])
        pos[e["file"]] = e["tab"] + 2 * len(e["fix"]) + 2
    for fi in range(nf):
        if pos[fi] > 0xFFFF:
            raise SystemExit("cc-build: %s: overlay file %d is over 64 KB" % (name, fi))
    files = []
    for fi in range(nf):
        data = bytearray()
        data += b"OV" + struct.pack("<H", stamp)
        if fi == 0:
            data += bytes([len(built)]) + struct.pack("<H", ov["size"]) + bytes([nf])
            for e in built:
                data += struct.pack("<BHHHH", e["file"], e["off"], len(e["body"]),
                                    e["tab"], len(e["fix"]))
        for idx, e in enumerate(built):
            if e["file"] == fi:
                if len(data) != e["off"]:
                    raise SystemExit("cc-build: %s: overlay %d body offset mismatch"
                                     % (name, idx))
                data += e["body"]
                for o in e["fix"]:
                    data += struct.pack("<H", o)
                data += b"\xff\xff"
        if len(data) != pos[fi]:
            raise SystemExit("cc-build: %s: overlay file %d length mismatch" % (name, fi))
        files.append(bytes(data))
    out_dir.mkdir(parents=True, exist_ok=True)
    for out_name, data in zip(ov["outs"], files):
        (out_dir / out_name).write_bytes(data)
    return bytes(task_body), built, stamp


#  Runtime modules that are assembly adapters for a library call. They are
#  pulled from the archive only when the program calls their C wrapper, so
#  their direct library import belongs to the program's libMask. fp.s is split
#  into fp_*.o members, so the prefix covers every wrapper.
LIB_ADAPTER_PREFIXES = ("fp_",)


def referenced_libs(map_text, task_objs, addr_libs, jumps, libc_aliases=None):
    """The libraries whose call rows the task's own code refers to.

    The map's imports list names each symbol and the modules that import it,
    so a symbol imported by one of the task's own objects is a call the
    program makes. Other runtime modules are excluded: they are linked whole,
    and a shim's reference is not a call by this program. A library adapter
    module is the exception: it is only linked when its wrapper is called.
    A C library name bound in libc.spec resolves through its kernel entry.
    """
    m = re.search(r"^Imports list:\n-+\n(.*?)(?:\n\n|\Z)", map_text, re.S | re.M)
    if not m:
        return set()
    libs = set()
    cur = None
    aliases = libc_aliases or {}
    def add_lib(name):
        addr = jumps.get(name)
        if addr is not None and addr in addr_libs:
            libs.add(addr_libs[addr])

    for line in m.group(1).splitlines():
        if line and not line[0].isspace():
            cur = line.split(" (")[0].strip()
            defmod = line[len(cur):].strip().strip("():")
            if cur in aliases and defmod == "libc_s.o":
                add_lib(aliases[cur])
        elif cur:
            imp = os.path.basename(line.split()[0].replace("\\", "/"))
            if imp in task_objs or imp.startswith(("shim_", "rt_") + LIB_ADAPTER_PREFIXES):
                name = cur[1:] if cur.startswith("_") else cur
                if name.startswith("gos_"):    # the shim's own reference
                    name = name[4:]
                add_lib(name)
    return libs


def split_exports(path, work, prefix):
    """One assembly file per .export chunk: the archive then pulls only the
    chunks the program calls, and the linker map names each one. Every chunk
    starts with the file's prologue (the imports and constants) above its first
    .export."""
    text = read(path).replace("\r\n", "\n")
    lines = text.splitlines(True)
    idx = [i for i, l in enumerate(lines) if l.startswith(".export ")]
    prologue = "".join(lines[:idx[0]])
    out = []
    for k, i in enumerate(idx):
        end = idx[k + 1] if k + 1 < len(idx) else len(lines)
        name = lines[i].split(",")[0].split()[1].lstrip("_")
        p = work / ("%s%s.s" % (prefix, name))
        p.write_text(prologue + "".join(lines[i:end]), encoding="utf-8", newline="\n")
        out.append(p)
    return out


def _asm_export_specs(lines):
    """Non-absolute .export declarations as (line index, [symbol names])."""
    specs = []
    for i, line in enumerate(lines):
        if not line.startswith(".export "):
            continue
        rest = line[len(".export "):].split(";", 1)[0].strip()
        if ":=" in rest:
            continue
        names = [n.strip() for n in rest.split(",") if n.strip()]
        if names:
            specs.append((i, names))
    return specs


def _asm_label_defs(lines):
    """Map non-local assembly labels to their first defining line."""
    defs = {}
    for i, line in enumerate(lines):
        m = re.match(r"^\s*([A-Za-z_][A-Za-z0-9_]*):", line)
        if m:
            defs.setdefault(m.group(1), i)
        m = re.match(r"^\s*\.proc\s+([A-Za-z_][A-Za-z0-9_]*)", line)
        if m:
            defs.setdefault(m.group(1), i)
    return defs


def split_runtime_assembly(path, work, prefix):
    """Split a multi-export hand-written assembly runtime module generically.

    Handles both interleaved export chunks (prologue imports/constants above
    each .export) and grouped exports whose labels follow a shared preamble.
    Returns generated .s paths, or None when the file is coupled/shared and
    must stay one archive member. This is driven only by the source's exports,
    labels and references -- no per-file or per-task rules.
    """
    text = read(path).replace("\r\n", "\n")
    lines = text.splitlines(True)
    specs = _asm_export_specs(lines)
    if not specs:
        return None
    exported = []
    for _, names in specs:
        exported.extend(names)
    exported = list(dict.fromkeys(exported))
    if len(exported) < 2:
        return None
    defs = _asm_label_defs(lines)
    if any(n not in defs for n in exported):
        return None

    # Interleaved style: each export declaration owns the lines up to the next
    # export declaration, and every symbol it exports is defined in that slice.
    # Needs at least two declaration chunks; one combined .export line is
    # handled by the grouped-label splitter below when its chunks are separate.
    interleaved = len(specs) >= 2
    for k, (i, names) in enumerate(specs if interleaved else []):
        end = specs[k + 1][0] if k + 1 < len(specs) else len(lines)
        for n in names:
            if not (i < defs[n] < end):
                interleaved = False
                break
        if not interleaved:
            break
    if interleaved:
        prologue = "".join(lines[:specs[0][0]])
        chunks = []
        for k, (i, names) in enumerate(specs):
            end = specs[k + 1][0] if k + 1 < len(specs) else len(lines)
            chunk = prologue + "".join(lines[i:end])
            out = work / ("%s%s.s" % (prefix, names[0].lstrip("_")))
            out.write_text(chunk, encoding="utf-8", newline="\n")
            chunks.append(out)
        return chunks

    # Grouped style: all .export declarations precede all exported labels.
    export_lines = [i for i, _ in specs]
    first_def = min(defs[n] for n in exported)
    if max(export_lines) >= first_def:
        return None
    preamble = lines[:first_def]
    # Shared preamble data/labels cannot be duplicated into every member.
    if any(re.match(r"^\s*([A-Za-z_][A-Za-z0-9_]*):", l) or
           re.match(r"^\s*\.res\b", l) or
           re.match(r'^\s*\.segment\s+"(?:BSS|DATA|RODATA|ZEROPAGE)"', l)
           for l in preamble):
        return None
    ordered = sorted(exported, key=lambda n: defs[n])
    if len({defs[n] for n in ordered}) != len(ordered):
        return None
    export_set = set(exported)
    # Boundaries: lines after the last instruction that are directives/comments
    # belong with the next label.
    bounds = []
    for idx, n in enumerate(ordered):
        start = defs[n]
        if idx + 1 < len(ordered):
            end = defs[ordered[idx + 1]]
        else:
            end = len(lines)
        while end > start + 1:
            tail = lines[end - 1].strip()
            if (tail == "" or tail.startswith(";") or tail.startswith(".")
                    or tail.startswith("@")):
                end -= 1
            else:
                break
        bounds.append((n, start, end))
    # Collect non-exported labels per chunk for cross-chunk dependency rejection.
    chunks = []
    labels_by_chunk = []
    for idx, (name, start, end) in enumerate(bounds):
        carried = ""
        if idx > 0:
            prev_end = bounds[idx - 1][2]
            # Directive/comment lines between prev_end and start move here.
            if prev_end < start:
                carried = "".join(lines[prev_end:start])
        pre_lines = []
        for line in preamble:
            if line.startswith(".export "):
                rest = line[len(".export "):].split(";", 1)[0]
                names = [x.strip() for x in rest.split(",") if x.strip()]
                keep = [x for x in names if x == name]
                if keep:
                    pre_lines.append(".export " + ",".join(keep) + "\n")
            else:
                pre_lines.append(line)
        body = "".join(pre_lines) + carried + "".join(lines[start:end])
        # Ensure the symbol is exported even if the original grouped line had
        # several names.
        if not any(l.startswith(".export ") and name in
                   [x.strip() for x in l[len(".export "):].split(";",1)[0].split(",")]
                   for l in pre_lines):
            pre_lines.insert(0, ".export %s\n" % name)
            body = "".join(pre_lines) + carried + "".join(lines[start:end])
        chunks.append((name, body))
        labels_by_chunk.append(set(_asm_label_defs(body.splitlines(True))))
    imports_by_chunk = []
    for ci, (name, body) in enumerate(chunks):
        tokens = set(re.findall(r"\b[A-Za-z_][A-Za-z0-9_]*\b", body))
        own_labels = labels_by_chunk[ci]
        # A short relative branch cannot target an external archive member.
        for bm in re.finditer(r"(?mi)^\s*(?:bcc|bcs|beq|bne|bmi|bpl|bvc|bvs|bra)\s+([A-Za-z_][A-Za-z0-9_]*)", body):
            target = bm.group(1)
            if target not in own_labels:
                return None
        need_imports = []
        for cj, labels in enumerate(labels_by_chunk):
            if ci == cj:
                continue
            shared = labels - export_set
            if tokens & shared:
                return None
            for sym in sorted((labels & export_set) & tokens - own_labels):
                if not re.search(r"(?m)^\s*\.import\b.*\b%s\b" % re.escape(sym), body):
                    need_imports.append(sym)
        imports_by_chunk.append(need_imports)
    out = []
    for (name, body), need_imports in zip(chunks, imports_by_chunk):
        if need_imports:
            body = "".join(".import %s\n" % sym for sym in need_imports) + body
        p = work / ("%s%s.s" % (prefix, name.lstrip("_")))
        p.write_text(body, encoding="utf-8", newline="\n")
        out.append(p)
    return out


def split_shims(path, work):
    return split_exports(path, work, "shim_")


def parse_number(v, what):
    if isinstance(v, int):
        return v
    s = str(v).strip()
    try:
        return int(s[1:], 16) if s.startswith("$") else int(s, 0)
    except ValueError:
        raise SystemExit("cc-build: %s is not a number: %r" % (what, v))


def parse_zp_claim(owner, item):
    """(base or None, length) from one zpReserved item."""
    if isinstance(item, dict):
        base, length = item.get("base"), item.get("len")
    elif isinstance(item, list) and len(item) == 2:
        base, length = item
    else:
        raise SystemExit("tasks.json: %s: each zpReserved entry needs base and len"
                         % owner)
    if length is None:
        raise SystemExit("tasks.json: %s: each zpReserved entry needs a len" % owner)
    length = parse_number(length, "%s zpReserved len" % owner)
    if length < 1 or length > ZP_HI - ZP_LO:
        raise SystemExit("tasks.json: %s: zpReserved length %d is outside $02-$EF"
                         % (owner, length))
    if base is None:
        return None, length
    base = parse_number(base, "%s zpReserved base" % owner)
    if base < ZP_LO or base + length > ZP_HI:
        raise SystemExit("tasks.json: %s: zpReserved $%02X/%d is outside $02-$EF"
                         % (owner, base, length))
    return base, length


def free_zp_runs(lo, hi, occupied):
    """Free (start, length) runs in [lo, hi) not covered by occupied (base, len)."""
    runs = []
    cur = lo
    for base, length in sorted(occupied):
        if base > cur:
            runs.append((cur, base - cur))
        if base + length > cur:
            cur = base + length
    if hi > cur:
        runs.append((cur, hi - cur))
    return runs


def lib_symbol_for(t):
    name = t["name"]
    raw = str(t.get("fsName") or name).split(".")[0]
    if not t.get("fsName") and raw.endswith("lib"):
        raw = raw[:-3]
    return "LIB_" + raw.upper()


def fixed_zp_layout(manifest=None):
    """{owner: [(base, len), ...]} -- deterministic global fixed-ZP layout.

    Owners are "CRT" (the `crtZpReserved` claims every C task carries) and
    `LIB_*` (each library's `zpReserved` claims). An item with a base is fixed;
    one without is allocated the lowest free run in $02-$EF after all fixed
    claims. The layout is computed once from the whole manifest, so the C
    runtime and every C-built library agree on addresses regardless of which
    task is being built.
    """
    if manifest is None:
        manifest = json.loads(read(MANIFEST))
    claims = []
    crt = manifest.get("crtZpReserved", [])
    if not isinstance(crt, list):
        raise SystemExit("tasks.json: crtZpReserved must be a list")
    for i, r in enumerate(crt):
        base, length = parse_zp_claim("crtZpReserved[%d]" % i, r)
        claims.append(("CRT", i, base, length))
    for t in manifest.get("tasks", []):
        if "zpReserved" not in t:
            continue
        if t.get("kind") != "lib":
            raise SystemExit("tasks.json: %s: zpReserved is only valid on a library entry"
                             % t.get("name"))
        owner = lib_symbol_for(t)
        if not isinstance(t["zpReserved"], list):
            raise SystemExit("tasks.json: %s: zpReserved must be a list" % t.get("name"))
        for i, r in enumerate(t["zpReserved"]):
            base, length = parse_zp_claim("%s zpReserved[%d]" % (t.get("name"), i), r)
            claims.append((owner, i, base, length))

    occupied = []
    assigned = []
    for owner, idx, base, length in claims:
        if base is None:
            continue
        for ob, ol, ow in occupied:
            if base < ob + ol and ob < base + length:
                raise SystemExit(
                    "tasks.json: %s's fixed ZP $%02X-$%02X overlaps %s's $%02X-$%02X"
                    % (owner, base, base + length - 1, ow, ob, ob + ol - 1))
        occupied.append((base, length, owner))
        assigned.append((owner, idx, base, length))

    for owner, idx, base, length in claims:
        if base is not None:
            continue
        runs = free_zp_runs(ZP_LO, ZP_HI, [(b, l) for b, l, _ in occupied])
        fit = next(((s, l) for s, l in runs if l >= length), None)
        if fit is None:
            raise SystemExit("tasks.json: no free %d-byte ZP run in $02-$EF for %s"
                             % (length, owner))
        base = fit[0]
        occupied.append((base, length, owner))
        assigned.append((owner, idx, base, length))

    out = {}
    for owner, idx, base, length in assigned:
        out.setdefault(owner, []).append((base, length))
    return out


def library_zp_ranges(layout=None):
    """{LIB_*: [(base, length), ...]} from the computed fixed-ZP layout."""
    layout = layout if layout is not None else fixed_zp_layout()
    return {k: v for k, v in layout.items() if k.startswith("LIB_")}


def select_zp_region(name, zp_base, zp_len, reserved, needed):
    """The task-private ZEROPAGE segment's home: the lowest free run in the window.

    reserved is [(base, length, owner)] for fixed claims (the C runtime and the
    linked libraries); the task window must cover every one of them. The run
    must hold `needed` bytes.
    """
    end = zp_base + zp_len
    for rb, rl, lib in reserved:
        if rb < zp_base or rb + rl > end:
            raise SystemExit(
                "cc-build: %s: the ZP window $%02X/%d must cover %s's fixed ZP $%02X-$%02X"
                % (name, zp_base, zp_len, lib, rb, rb + rl - 1))
    runs = free_zp_runs(zp_base, end, [(rb, rl) for rb, rl, _ in reserved])
    for start, length in runs:
        if length >= needed:
            return start, length
    text = ", ".join("%s $%02X-$%02X" % (lib, rb, rb + rl - 1)
                     for rb, rl, lib in reserved)
    raise SystemExit(
        "cc-build: %s: no free %d-byte ZP run in $%02X/%d avoiding %s; "
        "enlarge zpLen in tools/tasks.json" % (name, needed, zp_base, zp_len, text))


def preprocessed_takes_args(text):
    """True when preprocessed C declares main with parameters."""
    text = re.sub(r'"(?:\\.|[^"\\])*"', " ", text)
    text = re.sub(r"'(?:\\.|[^'\\])*'", " ", text)
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    text = re.sub(r"//[^\n]*", " ", text)
    for m in re.finditer(r"\bmain\s*\(([^)]*)\)", text):
        params = m.group(1).strip()
        if params and params != "void":
            return True
    return False


def main_takes_args(t, cc65, inc, defs, work):
    """True when a preprocessed C source declares main with parameters."""
    srcs = [t.get("source")] + (t.get("extraSources") if isinstance(t.get("extraSources"), list) else [])
    for s in srcs:
        p = pathlib.Path(str(s))
        if p.suffix != ".c" or not p.exists():
            continue
        pp = work / (p.stem + ".i")
        run([exe(cc65, "cc65"), "-t", CC65_TARGET, "-E", "-o", str(pp)] + inc + defs + [str(p)])
        if preprocessed_takes_args(read(pp)):
            return True
    return False


def task_flags(name, t, consts):
    """The header flags for a C task from its manifest entry."""
    if t.get("reentrant"):
        raise SystemExit(
            "cc-build: %s: a C task cannot be KF_REENTRANT: C globals, statics, "
            "BSS and the runtime's argv/stdio buffers live in the code image, "
            "which a reentrant task shares between instances. Use "
            "\"rerunnable\": true for a fresh copy per run, or write the "
            "shared-code task in assembly" % name)
    is_com = t.get("kind", "") == "com"
    # A .tsk gets its arguments from the loader, which copies them into the
    # instance buffer when the header asks for them (KF_TAKES_ARGS). A .com
    # reads the shell's cmdArgsBuf instead -- the shell passes it an empty args
    # field to kDynLoad, so the flag would buy nothing.
    flags = consts["KF_RELOCATABLE"]
    if not is_com and consts.get("KF_TAKES_ARGS"):
        flags |= consts["KF_TAKES_ARGS"]
    if t.get("rerunnable"):
        flags |= consts["KF_RE_RUNNABLE"]
    if t.get("notEvictable"):
        flags |= consts["KF_NOT_EVICTABLE"]
    return flags


def build_lib(t, cc65, keep, verbose):
    """Build a C-source dynamic library (.lib) with the library header format."""
    name = t["name"]
    origin = int(str(t.get("origin", "$5000")).replace("$", ""), 16)
    start = origin + 256
    out_name = t.get("out") or (name + ".bin")
    lib_name = str(t.get("fsName") or name).split(".")[0]
    entries = t.get("entries")
    if not isinstance(entries, list) or not entries:
        raise SystemExit("cc-build: %s: a C library needs an entries list" % name)
    if any(not isinstance(e, str) or not e for e in entries):
        raise SystemExit("cc-build: %s: each library entry must be a symbol name" % name)

    ccopt = task_cc_opt_names(t)
    work = WORK / name
    if work.exists():
        shutil.rmtree(work)
    work.mkdir(parents=True)

    consts = parse_consts(HDR_INC)
    layout = fixed_zp_layout()
    crt_claims = layout.get("CRT", [])
    if len(crt_claims) != 1:
        raise SystemExit("tasks.json: crtZpReserved must declare exactly one fixed range")
    crt_base, crt_len = crt_claims[0]
    owner = lib_symbol_for(t)
    lib_zp = layout.get(owner, [])
    if len(lib_zp) > 1:
        raise SystemExit("cc-build: %s: a C library's zpReserved must be one range" % name)
    lz_base, lz_len = lib_zp[0] if lib_zp else (ZP_LO, 1)

    cc65_lib = find_target_lib(cc65)

    inc = ["-I", str(CLIB), "-I", str(CLIB / "include")]
    defs = []

    def compile_obj(src, obj):
        if src.suffix == ".c":
            run([exe(cc65, "cl65"), "-t", CC65_TARGET] + c_compile_flags(ccopt) + ["-c", "-o", str(obj)]
                + inc + defs + [str(src)])
        elif src.suffix == ".s":
            run([exe(cc65, "ca65"), "-t", CC65_TARGET, "-o", str(obj),
                 "-I", str(CLIB)] + defs + [str(src)])
        else:
            raise SystemExit("cc-build: %s: unsupported library source %s" % (name, src))

    def check_c_source(src):
        sibling = src.with_suffix(".s")
        if sibling != src and sibling.exists():
            raise SystemExit("cc-build: %s shares its stem with %s; cl65 would overwrite "
                             "the hand-written file with its intermediate .s" % (src, sibling))

    srcs = [pathlib.Path(t["source"])]
    if isinstance(t.get("extraSources"), list):
        srcs += [pathlib.Path(s) for s in t["extraSources"]]

    src_objs = []
    for src in srcs:
        check_c_source(src)
        # clib sources such as charset.s/conv.s/fp.s split their .export chunks
        # into independent objects for task archives; compile the chunks the same
        # way here (they reference each other, so all chunks are linked).
        if (src.suffix == ".s" and src.resolve().parent == CLIB.resolve()
                and any(line.startswith(".export ") for line in read(src).splitlines())):
            for chunk in split_exports(src, work, "libsrc_%s_" % src.stem):
                obj = work / (chunk.stem + ".o")
                compile_obj(chunk, obj)
                src_objs.append(obj)
        else:
            obj = work / (src.stem + ".o")
            compile_obj(src, obj)
            src_objs.append(obj)

    fixed_objs = []
    for src_name in FIXED_ZP_SRCS + ("gos.s",):
        obj = work / (src_name.replace(".", "_") + ".o")
        compile_obj(CLIB / src_name, obj)
        fixed_objs.append(obj)

    entries_s = work / "entries.s"
    entries_s.write_text(
        "".join(".import %s\n" % e for e in entries)
        + ".segment \"STARTUP\"\n"
        + "".join(".word %s\n" % e for e in entries),
        encoding="ascii", newline="\n")
    entries_obj = work / "entries.o"
    compile_obj(entries_s, entries_obj)

    link_inputs = [str(o) for o in fixed_objs + [entries_obj] + src_objs]
    link_inputs += [str(cc65_lib), str(cc65_lib)]

    out = work / "lib.bin"
    mp = work / "lib.map"
    lbl = work / "base.lbl"
    meta = gos_meta_args(lib_name, consts["KF_RELOCATABLE"], 0, 0, 0, 0, consts)
    cmd = ([exe(cc65, "ld65")] + gos_link_args(start, crt_base, crt_len, lz_base, lz_len)
           + meta + ["-m", str(mp), "-o", str(out), "-Ln", str(lbl)])
    run(cmd + link_inputs)
    map_text = read(mp).replace("\r\n", "\n")
    blob = out.read_bytes()
    out.unlink()
    code_size, fixup_count = gos_binary_info(blob, consts)
    base = blob[256:256 + code_size]

    sizes = segment_sizes(map_text)
    spans = segment_spans(map_text)
    crt_span = spans.get("CRT_ZP")
    if crt_span is None or crt_span[0] != crt_base or crt_span[2] != crt_len:
        raise SystemExit("cc-build: %s: fixed CRT_ZP is %r, expected $%02X/$%d"
                         % (name, crt_span, crt_base, crt_len))
    if sizes.get("DATA", 0) or sizes.get("BSS", 0):
        raise SystemExit("cc-build: %s: a C library must hold no writable DATA/BSS "
                         "(keep state in ZP, the task or the stack)" % name)
    zp_size = sizes.get("ZEROPAGE", 0)
    if zp_size:
        if not lib_zp:
            raise SystemExit("cc-build: %s: its ZEROPAGE needs a zpReserved entry on the "
                             "library's tasks.json entry" % name)
        zp_span = spans["ZEROPAGE"]
        if zp_span[0] != lz_base or zp_size > lz_len:
            raise SystemExit("cc-build: %s: library ZEROPAGE is %r, expected within "
                             "$%02X/$%d" % (name, zp_span, lz_base, lz_len))
    if sizes.get("STARTUP", 0) != 2 * len(entries):
        raise SystemExit("cc-build: %s: entry table is %d bytes, expected %d"
                         % (name, sizes.get("STARTUP", 0), 2 * len(entries)))
    labels = label_symbols(lbl)
    for i, e in enumerate(entries):
        if e not in labels:
            raise SystemExit("cc-build: %s: entry symbol %s was not linked" % (name, e))
        if len(base) < 2 * (i + 1):
            raise SystemExit("cc-build: %s: body is shorter than the entry table" % name)
        got = struct.unpack_from("<H", base, 2 * i)[0]
        if got != labels[e]:
            raise SystemExit("cc-build: %s: entry %d word $%04X != %s ($%04X)"
                             % (name, i, got, e, labels[e]))

    if code_size > 0xFFFF:
        raise SystemExit("cc-build: %s: %d bytes of code is over the 64 KB a library "
                         "header can describe" % (name, code_size))

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / out_name).write_bytes(blob)
    if lbl.exists():
        shutil.copyfile(str(lbl), str(OUT_DIR / (name + ".lbl")))

    if verbose or True:
        print("%-10s %5d B = %2d pages, %3d fixups, lib %s, entries %s"
              % (name, code_size, -(-code_size // 256), fixup_count, lib_name,
                 ",".join(entries)))
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


def build_one(t, cc65, keep, verbose):
    if t.get("kind") == "lib":
        return build_lib(t, cc65, keep, verbose)
    name = t["name"]
    origin = int(str(t["origin"]).replace("$", ""), 16)
    start = origin + 256
    data_size = int(t.get("dataSize", 255))
    zp_base = int(str(t.get("zpBase", "$02")).replace("$", ""), 16)
    zp_len = int(str(t.get("zpLen", "$20")).replace("$", ""), 16)
    out_name = t.get("out") or (name + ".bin")
    is_com = t.get("kind", "") == "com"
    ov = parse_c_overlays(t)

    ccopt = task_cc_opt_names(t)
    float_printf = "float-printf" in ccopt
    work = WORK / name
    if work.exists():
        shutil.rmtree(work)
    work.mkdir(parents=True)

    consts = parse_consts(HDR_INC)
    jumps = parse_jumptable()
    addr_libs = parse_lib_rows()
    libc_aliases = parse_libc_bindings()
    layout = fixed_zp_layout()
    lib_zp = library_zp_ranges(layout)
    for lib in lib_zp:
        if lib not in consts:
            raise SystemExit("tasks.json: zpReserved names unknown library %s" % lib)
    crt_claims = layout.get("CRT", [])
    if len(crt_claims) != 1:
        raise SystemExit("tasks.json: crtZpReserved must declare exactly one fixed range")
    crt_base, crt_len = crt_claims[0]
    flags = task_flags(name, t, consts)

    # --- compile -----------------------------------------------------------
    cc65_lib = find_target_lib(cc65)

    inc = ["-I", str(CLIB), "-I", str(CLIB / "include")]
    defs = ["-D", "GOS_COM=1"] if is_com else []
    if t.get("args"):
        defs += ["-D", "GOS_ARGS=1"]
    defs += ["-D", "GOS_ZP_BASE=%d" % zp_base, "-D", "GOS_ZP_LEN=%d" % zp_len]
    objs = []
    clib_objs = []
    fixed_zp_objs = []
    task_objs = []

    srcs = [pathlib.Path(t["source"])]
    if isinstance(t.get("extraSources"), list):
        srcs += [pathlib.Path(s) for s in t["extraSources"]]

    if main_takes_args(t, cc65, inc, defs, work) and not t.get("args"):
        raise SystemExit('cc-build: %s: main takes arguments; add "args": true to its '
                         'tools/tasks.json entry' % name)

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
        run([exe(cc65, "cl65"), "-t", CC65_TARGET] + c_compile_flags(ccopt) + ["-c", "-o", str(obj)]
            + inc + defs + [str(src)])
        objs.append(obj)
        task_objs.append(obj.name)

    local_printf_obj = None
    if float_printf:
        local_printf_obj = work / "fp_printf.o"
        run([exe(cc65, "ca65"), "-t", CC65_TARGET, "-D", "FLOAT_PRINTF=1",
             "-I", str(CLIB), "-o", str(local_printf_obj), str(CLIB / "printf.s")])
        objs.append(local_printf_obj)
        task_objs.append(local_printf_obj.name)

    glue_obj = None
    if ov is not None:
        glue_c = work / "ov_glue.c"
        glue_c.write_text(overlay_glue_source(ov), encoding="ascii", newline="\n")
        glue_obj = work / "ov_glue.o"
        run([exe(cc65, "cl65"), "-t", CC65_TARGET] + c_compile_flags(ccopt) + ["-c", "-o", str(glue_obj)]
            + inc + defs + [str(glue_c)])
        objs.append(glue_obj)
        task_objs.append(glue_obj.name)

    for src in CLIB_SRCS:
        p = CLIB / src
        if (p.suffix == ".s" and src not in FIXED_ZP_SRCS
                and src not in ("crt0.s", "libc.s", "gos.s")):
            chunks = split_runtime_assembly(p, work, "rt_%s_" % p.stem)
            if chunks:
                for chunk in chunks:
                    obj = work / (chunk.stem + ".o")
                    run([exe(cc65, "ca65"), "-t", CC65_TARGET, "-o", str(obj)]
                        + defs + ["-I", str(CLIB), str(chunk)])
                    objs.append(obj)
                    clib_objs.append(obj)
                continue
        obj = work / (src.replace(".", "_") + ".o")
        if src == "crt0.s":
            cmd = [exe(cc65, "ca65"), "-t", CC65_TARGET, "-o", str(obj),
                   "-D", "GOS_DATA_SIZE=%d" % data_size]
        elif p.suffix == ".s":
            cmd = [exe(cc65, "ca65"), "-t", CC65_TARGET, "-o", str(obj)] + defs
            if float_printf and src == "sprintf.s":
                cmd += ["-D", "FLOAT_PRINTF=1"]
        else:
            check_c_source(p)
            cmd = [exe(cc65, "cl65"), "-t", CC65_TARGET] + c_compile_flags(ccopt) + ["-c", "-o", str(obj)] + inc + defs
        if float_printf and src == "libc.s":
            # The task-local printf provides _printf; drop its shared alias so
            # the local definition is the one the task links.
            filtered = "".join(line for line in read(p).splitlines(True)
                               if not line.startswith(".export _printf "))
            p = work / "libc_local.s"
            p.write_text(filtered, encoding="utf-8", newline="\n")
        cmd += ["-I", str(CLIB)]
        run(cmd + [str(p)])
        objs.append(obj)
        if src in FIXED_ZP_SRCS:
            fixed_zp_objs.append(obj)
        else:
            clib_objs.append(obj)

    # Every runtime module goes into one archive, so a program pays only for what it
    # reaches (a hello that reads no input should not carry read.s). ld65 scans a
    # library once, in the order given, and the runtime and gos.lib import from each
    # other -- cc65's fwrite.o imports our _write, our modules import pushax and
    # subeqysp -- so the two libraries are listed twice: the second round resolves
    # what the first round's pulls imported. shims.s, conv.s, charset.s and fp.s are
    # split into one member per .export for the same reason.
    extra_asm = (("shims.s", "shim_"), ("conv.s", "conv_"),
                 ("fphelpers.s", "fp_"), ("mathhelpers.s", "fp_"))
    for fname, prefix in extra_asm:
        p = CLIB / fname
        chunks = split_runtime_assembly(p, work, prefix)
        if chunks:
            for src in chunks:
                obj = work / (src.stem + ".o")
                run([exe(cc65, "ca65"), "-t", CC65_TARGET, "-o", str(obj),
                     "-I", str(CLIB), str(src)])
                objs.append(obj)
                clib_objs.append(obj)
        else:
            obj = work / (prefix + p.stem + ".o")
            run([exe(cc65, "ca65"), "-t", CC65_TARGET, "-o", str(obj),
                 "-I", str(CLIB), str(p)])
            objs.append(obj)
            clib_objs.append(obj)

    clib_lib = work / "clib.lib"
    if clib_lib.exists():
        clib_lib.unlink()
    for o in clib_objs:
        if o.name != "crt0_s.o":
            run([exe(cc65, "ar65"), "a", str(clib_lib), str(o)])
    link_objs = (fixed_zp_objs + [work / "crt0_s.o"]
                 + [work / (pathlib.Path(s).stem + ".o") for s in srcs])
    if local_printf_obj is not None:
        link_objs.append(local_printf_obj)
    if glue_obj is not None:
        link_objs.append(glue_obj)
    libs_tail = [str(clib_lib), str(cc65_lib), str(clib_lib), str(cc65_lib)]

    # C overlays reference resident task functions/globals. Keep every symbol
    # they import alive in the task GC by passing each as an explicit root.
    overlay_roots = []
    if ov is not None:
        seen_roots = set()
        for k, ent in enumerate(ov["entries"]):
            osrc = pathlib.Path(ent["source"])
            if not osrc.exists():
                continue
            asm_file = work / ("ovrefs_%d.s" % k)
            run([exe(cc65, "cc65"), "-t", CC65_TARGET] + c_compile_flags_cc65(ccopt)
                + inc + defs + ["-o", str(asm_file), str(osrc)])
            for line in read(asm_file).splitlines():
                m = re.match(r"^\s*\.import\s+(.+?)\s*(?:;.*)?$", line)
                if m:
                    for sym in m.group(1).split(","):
                        sym = sym.strip()
                        if sym and sym not in seen_roots:
                            seen_roots.add(sym)
                            overlay_roots.append(sym)
    gc_root_args = []
    for sym in overlay_roots:
        gc_root_args += ["--gc-root", sym]

    # --- link (direct GOS output) ------------------------------------------
    def link_direct(cb, cl, zb, zl, libmask_, out, mp, lbl=None):
        meta = gos_meta_args(name, flags, data_size, zp_base, zp_len,
                             libmask_, consts)
        cmd = ([exe(cc65, "ld65")]
               + gos_link_args(start, cb, cl, zb, zl)
               + meta + gc_root_args + ["-m", str(mp), "-o", str(out)])
        if lbl is not None:
            cmd += ["-Ln", str(lbl)]
        run(cmd + [str(o) for o in link_objs] + libs_tail)
        return read(mp).replace("\r\n", "\n")

    # Provisional task-private ZEROPAGE placement, avoiding only the fixed C
    # runtime block: the linked libraries are derived from this link, and the
    # final placement then avoids their fixed ZP ranges as well.
    runs = free_zp_runs(zp_base, zp_base + zp_len, [(crt_base, crt_len)])
    if not runs:
        raise SystemExit("cc-build: %s: the ZP window $%02X/%d has no free run outside "
                         "the C runtime block $%02X-$%02X"
                         % (name, zp_base, zp_len, crt_base, crt_base + crt_len - 1))
    prov_start, prov_len = max(runs, key=lambda r: r[1])
    prov_out = work / "prov.bin"
    prov_mp = work / "prov.map"
    prov_lbl = work / "base.lbl"
    prov_map = link_direct(crt_base, crt_len, prov_start, prov_len, 0,
                           prov_out, prov_mp, prov_lbl)
    maps = {"base": prov_map}
    libs = referenced_libs(maps["base"], set(task_objs), addr_libs, jumps,
                           libc_aliases)
    libmask = 0
    for lib in libs:
        libmask |= 1 << consts[lib]

    # Fixed ZP claims: the C runtime block plus the linked libraries' declared
    # ranges. The task window must cover all of them; task-private ZEROPAGE
    # sits in the lowest free run that holds it.
    reserved = [(crt_base, crt_len, "C runtime")]
    for lib in sorted(libs):
        for rb, rl in lib_zp.get(lib, []):
            reserved.append((rb, rl, lib))
    needed = zp_footprint(maps["base"])
    zstart, zsize = select_zp_region(name, zp_base, zp_len, reserved, needed)
    zp_area_len = zsize
    if (zstart, zsize) != (prov_start, prov_len) or libmask != 0:
        final_out = work / "direct.bin"
        final_mp = work / "final.map"
        final_lbl = work / "base.lbl"
        final_map = link_direct(crt_base, crt_len, zstart, zsize, libmask,
                                final_out, final_mp, final_lbl)
        maps = {"base": final_map}
        libs_after = referenced_libs(final_map, set(task_objs), addr_libs, jumps,
                                     libc_aliases)
        if libs_after != libs:
            raise SystemExit("cc-build: %s: the linked libraries changed after the "
                             "ZP relocation (%s -> %s)"
                             % (name, sorted(libs), sorted(libs_after)))
    else:
        final_out = prov_out
        final_lbl = prov_lbl
    used_zp = zp_footprint(maps["base"])
    if used_zp > zp_area_len:
        raise SystemExit("cc-build: %s: task ZEROPAGE uses %d bytes, but the free run "
                         "is only %d (enlarge zpLen in tools/tasks.json)"
                         % (name, used_zp, zp_area_len))
    crt_span = segment_spans(maps["base"]).get("CRT_ZP")
    if (crt_span is None or crt_span[0] != crt_base
            or crt_span[2] != crt_len):
        raise SystemExit("cc-build: %s: fixed CRT_ZP is %r, expected $%02X/$%d"
                         % (name, crt_span, crt_base, crt_len))

    blob = final_out.read_bytes()
    code_size, fixup_count = gos_binary_info(blob, consts)
    base = blob[256:256 + code_size]

    declared = t.get("libraries")
    if isinstance(declared, list):
        want = set(declared)
        if want != libs:
            raise SystemExit("cc-build: %s: the manifest declares %s, the link calls %s"
                             % (name, sorted(want), sorted(libs)))
    task_body = base
    built_overlays = []
    stamp = 0
    if ov is not None:
        task_body, built_overlays, stamp = build_c_overlays(
            name, ov, work, cc65, cc65_lib, inc, defs, base, work / "base.lbl", start,
            OUT_DIR, consts, ccopt)

    # --- the binary ---------------------------------------------------------
    if code_size > 0xFFFF:
        raise SystemExit("cc-build: %s: %d bytes of code is over the 64 KB a task "
                         "header can describe" % (name, code_size))
    if ov is not None:
        # Keep the ld65-written header and fixup table; replace the body with
        # the overlay-stamped version.
        fixup_offset = 256 + code_size
        table_tail = blob[fixup_offset:fixup_offset + 2 * fixup_count + 2]
        blob = blob[:256] + task_body + table_tail

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / out_name).write_bytes(bytes(blob))
    lbl = work / "base.lbl"
    if lbl.exists():
        shutil.copyfile(str(lbl), str(OUT_DIR / (name + ".lbl")))

    if verbose or True:
        extra = ""
        if built_overlays:
            extra = " | %d overlays (%s), stamp $%04X" % (
                len(built_overlays),
                ", ".join("%d B/%d fix" % (len(e["body"]), len(e["fix"]))
                          for e in built_overlays), stamp)
        print("%-10s %5d B = %2d pages, %3d fixups, zp $%02X/%d, data %3d, libs %s%s"
              % (name, code_size, -(-code_size // 256), fixup_count, zp_base, zp_len,
                 data_size, ",".join(sorted(libs)) or "-", extra))
    if not keep:
        shutil.rmtree(work, ignore_errors=True)
    return 0


def selftest():
    """GOS container parsing and ZP reservation on synthetic inputs."""
    fails = 0
    checks = 0

    def check(name, cond, detail=""):
        nonlocal fails, checks
        checks += 1
        print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + detail))
        if not cond:
            fails += 1

    consts = parse_consts(HDR_INC)
    body = b"\xad\x00\x51\x60"
    hdr = bytearray(256)
    struct.pack_into("<H", hdr, 0, consts["HDR_MAGIC"])
    struct.pack_into("<H", hdr, 5, len(body))
    nlen = consts["HDR_NAME_LEN"]
    hdr[nlen] = 1
    hdr[nlen + 1] = 1
    trailer = nlen + 2
    struct.pack_into("<H", hdr, trailer, 1)
    struct.pack_into("<H", hdr, trailer + 2, 256 + len(body))
    gos_blob = bytes(hdr) + body + struct.pack("<H", 2) + b"\xff\xff"
    code_size_, fixups_ = gos_binary_fixups(gos_blob, consts)
    check("a GOS container parses its body, fixup table and sentinel",
          code_size_ == len(body) and fixups_ == [2], repr((code_size_, fixups_)))
    try:
        gos_binary_info(gos_blob[:-1], consts)
        check("a truncated GOS container is refused", False, "not refused")
    except SystemExit as exc:
        check("a truncated GOS container is refused", "length" in str(exc), str(exc))

    check("a low library reservation moves the C ZP above it",
          select_zp_region("t", 0x02, 0x50, [(0x02, 9, "LIB_SID")], 57)
          == (0x0B, 0x47))
    check("a library reservation to the right caps the free run",
          select_zp_region("t", 0x02, 0xC4, [(0x90, 0x36, "LIB_FP")], 57)
          == (0x02, 0x8E))
    check("a middle reservation picks the next free run",
          select_zp_region("t", 0x02, 0x40, [(0x10, 8, "LIB_X")], 20)
          == (0x18, 0x2A))

    layout = fixed_zp_layout()
    check("the manifest's fixed ZP layout places the C runtime at $0B/$43",
          layout.get("CRT") == [(0x0B, 0x43)] and
          layout.get("LIB_SID") == [(0x02, 9)] and
          layout.get("LIB_FP") == [(0x90, 54)], repr(layout))
    synthetic = {
        "crtZpReserved": [{"len": 67}],
        "tasks": [
            {"name": "sidlib", "fsName": "sid.lib", "kind": "lib",
             "zpReserved": [{"base": "$02", "len": 9}]},
            {"name": "newlib", "fsName": "new.lib", "kind": "lib",
             "zpReserved": [{"base": "$0B", "len": 4}]},
        ],
    }
    check("a conflicting fixed reservation moves the C runtime block",
          fixed_zp_layout(synthetic).get("CRT") == [(0x0F, 67)],
          repr(fixed_zp_layout(synthetic)))
    synthetic["tasks"].append(
        {"name": "autolib", "fsName": "auto.lib", "kind": "lib",
         "zpReserved": [{"len": 9}]})
    check("a length-only library reservation is allocated a free run",
          fixed_zp_layout(synthetic).get("LIB_AUTO") == [(0x52, 9)],
          repr(fixed_zp_layout(synthetic)))
    synthetic["tasks"].append(
        {"name": "badlib", "fsName": "bad.lib", "kind": "lib",
         "zpReserved": [{"base": "$05", "len": 2}]})
    try:
        fixed_zp_layout(synthetic)
        check("overlapping fixed ZP claims are refused", False, "not refused")
    except SystemExit as exc:
        check("overlapping fixed ZP claims are refused", "overlaps" in str(exc), str(exc))

    rel, args = consts["KF_RELOCATABLE"], consts["KF_TAKES_ARGS"]
    rr, pin = consts["KF_RE_RUNNABLE"], consts["KF_NOT_EVICTABLE"]
    check("a .com gets KF_RELOCATABLE only",
          task_flags("t", {"kind": "com"}, consts) == rel)
    check("a .tsk adds KF_TAKES_ARGS and the manifest flags",
          task_flags("t", {"kind": "tsk", "rerunnable": True,
                           "notEvictable": True}, consts) == rel | args | rr | pin)
    try:
        task_flags("t", {"kind": "tsk", "reentrant": True}, consts)
        check("a C task cannot be KF_REENTRANT", False, "not refused")
    except SystemExit as exc:
        check("a C task cannot be KF_REENTRANT", "KF_REENTRANT" in str(exc), str(exc))

    def zp_refuses(name, zp_base, zp_len, reserved, needed, want):
        try:
            select_zp_region("t", zp_base, zp_len, reserved, needed)
        except SystemExit as exc:
            check(name, want in str(exc), str(exc))
        else:
            check(name, False, "not refused")

    zp_refuses("a window not covering a library's fixed ZP is refused",
               0x10, 0x20, [(0x02, 9, "LIB_SID")], 20, "must cover")
    zp_refuses("a window with no free run for the C ZP is refused",
               0x02, 0x10, [(0x02, 9, "LIB_SID")], 20, "no free")

    libc_aliases = parse_libc_bindings()
    check("the libc binding table maps the shared runtime entries",
          libc_aliases == {"_printf": "kCrtPrintf", "_puts": "kCrtPuts",
                           "_gos_to_screen": "kCrtToScreen",
                           "_gos_to_ascii": "kCrtToAscii",
                           "_gos_sys": "kCrtSys",
                           "_gos_scr_common": "kCrtScrCommon"},
          repr(libc_aliases))
    check("malloc/free are task-local runtime members, not libc aliases",
          "_malloc" not in libc_aliases and "_free" not in libc_aliases,
          repr(libc_aliases))
    for sym in ("_printf", "_puts",
                "_gos_to_screen", "_gos_to_ascii", "_gos_sys", "_gos_scr_common"):
        synth_map = ("Imports list:\n-------------\n"
                     "%s (libc_s.o):\n"
                     "    hello.o                   src/c/hello.s(1)\n\n" % sym)
        check("a libc-bound %s import belongs to LIB_STDIO" % sym[1:],
              referenced_libs(synth_map, {"hello.o"}, parse_lib_rows(),
                              parse_jumptable(), libc_aliases) == {"LIB_STDIO"})
    runtime_map = ("Imports list:\n-------------\n"
                   "_gos_to_screen (libc_s.o):\n"
                   "    conv_gos_scr_common.o     /tmp/conv_gos_scr_common.s(1)\n\n")
    check("a libc binding imported by a runtime archive member belongs to LIB_STDIO",
          referenced_libs(runtime_map, {"hello.o"}, parse_lib_rows(),
                          parse_jumptable(), libc_aliases) == {"LIB_STDIO"})

    check("a preprocessed main with parameters needs args",
          preprocessed_takes_args("int main (int argc, char **argv) { return 0; }"))
    check("main(void), strings and comments do not need args",
          not preprocessed_takes_args(
              'int main (void) { printf ("main (x)"); } /* int main (int a) {} */'))
    check("JSONC settings comments are stripped",
          json.loads(strip_json_comments('// note\n{"k": "C:\\\\x // y"}\n'))
          == {"k": "C:\\x // y"})

    print("cc-build selftest: %d checks, %d failed" % (checks, fails))
    return 1 if fails else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only")
    ap.add_argument("--cc65")
    ap.add_argument("--verbose", action="store_true")
    ap.add_argument("--keep", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--whole-program", action="store_true",
                    help="compile C with cc65 --whole-program (dead static data elimination)")
    ap.add_argument("--gos-stack-opt", action="store_true",
                    help="compile C with cc65 --gos-stack-opt (reduced fastcall stack reloads)")
    ap.add_argument("--gos-peephole", action="store_true",
                    help="compile C with cc65 --gos-peephole (target-specific peepholes)")
    args = ap.parse_args()

    global WHOLE_PROGRAM, GOS_STACK_OPT, GOS_PEEPHOLE
    WHOLE_PROGRAM = args.whole_program
    GOS_STACK_OPT = args.gos_stack_opt
    GOS_PEEPHOLE = args.gos_peephole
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
