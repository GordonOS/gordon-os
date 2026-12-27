"""A self-evicted load failure is reported, never silent.

    python tests/vice/loader-error.py --image temp/REU-lerr.bin [...]

The shell is evicted to make room for a large task whose instance buffer cannot
then be allocated from a fragmented data heap. The loader parks the error for
the shell's cold restart, and the shell prints the normal `? instance heap full`
instead of returning to a bare prompt. Two cases are checked on the same boot:
grchess (dataSize 255) and prolog (dataSize 128).

The heap is fragmented deterministically through the kernel's own variables:
no free-list entries, no dead slot with a buffer, and less than the requested
size left above dataHeap -- while the total free space would be enough for the
request if it were contiguous.

Exits 1 on the first mismatch.
"""
import sys
import time

from vicetest import Session, arg_parser

TA_ALIVE = 1
TA_SWAPPED = 4

a = arg_parser(__doc__, "vice-loader-error.txt").parse_args()
s = Session(a)
fails = 0


def check(tag, ok, detail=""):
    global fails
    print("%-58s %s%s" % (tag, "ok" if ok else "FAIL",
                          "" if ok or not detail else " -- " + detail), flush=True)
    if not ok:
        fails += 1


def fragment(need):
    """Make the next spawn of `need` bytes fail: shrink dataHeap to less than
    `need` and clear the recyclable buffers that could satisfy it."""
    S = s.S
    end = s.rd(S["dataHeapEnd"], 2)
    end = end[0] | (end[1] << 8)
    ptr = (end - 64) & 0xFFFF
    s.poke(S["dataHeap"], [ptr & 0xFF, ptr >> 8])
    slots = S["totalTasks"] - S["taskState"]
    for slot in range(slots):
        if slot == 1:
            continue                    # the shell's own live buffer stays
        s.poke(S["taskDataSize"] + slot, [0])
        s.poke(S["taskDataPtrLo"] + slot, [0])
        s.poke(S["taskDataPtrHi"] + slot, [0])
    for i in range(4):
        s.poke(S["freeListSize"] + i, [0])


def lines():
    return [l for l in s.screen() if l.strip()]


def last_error_and_prompt():
    ls = lines()
    return (any("? instance heap full" in l for l in ls), any(">" in l for l in ls[-3:]), ls[-6:])


try:
    s.cmd("ver", 2)
    # --- grchess: 255-byte instance, needs the shell's pool pages evicted ---
    fragment(255)
    s.cmd("run grchess", 7)
    time.sleep(1)
    seen, prompt, tail = last_error_and_prompt()
    states = s.task_states()
    check("grchess under a fragmented heap prints ? instance heap full",
          seen, " | ".join(tail))
    check("the shell is alive and back at its prompt", states[1] == TA_ALIVE and prompt,
          "states=%r" % states)
    check("grchess left no task alive", not any(st == TA_ALIVE for i, st in enumerate(states) if i > 1),
          "states=%r" % states)
    check("the pending error was consumed", s.peek("dlPendingErr")[0] == 0,
          "dlPendingErr=%02X" % s.peek("dlPendingErr")[0])
    s.snap("after grchess heap-full", 6)

    # --- prolog: 128-byte instance, also pinned so it must evict the shell ---
    fragment(128)
    s.cmd("run prolog", 8)
    time.sleep(1)
    seen, prompt, tail = last_error_and_prompt()
    states = s.task_states()
    check("prolog under a fragmented heap prints ? instance heap full",
          seen, " | ".join(tail))
    check("the shell is alive and back at its prompt after prolog",
          states[1] == TA_ALIVE and prompt, "states=%r" % states)
    check("prolog left no task alive", not any(st == TA_ALIVE for i, st in enumerate(states) if i > 1),
          "states=%r" % states)
    check("the pending error was consumed (prolog)", s.peek("dlPendingErr")[0] == 0,
          "dlPendingErr=%02X" % s.peek("dlPendingErr")[0])
    s.snap("after prolog heap-full", 6)
finally:
    s.close()

s.note("%d failure(s)" % fails)
sys.exit(1 if fails else 0)
