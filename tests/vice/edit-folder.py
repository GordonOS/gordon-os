"""Saving in a folder: edit's grown save and write-as stay in the task cwd (the shell cwd)."""
import shutil, subprocess, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import vicetest  # noqa: E402

RETURN, STOP = vicetest.RETURN, 0x83

def main():
    args = vicetest.arg_parser("edit folder", "vice-edit-folder.log").parse_args()
    work = vicetest.ROOT / "temp" / "edit-folder"
    work.mkdir(parents=True, exist_ok=True)
    seeded = work / "seeded.bin"
    shutil.copyfile(args.image, seeded)
    sys.path.insert(0, str(vicetest.ROOT / "tools"))
    import reufs as rf
    img = rf.ReuImage(str(seeded))
    img.put("/music/prog", b"\x01\x02\x03\r\x00", overwrite=True)
    img.save()
    args.image = str(seeded)
    s = vicetest.Session(args)
    fails = []
    def check(tag, ok, got=""):
        print("  %-50s %s  (%r)" % (tag, "ok" if ok else "FAIL", got[-160:]), flush=True)
        if not ok:
            fails.append(tag)
    def scr():
        return "\n".join(s.screen())
    try:
        s.cmd("cd /music", 3)
        check("cd into /music", "/music>" in scr(), scr())
        s.cmd("run edit prog", 8)
        s.keys(list("hello there, this makes the saved file grow") + [RETURN]); time.sleep(2)
        s.keys([STOP, "s"]); time.sleep(3)
        check("grow save reports saved", "saved" in scr(), scr())
        s.keys([STOP, "w"]); time.sleep(0.8)
        s.keys(list("copy") + [RETURN]); time.sleep(3)
        check("write-as reports saved", "saved" in scr(), scr())
        s.keys([STOP]); time.sleep(1.0)
        s.keys(["q"]); time.sleep(3)
        s.cmd("dir /music", 4)
        out = scr()
        check("grown file stays in /music", "prog" in out, out)
        check("write-as lands in /music", "copy" in out, out)
        s.cmd("dir /", 4)
        out = "\n".join(s.screen()[-12:])
        check("no prog in the root", "prog" not in out, out)
        check("no copy in the root", "copy" not in out, out)
    finally:
        s.close()
    print("edit folder: %s" % ("all correct" if not fails else "%d FAILURE(S)" % len(fails)))
    return 1 if fails else 0

if __name__ == "__main__":
    sys.exit(main())
