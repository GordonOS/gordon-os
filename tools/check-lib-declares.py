#!/usr/bin/env python3
"""Tripwire: a task declares every library whose entries it calls.

A library call is a `jsr`/`jmp` to a fixed kernel jump entry, and the library behind
that entry exists only at run time -- the entry starts as `jmp libTrap` (eager) or
`jsr libLazy` (lazy) and is patched when the library loads. So a task that calls an
entry it did NOT declare still works, as long as something else happens to have the
library loaded: the call routes through the cold stub, which loads the library with
no owner at all.

That is what `edit` did with `kByteToHex`, declaring only LIB_FILESYS. It worked
while the shell held `string.lib`; once the shell was evicted the loader released the
library, edit's next call reloaded it at refcount 0, and those pages could never be
freed again -- a leak for the rest of the session, visible in `pool` as a library
nobody owns. Nothing in the build could see it: the entry is just an address.

The map is built from the kernel's own tables (`libJumpLo` for the entries in call
order, `libEntryCount` for the per-library counts) and the ids from task-header.inc,
so adding a library or a call makes this gate follow automatically. If the tables and
the counts disagree it fails rather than guess.

A task's sources are its own file plus the `.import source` closure, so an include
that makes the call is attributed to the task that ships it.

Libraries get the stricter rule: a library calls NO library entry at all. A library
has no libMask (it cannot declare anything), so any call it makes into another library
is exactly the undeclared call above, made on behalf of whichever task happens to be
running -- `fswrite.lib`'s rename once called `kStrlen` and `time.lib` called
`kByteToHex`, and `rename` or a `musedit` save loaded `string.lib` with no owner. The
libraries are read from tools/tasks.json (kind "lib"), with their include closure.

Exit 1 on a violation, 0 when every task declares what it calls and no library calls
a library.
"""

import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gordon_facts as gf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TASKS = os.path.join(ROOT, "src", "tasks")

COMMENT_RE = re.compile(r"//.*$")
IMPORT_RE = re.compile(r'\.import\s+source\s+"([^"]+)"', re.IGNORECASE)
MASK_RE = re.compile(r"^\s*\.word\s+.*\bLIB_", re.MULTILINE)


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


def strip_comments(text):
    return "\n".join(COMMENT_RE.sub("", line) for line in text.splitlines())


def lib_ids():
    """id -> LIB_* name (without the LIB_ prefix), from task-header.inc."""
    try:
        ids = gf.lib_ids(root=ROOT)
    except gf.FactsError as exc:
        sys.exit("check-lib-declares: %s" % exc)
    return {value: name[4:] for name, value in ids.items()}


def entry_to_lib():
    """entry symbol -> library id, from libJumpLo and libEntryCount."""
    try:
        ids = gf.lib_ids(root=ROOT)
        tables = gf.lib_tables(root=ROOT)
    except gf.FactsError as exc:
        sys.exit("check-lib-declares: %s" % exc)
    return {row.entry: ids[row.library] for row in tables.call_rows}


def sources(path, seen=None):
    """The task's own file plus its .import source closure."""
    seen = seen if seen is not None else []
    path = os.path.abspath(path)
    if path in seen:
        return seen
    seen.append(path)
    for name in IMPORT_RE.findall(read(path)):
        child = os.path.join(os.path.dirname(path), name.replace("/", os.sep))
        if os.path.exists(child):
            sources(child, seen)
    return seen


def declared_libs(text, name_to_id):
    ids = set()
    for line in text.splitlines():
        if MASK_RE.match(line):
            for bit in re.findall(r"LIB_([A-Z0-9_]+)", line):
                if bit == "COUNT":
                    continue
                if bit not in name_to_id:
                    sys.exit("check-lib-declares: unknown LIB_%s in a libMask" % bit)
                ids.add(name_to_id[bit])
    return ids


def main():
    names = lib_ids()
    name_to_id = dict((v, k) for k, v in names.items())
    entries = entry_to_lib()

    files = []
    for dirpath, _dirnames, filenames in os.walk(TASKS):
        for f in filenames:
            if f.lower().endswith(".asm"):
                files.append(os.path.join(dirpath, f))
    files.sort()

    bad = []
    checked = 0
    for task in files:
        own = read(task)
        if "HDR_MAGIC" not in own:
            continue                       # an include, not a task
        checked += 1
        declared = declared_libs(own, name_to_id)
        required = {}
        for src in sources(task):
            code = strip_comments(read(src))
            for entry, lib in entries.items():
                if re.search(r"\b" + entry + r"\b", code):
                    required.setdefault(lib, set()).add(entry)
        missing = sorted(set(required) - declared)
        for lib in missing:
            bad.append("%s: calls %s but does not declare LIB_%s"
                       % (os.path.relpath(task, ROOT).replace(os.sep, "/"),
                          ", ".join(sorted(required[lib])), names[lib]))

    try:
        manifest = gf.manifest_tasks(root=ROOT)
    except gf.FactsError as exc:
        sys.exit("check-lib-declares: %s" % exc)
    libs = sorted(e["source"] for e in manifest if e.get("kind") == "lib")
    for lib_src in libs:
        calls = set()
        for src in sources(os.path.join(ROOT, lib_src)):
            code = strip_comments(read(src))
            for entry in entries:
                if re.search(r"\b" + entry + r"\b", code):
                    calls.add(entry)
        if calls:
            bad.append("%s: a library calls library entries %s -- a library cannot "
                       "declare a library, so the callee would load with no owner"
                       % (lib_src, ", ".join(sorted(calls))))

    for line in bad:
        print("FAIL " + line)
    if bad:
        print("lib declares: %d violation(s)" % len(bad))
        return 1
    print("lib declares: OK (%d tasks, %d libraries, %d entries; no library calls a "
          "library)" % (checked, len(names), len(entries)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
