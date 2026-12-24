"""`compact check` reports on the REU filesystem and writes nothing.

Two images, each booted from a copy: one with a deleted file (so there is
something to reclaim and something to count), and one deliberately corrupted the
way a crash can leave it -- an entry whose data offset sits below the packed
size, which is the invariant Pass 2 relies on. `compact check` runs at the shell
in each, and after the session closes the filesystem half of the image copy VICE
wrote is compared byte for byte with the image it booted. A check that moved or
rewrote anything would show up there, which is the point of the command.
The expected figures are computed on the host from the same directory the
command reads: a live entry is a file, a tombstoned entry with a size is a
deleted one, and the reclaimable bytes are nextFreeOffset minus the packed size.

    python tests/vice/shell-fscheck.py --image temp/REU-x.bin

The session boots copies, so the image you name is never modified.
"""
import shutil
import sys
import time

from vicetest import ROOT, Session, arg_parser   # puts tools/ on sys.path
import reufs

a = arg_parser(__doc__, "vice-shell-fscheck.txt").parse_args()
work = ROOT / "temp" / "fscheck"
work.mkdir(parents=True, exist_ok=True)
fails = []


def check(tag, ok, detail=""):
    print("%-56s %s%s" % (tag, "ok" if ok else "FAIL",
                          "" if ok or not detail else " -- " + detail), flush=True)
    if not ok:
        fails.append(tag)


def fs_region(path):
    """The part of an image the filesystem owns: the directory page followed by
    the data region the header declares a capacity for. Everything above that is
    task workspace (cleared and written every time a task is spawned), which the
    running system touches whatever the command does."""
    data = open(path, "rb").read()
    cap = (data[reufs.DIR_BASE + reufs.H_CAPACITY]
           | (data[reufs.DIR_BASE + reufs.H_CAPACITY + 1] << 8)
           | (data[reufs.DIR_BASE + reufs.H_CAPACITY + 2] << 16))
    return bytes(data[reufs.DIR_BASE:reufs.DATA_BASE + cap])


def run(image, tag):
    """Boot `image`, run `compact check`, return (screen lines, image bytes the
    session left behind)."""
    a.image = str(image)
    a.out = str(work / ("%s.txt" % tag))
    s = Session(a)
    try:
        s.cmd("compact check", 10)
        s.snap(tag, 6)
        lines = [l for l in s.screen() if l.strip()]
    finally:
        s.close()
    time.sleep(1)                   # let VICE exit and flush the image it wrote
    left = fs_region(s.image)
    return lines, left


# --- the image a check should report on: one file deleted ---
healthy = work / "healthy.bin"
shutil.copyfile(a.image, healthy)
img = reufs.ReuImage(healthy)
victim = img.find("/gordonos/basic.tsk") or img.entries()[0]
victim_path = img._entry_name(victim)
img.delete(victim_path, force=True)
try:
    img.mkdir("music")
except reufs.FsError:
    pass
img.put("music/song", b"1234567", overwrite=True)
img.mkdir("gone")
img.rmdir("gone")
img.save()
want_files = len(img.entries())               # live files + live directories
want_dead = sum(1 for slot in range(1, reufs.SLOT_COUNT)
                if img.data[reufs.DIR_BASE + slot * reufs.ENTRY_SIZE] & 0x80)
want_reclaim = img.next_free - sum(e.size for e in img.entries())
before = fs_region(healthy)
print("healthy image: deleted %s, expecting %d files, %d deleted, $%06x reclaimable"
      % (victim_path, want_files, want_dead, want_reclaim), flush=True)

lines, left = run(healthy, "healthy")
text = " | ".join(lines[-4:])
check("reports fs ok with the file count",
      "fs ok: %d files, %d deleted" % (want_files, want_dead) in text, text)
check("reports the reclaimable bytes",
      "reclaimable: $%06x" % want_reclaim in text, text)
check("left the filesystem byte-identical", left == before)

# --- the image a check must diagnose: an entry pointing below the packed size ---
corrupt = work / "corrupt.bin"
shutil.copyfile(healthy, corrupt)
img = reufs.ReuImage(corrupt)
bad = img.corrupt_offset("music/song", 0)
img.save()
before = fs_region(corrupt)
print("corrupt image: %s moved to offset 0 (slot %d)" % (bad.name, bad.slot), flush=True)

lines, left = run(corrupt, "corrupt")
text = " | ".join(lines[-4:])
check("names the corrupt slot", "? fs corrupt at slot %d" % bad.slot in text, text)
check("left the corrupt filesystem byte-identical", left == before)

print("compact check: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
sys.exit(1 if fails else 0)
