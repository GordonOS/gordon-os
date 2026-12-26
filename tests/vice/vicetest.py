"""Shared harness for the scripted VICE sessions in tests/vice.

A session boots a kernel PRG with a COPY of an REU image (the copy is what VICE
writes, so the image you name is never modified), under a scratch VICE config in
temp/vicetest/ (never the user's own vice.ini, which saves its settings on exit).
It drives the machine through the binary monitor (tools/shots.py) and writes a
text log: the screen after each step plus direct probes, so two runs (two kernels,
or before and after a change) can be compared with diff.

Every address a session reads comes from the kernel's symbol file (--sym), so the
sessions follow the layout of whatever build they run against.

Every session boots a machine with TWO SID chips -- a second 6581 at $DE00, the
address a `.mus` + `.str` pair needs -- unless it asks for `second_sid=False`,
which is the one-chip machine the mono fallback is tested on. The command line is
built by `vice_cmd()`, which is also the seam a check can print without starting
the emulator.
"""
import argparse
import importlib.util
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import shots  # noqa: E402

_spec = importlib.util.spec_from_file_location("vd", ROOT / "tools" / "vice-drive.py")
vd = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(vd)

RETURN, DEL, STOP = 0x81, 0x80, 0x83


def arg_parser(description, default_out):
    p = argparse.ArgumentParser(description=description)
    p.add_argument("--image", required=True,
                   help="REU image to boot (built with tools/build-reu.ps1 -Out temp/...); a copy is used")
    p.add_argument("--prg", default=str(ROOT / "build" / "gordon-os.prg"), help="kernel PRG (default: build/)")
    p.add_argument("--sym", default=str(ROOT / "build" / "main.sym"), help="its symbol file (default: build/)")
    p.add_argument("--port", type=int, default=6510, help="binary monitor port (one per concurrent session)")
    p.add_argument("--out", default=str(ROOT / "temp" / default_out), help="log file to write")
    return p


def config_version():
    """The ConfigVersion this VICE expects.

    A scratch config that omits or mismatches ConfigVersion makes VICE raise a
    "no version tag" / "settings are wrong" dialog before it boots, so take the
    version from the emulator in front of us: the user's own config where VICE
    saves it, else the version from `x64sc -version`, else digits in the
    executable path, else no version block at all.
    """
    candidates = []
    appdata = os.environ.get("APPDATA")
    if appdata:
        candidates.append(Path(appdata) / "vice" / "vice.ini")
    candidates += [
        Path.home() / ".config" / "vice" / "vicerc",
        Path.home() / ".vice" / "vicerc",
        Path.home() / ".vice" / "vice.ini",
    ]
    for cfg in candidates:
        if cfg.is_file():
            m = re.search(r"^ConfigVersion=(.+)$", cfg.read_text(errors="replace"), re.M)
            if m:
                return m.group(1).strip()
    try:
        r = subprocess.run([str(vd.resolve_vice()), "-version"],
                           text=True, capture_output=True, timeout=10)
        m = re.search(r"VICE\s+(\d+\.\d+)", (r.stdout or "") + (r.stderr or ""))
        if m:
            return m.group(1)
    except (OSError, subprocess.TimeoutExpired):
        pass
    m = re.search(r"(\d+\.\d+)", str(vd.resolve_vice()))
    return m.group(1) if m else ""


def symbols(path):
    S = {}
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.match(r"\s*\.label\s+(\w+)=\$([0-9a-fA-F]+)", line)
        if m:
            S.setdefault(m.group(1), int(m.group(2), 16))
    return S


SECOND_SID = ("-sidextra", "1", "-sid2address", "0xde00")


def vice_cmd(config, image, port, prg, extra_vice_args=(), second_sid=True):
    """The emulator command line a session runs. Kept separate from Session so a
    check can print it (and assert a flag's position) without starting VICE.

    -sidextra counts EXTRA chips (1 = two in total) and -sid2address is the second
    chip's base. Both must precede the PRG: VICE reads anything after the
    autostart image as a program argument and aborts.
    """
    sid = list(SECOND_SID) if second_sid else ["-sidextra", "0"]
    mon = []
    labels = ROOT / "build-labels" / "gordon-os.vs"
    if labels.is_file():
        mon = ["-moncommands", str(labels)]
    # Base settings mirror the F5 launch flows (.vscode/launch.json):
    # -speed 200, 16MB REU, two SIDs, -moncommands labels when present, and
    # vs64.viceArgs (the ROM search path). Do not add -sounddev dx here: the F5
    # launch does not pass it and VICE 3.9 on Linux rejects it (only the
    # shots.py/vice-drive.py paths pin that flag for their own scratch exits).
    # The scratch config, image copy and binary monitor are session scaffolding
    # so a run never touches the user's image or vice.ini and can be driven by
    # tests/vice scripts.
    return [vd.resolve_vice(), "-config", str(config), "-speed", "200",
            "-reu", "-reusize", "16384", "-reuimage", str(image), "-reuimagerw",
            *shots.rom_args(), *sid, *mon,
            "-binarymonitor", "-binarymonitoraddress", "ip4://127.0.0.1:%d" % port,
            *extra_vice_args, "-autostartprgmode", "1", str(prg)]


class Session:
    def __init__(self, args, extra_vice_args=(), second_sid=True):
        self.S = symbols(args.sym)
        self.out = Path(args.out)
        self.out.parent.mkdir(parents=True, exist_ok=True)
        self.log = []
        work = ROOT / "temp" / "vicetest"
        work.mkdir(parents=True, exist_ok=True)
        image = work / ("run-%d.bin" % args.port)
        shutil.copyfile(args.image, image)
        self.image = image          # the copy VICE writes: what a run left behind
        config = work / "vice.ini"
        v = config_version()
        config.write_text("[C64SC]\n" if not v
                          else "[Version]\nConfigVersion=%s\n\n[C64SC]\n" % v)
        subprocess.Popen(vice_cmd(config, image, args.port, args.prg,
                                  extra_vice_args, second_sid))
        time.sleep(5)
        self.m = None
        for _ in range(60):
            try:
                self.m = shots.Monitor(args.port, timeout=5.0)
                self.m.resume()
                time.sleep(0.5)
                if any("shell" in l for l in vd.screen_text(self.m.mem_get(0x2000, 8000)[1])):
                    return
            except OSError:
                time.sleep(0.5)
        raise SystemExit("VICE did not reach the shell prompt")

    # --- memory ----------------------------------------------------------
    def rd(self, addr, n=1):
        v = self.m.mem_get(addr, n)[1]
        self.m.resume()
        return v

    def peek(self, name, n=1):
        return self.rd(self.S[name], n)

    def poke(self, addr, data):
        self.m.mem_set(addr, bytes(data))
        self.m.resume()

    # --- log -------------------------------------------------------------
    def flush(self):
        self.out.write_text("\n".join(self.log) + "\n")

    def note(self, text):
        self.log.append("-- " + text)
        self.flush()
        print(text, flush=True)

    def screen(self):
        return [l.rstrip() for l in vd.screen_text(self.rd(0x2000, 8000))]

    def snap(self, tag, n=12):
        time.sleep(0.4)
        lines = [l for l in self.screen() if l.strip()]
        self.log.append("== " + tag)
        self.log.extend("   " + l for l in lines[-n:])
        self.flush()
        print("step:", tag, flush=True)

    # --- input -----------------------------------------------------------
    def keys(self, seq, gap=0.15):
        for k in seq:
            self.m.key(k if isinstance(k, int) else shots.screen_code(k))
            time.sleep(gap)

    def cmd(self, text, wait=2.0):
        """Type a command, then RETURN on its own.

        The kernel's key queue holds 16 entries and refuses the 17th, so a command
        typed as one burst while the shell is a moment away can lose its RETURN and
        leave the line unterminated -- every later key then appends to it. Typing the
        text, pausing, and pressing RETURN separately keeps the queue shallow."""
        self.keys(list(text))
        time.sleep(0.25)
        self.keys([RETURN])
        time.sleep(wait)

    def focus(self, task):
        """Switch the display until `task` owns it (what an F-key does)."""
        for scr in range(8):
            self.poke(self.S["kbScreenReq"], [scr])
            time.sleep(0.8)
            if self.peek("kbFocus")[0] == task:
                return True
        return False

    @property
    def slots(self):
        """MAX_TASKS, read off the taskState table's own extent in the symbol file."""
        return self.S["totalTasks"] - self.S["taskState"]

    def task_states(self, n=None):
        return list(self.peek("taskState", self.slots if n is None else n))

    def close(self, keep=False):
        """Close the session, then drop the image copy.

        The copy exists because VICE writes the image it boots; what it holds is the
        filesystem the run left, which is worth having only when the run FAILED -- so
        a passing run deletes it and the caller passes keep=True when it is about to
        report a difference (a run per port, never swept, was 16 MB a session)."""
        try:
            self.m.resume()
            self.m.quit()
        except Exception:
            pass
        self.flush()
        print("wrote", self.out)
        if keep:
            print("kept", self.image)
        else:
            try:
                self.image.unlink()
            except OSError:
                pass
