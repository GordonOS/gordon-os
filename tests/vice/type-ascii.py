"""type detects and prints both text formats: plain ASCII and screen-coded CR+NUL."""
import shutil, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import vicetest  # noqa: E402

def main():
    args = vicetest.arg_parser("type ascii", "vice-type-ascii.log").parse_args()
    work = vicetest.ROOT / "temp" / "type-ascii"
    work.mkdir(parents=True, exist_ok=True)
    seeded = work / "seeded.bin"
    shutil.copyfile(args.image, seeded)
    sys.path.insert(0, str(vicetest.ROOT / "tools"))
    import reufs as rf
    img = rf.ReuImage(str(seeded))
    img.put("ascii.txt", b"alpha=one\nbeta=two\n", overwrite=True)
    img.put("screen.txt", b"\x01\x0c\x10\x08\x01\r\x00\x02\x05\x14\x01\r\x00", overwrite=True)
    img.put("big.txt", b"".join(b"line %04d\n" % i for i in range(1500)) + b"ZZZEND\n", overwrite=True)
    img.mkdir("bigdir")
    for i in range(200):
        img.put("bigdir/f%03d" % i, b"x")
    img.save(force=True)
    args.image = str(seeded)
    s = vicetest.Session(args)
    fails = []
    def check(tag, ok, got=""):
        print("  %-50s %s  (%r)" % (tag, "ok" if ok else "FAIL", got[-160:]), flush=True)
        if not ok:
            fails.append(tag)
    try:
        s.cmd("type ascii.txt", 4)
        out = "\n".join(s.screen())
        check("type prints ASCII lowercase correctly", "alpha=one" in out and "beta=two" in out, out)
        s.cmd("type screen.txt", 4)
        out = "\n".join(s.screen())
        check("type still prints screen-code text", "alpha" in out and "beta" in out, out)
        s.cmd("type shell.cfg", 4)
        out = "\n".join(s.screen())
        check("type prints shell.cfg aliases", "ls=dir" in out and "lsh=dir -h" in out and "ll=dir /w" in out, out)
        s.cmd("type path.cfg", 4)
        out = "\n".join(s.screen())
        check("type prints path.cfg search paths", "/gordonos" in out and "/music" in out, out)
        s.cmd("more screen.txt", 4)
        out = "\n".join(s.screen())
        check("more decodes screen-coded text", "alpha" in out and "beta" in out, out)
        s.cmd("grep alpha screen.txt", 4)
        out = "\n".join(s.screen())
        check("grep decodes screen-coded text", "screen.txt:1: alpha" in out, out)
        s.cmd("wc screen.txt", 4)
        out = "\n".join(s.screen())
        check("wc counts decoded screen-coded text", "2 2 13 screen.txt" in out, out)
        s.cmd("more ascii.txt", 4)
        out = "\n".join(s.screen())
        check("more prints ASCII text", "alpha=one" in out and "beta=two" in out, out)
        s.cmd("more big.txt", 2)
        out = "\n".join(s.screen())
        check("more pauses with -- more --", "-- more --" in out, out)
        s.keys([" "]); time.sleep(1.5)
        out = "\n".join(s.screen())
        check("space advances more to the next page", "line 0023" in out or "line 0022" in out, out)
        s.keys(["q"]); time.sleep(1.5)
        out = "\n".join(s.screen())
        check("q exits more back to the prompt", "/>" in out, out)
        # RUN/STOP stops a long type output and a paged dir listing.
        s.cmd("type big.txt", 0.5)
        s.keys([0x83]); time.sleep(1.5)
        out = "\n".join(s.screen())
        check("RUN/STOP stops type output", "/>" in out and "ZZZEND" not in out, out)
        s.cmd("dir /gordonos /p", 3)
        out = "\n".join(s.screen())
        check("dir /p pauses", "press any key to continue" in out, out)
        s.keys([0x83]); time.sleep(2)
        out = "\n".join(s.screen())
        check("RUN/STOP stops paged dir", "/>" in out, out)
        s.cmd("dir /bigdir", 0.1)
        s.keys([0x83]); time.sleep(1.5)
        out = "\n".join(s.screen())
        check("RUN/STOP stops normal dir listing", "/>" in out and "f199" not in out, out)
    finally:
        s.close()
    print("type ascii: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
