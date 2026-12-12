"""The broad VICE session: shell commands, every library, sprites through display
changes and a background scroll, sidplay, the games, the big tasks and basic.

    python tests/vice/session.py --image temp/REU-x.bin [--prg ... --sym ...] [--out ...]

Run it on two builds and diff the logs: pool addresses differ when the pool moves,
and where a "?" or a partly drawn line falls depends on timing; anything else is a
change in behaviour. The "--" lines are direct probes and should read True.
"""
import time

from vicetest import Session, arg_parser, DEL, RETURN

a = arg_parser(__doc__, "vice-session.txt").parse_args()
s = Session(a)
S = s.S
try:
    t0 = s.peek("tickCount" if "tickCount" in S else "tickCountByte")[0]
    time.sleep(1.0)
    t1 = s.peek("tickCount" if "tickCount" in S else "tickCountByte")[0]
    s.note("tickCount advances: %s" % (((t1 - t0) & 0xFF) > 20))
    s.cmd("ver"); s.snap("ver", 3)
    s.cmd("pool", 3); s.snap("pool at boot", 8)
    s.cmd("ps", 2.5); s.snap("ps", 6)
    s.cmd("dir *.mus", 3); s.snap("dir *.mus", 10)
    s.cmd("copy logo320.bnr t.bnr", 4); s.cmd("dir t.bnr", 3); s.snap("copy + dir t.bnr", 3)
    s.cmd("del t.bnr", 3); s.snap("del", 2)
    s.keys(list("verx") + [DEL, RETURN]); time.sleep(1.5); s.snap("verx DEL RETURN (line editor)", 3)
    s.cmd("time", 2); s.snap("time (time.lib)", 2)
    s.cmd("ipctest", 6); s.snap("ipctest (ipc.lib)", 4)
    s.cmd("fstest", 8); s.snap("fstest", 4)
    s.cmd("ws", 4); s.snap("ws", 3)

    # sprites: display changes drive sprInstall, rasterCommit publishes
    s.cmd("run sprdemo", 5)
    ok = s.focus(2)
    f0 = s.peek("sprFrameCount")[0]; x0 = s.rd(0xD000, 16); en = s.rd(0xD015)[0]
    time.sleep(1.0)
    f1 = s.peek("sprFrameCount")[0]; x1 = s.rd(0xD000, 16)
    s.note("sprdemo displayed (focus %s): $D015=%02x, frames advance %s, sprites move %s"
           % (ok, en, ((f1 - f0) & 0xFF) > 20, x0 != x1))
    # the frame counter counts frames: 50.1 Hz against the 59.2 Hz tick, ~0.85
    tick = "tickCount" if "tickCount" in S else "tickCountByte"
    f0 = s.peek("sprFrameCount")[0]; t0 = s.peek(tick)[0]
    time.sleep(1.5)
    f1 = s.peek("sprFrameCount")[0]; t1 = s.peek(tick)[0]
    ratio = ((f1 - f0) & 0xFF) / float(max(1, (t1 - t0) & 0xFF))
    s.note("frame counter per tick: %.2f (a frame is 0.85 ticks): %s" % (ratio, 0.75 < ratio < 0.95))
    # the hand-over: fine-scroll and 38-column/24-row bits never reach the next owner
    s.poke(0xD011, [0x3D])                      # Y fine scroll 5
    s.poke(0xD016, [0xC3])                      # 38 columns, X fine scroll 3
    s.focus(1)
    d011, d016 = s.rd(0xD011)[0] & 0x7F, s.rd(0xD016)[0] & 0x1F
    s.note("after a display switch: $D011 low bits $%02X, $D016 $%02X: %s"
           % (d011, d016, d011 == 0x3B and d016 == 0x08))
    s.note("shell displayed: $D015=%02x sprLiveOwner=%02x" % (s.rd(0xD015)[0], s.peek("sprLiveOwner")[0]))
    # background scroll: a long dir while sprdemo holds the display
    s.keys(list("dir") + [RETURN]); time.sleep(0.3)
    s.focus(2)
    time.sleep(6)
    s.focus(1)
    s.snap("dir scrolled in the background, then shown", 12)
    s.focus(2)
    s.note("sprdemo back in front: $D015=%02x" % s.rd(0xD015)[0])
    s.focus(1)
    s.cmd("kill 2", 3); s.snap("kill sprdemo", 3)

    # SID: sidplay writes the player's block; kSidPlay sleeps on tickCount
    blk = S["SID_POS_BLOCK"] if "SID_POS_BLOCK" in S else S["sidPosBlock"]
    s.cmd("run sidplay commodo", 3)
    b0 = s.rd(blk, 8); time.sleep(1.5); b1 = s.rd(blk, 8)
    s.note("SID block changes while playing: %s" % (b0 != b1))
    s.cmd("ps", 3); s.snap("ps with sidplay", 6)
    s.cmd("kill 2", 2); s.cmd("sidrst", 2)
    s.cmd("pool", 3); s.snap("pool after sidplay", 8)

    # games and big tasks; each is killed from the shell
    for task, wait in (("gortris", 6), ("grknoid", 6)):
        s.cmd("run " + task, wait); s.focus(1); s.cmd("ps", 3); s.snap("ps with " + task, 8)
        s.cmd("kill 3", 2); s.cmd("kill 2", 3); s.snap(task + " killed", 3)
    s.cmd("run fpdemo", 5); s.focus(1); s.cmd("kill 2", 3); s.snap("fpdemo", 3)
    s.cmd("run grview hires", 6); s.focus(1); s.cmd("kill 2", 3); s.snap("grview hires", 3)
    s.cmd("pool", 3); s.snap("pool after the big tasks", 8)
    s.note("task states at the end: %s" % s.task_states())
finally:
    s.close()
