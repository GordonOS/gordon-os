"""Edit loads and saves both text formats: plain ASCII (LF) and screen-coded (CR+NUL)."""
import shutil, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import vicetest  # noqa: E402

RETURN, STOP = vicetest.RETURN, 0x83

def run_one(args, edit_name, put_ascii, put_screen, check_saved):
    work = vicetest.ROOT / "temp" / "edit-ascii"
    work.mkdir(parents=True, exist_ok=True)
    seeded = work / ("seeded-%s.bin" % edit_name.replace(".", "-"))
    shutil.copyfile(args.image, seeded)
    sys.path.insert(0, str(vicetest.ROOT / "tools"))
    import reufs as rf
    img = rf.ReuImage(str(seeded))
    img.put("ascii.cfg", put_ascii, overwrite=True)
    img.put("screen.txt", put_screen, overwrite=True)
    img.save(force=True)
    sub = type(args)(**vars(args))
    sub.image = str(seeded)
    s = vicetest.Session(sub)
    fails = []
    def check(tag, ok, got=""):
        print("  %-50s %s  (%r)" % (tag, "ok" if ok else "FAIL", got[-160:]), flush=True)
        if not ok:
            fails.append(tag)
    try:
        s.cmd("run edit %s" % edit_name, 8)
        out = "\n".join(s.screen())
        check("text displays in the editor", "lpha" in out, out)
        s.keys(list("x")); time.sleep(1)
        s.keys([STOP, "s"]); time.sleep(3)
        check("save reports saved", "saved" in "\n".join(s.screen()), "\n".join(s.screen()))
        s.keys([STOP]); time.sleep(1.0)
        s.keys(["q"]); time.sleep(3)
    finally:
        s.close(keep=True)
    time.sleep(2.0)
    img2 = rf.ReuImage(str(s.image))
    check_saved(img2.get(edit_name, raw=True), check)
    return fails

def main():
    args = vicetest.arg_parser("edit ascii", "vice-edit-ascii.log").parse_args()
    fails = []
    ascii_src = b"alpha=one\nbeta=two\n"
    scr_src = b"\x01\x0c\x10\x08\x01\r\x00\x02\x05\x14\x01\r\x00"
    fails += run_one(args, "ascii.cfg", ascii_src, scr_src, lambda data, check: (
        check("ASCII file saves back as LF text", data.startswith(b"xalpha=one\nbeta=two\n"), repr(data)),
        check("ASCII save writes no CR+NUL", b"\r\x00" not in data, repr(data))))
    fails += run_one(args, "screen.txt", ascii_src, scr_src, lambda data, check: (
        check("screen-coded file keeps CR+NUL format", data.startswith(b"\x18\x01\x0c\x10\x08\x01\r\x00"), repr(data)),
        check("screen-coded save writes no LF newlines", b"\n" not in data, repr(data))))
    # A new file with the optional second argument starts and saves as ASCII.
    work = vicetest.ROOT / "temp" / "edit-ascii"
    work.mkdir(parents=True, exist_ok=True)
    seeded = work / "seeded-scratch.bin"
    shutil.copyfile(args.image, seeded)
    import reufs as rf
    img = rf.ReuImage(str(seeded))
    img.put("ascii.cfg", ascii_src, overwrite=True)
    img.put("screen.txt", scr_src, overwrite=True)
    img.save(force=True)
    sub = type(args)(**vars(args)); sub.image = str(seeded)
    ss = vicetest.Session(sub)
    scratch_fails = []
    try:
        ss.cmd("run edit fresh ascii", 8)
        ss.keys(list("hello") + [RETURN] + list("world"), gap=0.12); time.sleep(1)
        ss.keys([STOP, "s"]); time.sleep(3)
        ok = "saved" in "\n".join(ss.screen()) and "fresh ascii" not in "\n".join(ss.screen())
        print("  %-50s %s  (%r)" % ("scratch ASCII file saves", "ok" if ok else "FAIL", "\n".join(ss.screen())[-160:]), flush=True)
        if not ok: scratch_fails.append("scratch ASCII save")
        ss.keys([STOP]); time.sleep(1.0); ss.keys(["q"]); time.sleep(3)
    finally:
        ss.close(keep=True)
    time.sleep(2.0)
    data = rf.ReuImage(str(ss.image)).get("fresh", raw=True)
    ok = data == b"hello\nworld\n"
    print("  %-50s %s  (%r)" % ("second argument creates ASCII LF text", "ok" if ok else "FAIL", repr(data)), flush=True)
    if not ok: scratch_fails.append("scratch ASCII content")
    fails += scratch_fails
    print("edit ascii: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
