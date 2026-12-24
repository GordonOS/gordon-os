"""check-smoke-golden.py -- the smoke goldens' `dir` figures against the seeded image.

`tests/vice/smoke.py` and `tests/vice/smoke-quick.py` record the screen after each
step and compare the whole log with `tests/vice/golden/smoke.txt` and
`tests/vice/golden/smoke-quick.txt`; that comparison needs an emulator. So a change
that adds or removes a seeded file -- a new tune, a new command -- moves the
`N file(s) $xxxx free` footer of a `dir` step in either golden, and nothing says so
until the nightly or main-branch VICE run. Without --golden this checks both the
nightly golden and the quick golden (when present) against the image.

This gate checks the same two facts without an emulator, from the tracked image and
the golden alone:

  * every `dir <pattern>` step's count is the number of visible entries in the REU
    image that the pattern matches (the wildcard is `*` any run and `?` any single
    character, and a hidden entry is left out, as `dir` does and `dir /h` does not);
  * the `$xxxxxx free` figure is the image's own free space (`capacity - nextFree`);
  * a count that the step AFTER a `dir` still shows on screen -- the session does
    not clear between steps, so the footer carries -- is the one it printed.

Run with no arguments, or with --image / --golden to point at another pair. Exit 0
on agreement; 1 with one line per difference.
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
import reufs  # noqa: E402

COUNT = re.compile(r"^\s*(\d+) file\(s\) \$([0-9a-f]{6}) free\s*$")
STEP = re.compile(r"^== (.*)$")


def wildcard(name, pattern):
    """Match `name` against a `dir` pattern: `*` any run, `?` any one character.

    string.lib's kStrcmp in wildcard mode does the matching on the machine; this is
    the same two wildcards and nothing else (no character classes)."""
    def go(i, j):
        while i < len(pattern):
            c = pattern[i]
            if c == "*":
                while i + 1 < len(pattern) and pattern[i + 1] == "*":
                    i += 1
                if i + 1 == len(pattern):
                    return True
                for k in range(j, len(name) + 1):
                    if go(i + 1, k):
                        return True
                return False
            if j >= len(name):
                return False
            if c != "?" and c != name[j]:
                return False
            i += 1
            j += 1
        return j == len(name)
    return go(0, 0)


def steps(text):
    """(tag, [screen lines]) for every `== tag` step of the golden."""
    out, tag, lines = [], None, []
    for line in text.splitlines():
        m = STEP.match(line)
        if m:
            if tag is not None:
                out.append((tag, lines))
            tag, lines = m.group(1), []
        elif tag is not None:
            lines.append(line[3:] if line.startswith("   ") else line)
    if tag is not None:
        out.append((tag, lines))
    return out


def check(image_path, golden_path):
    image = reufs.ReuImage(image_path)
    visible = [e.name for e in image.entries() if not e.hidden]
    root_visible = [e.name for e in image.entries(parent=0) if not e.hidden]
    free = image.free
    problems = []
    last = None                      # the footer the previous dir step printed
    for tag, lines in steps(golden_path.read_text(encoding="utf-8")):
        counts = [COUNT.match(l) for l in lines]
        counts = [m for m in counts if m]
        if tag.startswith("dir "):
            words = [w for w in tag[4:].split() if w not in ("/w", "/p", "/h")]
            pattern = "*"
            names = root_visible
            path = None
            if len(words) >= 2:
                path, pattern = words[0], words[1]
            elif len(words) == 1:
                w = words[0]
                if "/" in w or w == ".":
                    path = w
                else:
                    pattern = w
            if path is not None:
                try:
                    slot = image._resolve_dir(path)
                except reufs.FsError:
                    slot = None
                if slot is None:
                    problems.append("step '%s': path '%s' is not a directory "
                                    "in the image" % (tag, path))
                    continue
                names = [e.name for e in image.entries(parent=slot)
                         if not e.hidden]
            want = sum(1 for n in names if wildcard(n, pattern))
            for m in counts:
                got, shown_free = int(m.group(1)), int(m.group(2), 16)
                if got != want:
                    problems.append("step '%s': golden says %d file(s), the image "
                                    "matches %d visible entries of '%s'"
                                    % (tag, got, want, pattern))
                if shown_free != free:
                    problems.append("step '%s': golden says $%06x free, the image "
                                    "has $%06x" % (tag, shown_free, free))
                last = got
        elif counts:
            for m in counts:
                got = int(m.group(1))
                if last is None:
                    problems.append("step '%s': a file(s) footer with no dir step "
                                    "before it" % tag)
                elif got != last:
                    problems.append("step '%s': the footer still shows %d file(s), "
                                    "the dir step printed %d" % (tag, got, last))
    if not last:
        problems.append("no dir step with a file(s) footer in %s" % golden_path)
    return problems, len(visible), free


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--image", default=str(ROOT / "reu" / "REU.bin"))
    ap.add_argument("--golden", default=None,
                    help="check one golden (default: smoke.txt and smoke-quick.txt)")
    a = ap.parse_args(argv)
    if a.golden:
        targets = [Path(a.golden)]
    else:
        targets = [ROOT / "tests" / "vice" / "golden" / "smoke.txt"]
        quick = ROOT / "tests" / "vice" / "golden" / "smoke-quick.txt"
        if quick.is_file():
            targets.append(quick)
    all_problems = []
    for golden in targets:
        problems, n, free = check(Path(a.image), golden)
        if problems:
            all_problems.extend("%s: %s" % (golden.name, p) for p in problems)
        else:
            print("smoke golden %s: the dir figures match the image (%d visible "
                  "entries, $%06x free)" % (golden.name, n, free))
    if all_problems:
        for p in all_problems:
            print("FAIL  " + p)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
