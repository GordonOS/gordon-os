#!/usr/bin/env python3
"""gen-file-tree.py -- maintain the generated README source-layout table and tree.

The structural facts in README's Source Layout (the folder table and the
directory tree with recursive file counts) are derived from the tracked file
list, so adding or moving files cannot leave the README pointing at a stale
layout. Folder descriptions live in FOLDER_DESCRIPTIONS below; a new top-level
folder must be described there before the gate passes.

Usage:
  python tools/gen-file-tree.py --update   # rewrite README markers
  python tools/gen-file-tree.py -Check     # verify README is current
"""

import argparse
import collections
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
README = ROOT / "README.md"
BEGIN_LAYOUT = "<!-- BEGIN GENERATED:readme.source_layout -->"
END_LAYOUT = "<!-- END GENERATED:readme.source_layout -->"
BEGIN_TREE = "<!-- BEGIN GENERATED:readme.file_tree -->"
END_TREE = "<!-- END GENERATED:readme.file_tree -->"

FOLDER_DESCRIPTIONS = {
    ".github/": "CI workflows, issue/PR templates and contributor instructions",
    ".vscode/": "editor tasks, launch flows, recommended extensions and IntelliSense config",
    "assets/": "sprite, UI, picture, animation and graphics source assets",
    "build/": "generated build output (untracked)",
    "charsets/": "PET/C64 font sources and fonts.map",
    "docs/": "guides, references, screenshots and hardware/tool documentation",
    "music/": "SID tunes (.mus) and right-channel .str pair files",
    "reference/": "third-party sources ported from or measured against",
    "removed/": "source kept for reference",
    "reu/": "the shipped REU images",
    "src/": "kernel, tasks, libraries, C runtime, overlays and Prolog sources",
    "tests/": "py65 tests, VICE sessions, fixtures and test documentation",
    "tools/": "build, gate, generator, test and publish scripts",
}


def tracked_files():
    r = subprocess.run(["git", "-C", str(ROOT), "ls-files", "--cached",
                        "--others", "--exclude-standard"],
                       text=True, capture_output=True, check=True)
    files = sorted({line for line in r.stdout.splitlines() if line})
    return [f for f in files if not f.startswith(".venv/")]


def folder_table(files):
    counts = collections.Counter()
    top_files = 0
    for f in files:
        if "/" in f:
            counts[f.split("/", 1)[0] + "/"] += 1
        else:
            top_files += 1
    lines = ["| Folder | Files | What it holds |", "|---|---:|---|"]
    for folder in sorted(counts):
        desc = FOLDER_DESCRIPTIONS.get(folder)
        if desc is None:
            raise SystemExit("gen-file-tree: add a description for top-level folder %s"
                             % folder)
        lines.append("| `%s` | %d | %s |" % (folder, counts[folder], desc))
    if top_files:
        lines.append("| (root files) | %d | README, licence, changelog, build config |"
                     % top_files)
    return "\n".join(lines)


def directory_tree(files):
    root_files = []
    children = {}
    for f in files:
        parts = f.split("/")
        if len(parts) == 1:
            root_files.append(parts[0])
            continue
        node = children
        for part in parts[:-1]:
            node = node.setdefault(part, {})
        node.setdefault("__files__", []).append(parts[-1])
    totals = {}

    def count(node, prefix):
        total = len(node.get("__files__", []))
        for name, child in node.items():
            if name == "__files__":
                continue
            total += count(child, prefix + (name,))
        totals[prefix] = total
        return total

    count(children, ())
    lines = ["gordon-os/"]
    root_entries = [(n, None) for n in sorted(root_files)]
    entries = [(n, children[n]) for n in sorted(children)] + root_entries

    def emit(entries, prefix, indent):
        for i, (name, child) in enumerate(entries):
            last = i == len(entries) - 1
            conn = "\u2514\u2500\u2500 " if last else "\u251c\u2500\u2500 "
            if child is None:
                lines.append(indent + conn + name)
                continue
            path = prefix + (name,)
            n = totals[path]
            lines.append("%s%s%s/ (%d %s)" % (
                indent, conn, name, n, "file" if n == 1 else "files"))
            sub = [(k, child[k]) for k in sorted(child) if k != "__files__"]
            if sub:
                emit(sub, path, indent + ("    " if last else "\u2502   "))

    emit(entries, (), "")
    return "\n".join(lines)


def render(files):
    return folder_table(files), directory_tree(files)


def replace_block(text, begin, end, body):
    if begin not in text or end not in text:
        raise SystemExit("gen-file-tree: README is missing %s ... %s" % (begin, end))
    a = text.index(begin) + len(begin)
    b = text.index(end, a)
    return text[:a] + "\n" + body + "\n" + text[b:]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--update", action="store_true")
    ap.add_argument("-Check", action="store_true")
    args = ap.parse_args()
    files = tracked_files()
    table, tree = render(files)
    text = README.read_text(encoding="utf-8")
    new = replace_block(text, BEGIN_LAYOUT, END_LAYOUT, table)
    new = replace_block(new, BEGIN_TREE, END_TREE, "```text\n" + tree + "\n```")
    if args.update:
        README.write_text(new, encoding="utf-8")
        print("gen-file-tree: updated README (%d tracked files)" % len(files))
        return 0
    if new != text:
        print("STALE README source layout/file tree -- run tools/gen-file-tree.py --update")
        return 1
    print("gen-file-tree: README layout current (%d tracked files)" % len(files))
    return 0


if __name__ == "__main__":
    sys.exit(main())
