"""py65 test of the dungeon.pl sample (src/prolog/), the text adventure, played on the
built tasks-out/prolog.bin with keys typed as a player types them.

What is checked:

* the file loads with every clause (consult answers true.);
* the guardian's question: yes, then a right answer, starts the journey in the dungeon;
* a typed line is read as words, DEL rubbing out a key: moving, a refused move (what is missing is listed),
  entering a place, picking an object up and dropping it (each said), the inventory,
  leaving the place;
* a sentence the game does not know gets its question back, and quit ends the game;
* a wrong answer to the guardian ends the game at once;
* the whole game, to the final boss: every object, both gifts, every location with a
  requirement, the fullest inventory, and the end.

Usage: python tests/py65/prolog_dungeon.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session, KEY_RETURN, DEFAULT_FONTS, sample_files  # noqa: E402

fails = 0
FILES = dict(DEFAULT_FONTS, **sample_files(ROOT))


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def keys_of(commands):
    """The keys a player presses: a letter is its screen code, then SPACE or RETURN;
    '<' stands for DEL."""
    out = []
    for c in commands:
        for ch in c:
            out.append(0x20 if ch == " " else 0x80 if ch == "<" else ord(ch) - 0x60)
        out.append(KEY_RETURN)
    return out


def play(commands, limit=4000000000):
    s = Session(["consult(dungeon).", "start.", "halt.", "halt."], keys=keys_of(commands),
                files=FILES)
    s.run(limit=limit)
    play.transcript = "".join(s.out)        # everything printed, not only the last screen
    text = s.text().replace("\n", "")       # the screen's lines joined: a wrapped line reads whole
    # (the screen holds the last 25 lines: each check looks for text still on it)
    return [r.strip() for r in s.replies], text


got, text = play(["yes", "himself", "go eaxx<<st", "go south", "dance", "quit"])
check("dungeon.pl loads", got[0] == "true.", got[:1])
check("go east, typed with two mistakes rubbed out by DEL: the forest, the wise man in it",
      "you can see :wise man" in text, text[-600:])
check("go south: refused, the missing object listed",
      "you aren't ready for this yet" in text and "* egyptian sword" in text
      and "closed path !" in text, text[-600:])
check("an unknown sentence gets the game's question",
      "warrior, are you trying to say something ?" in text, text[-300:])
check("quit ends the game", "you quit the game" in text, text[-200:])

got, text = play(["yes", "himself", "go east", "go east", "enter house",
                  "pick egyptian sword", "inventory", "drop egyptian sword", "exit", "quit"])
check("enter house: inside, the sword seen", "you're in the house" in text
      and "you can see :egyptian sword" in text, text[-600:])
check("pick: said, and the sword is carried", "you picked up :egyptian sword" in text
      and "- egyptian sword" in text, text[-600:])
check("drop: said", "you dropped :egyptian sword" in text, text[-400:])
check("exit: back out", "you have exit from the house" in text, text[-300:])

got, text = play(["yes", "nobody"])
check("a wrong answer ends the game", "I'll take your soul now" in text
      and got[1].endswith("true."), (text[-300:], got[1:2]))

# --- the whole game, to the final boss ---------------------------------------------------
# Every object picked up, both gifts, every location with a requirement entered, the
# fullest inventory, and the final boss: the longest run the game has.
WALK = [
    "yes", "himself",
    "go east", "go east",                                   # the forest, the village
    "enter house", "pick egyptian sword", "exit",
    "enter guild", "pick warriors", "exit",
    "go west", "go south",                                  # the forest, the temple
    "enter treasure room", "pick egyptian treasure", "exit",
    "go north", "give wise man egyptian treasure",          # the lantern of truth
    "go east", "go north", "pick flower of life",           # the maze
    "go west", "pick phoenix egg", "pick key of earth",     # the forest of giants
    "go east", "go south", "go south",                      # the maze, the village, the mage
    "give mage phoenix egg and flower of life",             # permission and the stick
    "go east", "pick armor", "pick moon symbol",            # the castle
    "enter cave", "pick key of wind", "exit",
    "go west", "go north", "go east",                       # to the mountain of despair
    "enter hut", "pick sword of souls", "pick sun symbol", "exit",
    "go west", "go south", "go south",                      # the underworld
    "pick key of fire", "enter reaper room", "pick flames of regret", "exit",
    "go north", "go north", "go north", "go east",          # the lake
    "enter water hole", "pick key of water", "pick sword of ice and fire", "exit",
    "go west", "go west", "go south",                       # the maze, the giants, the dungeon
    "inventory",
    "go south",                                             # the final boss room
]
got, text = play(WALK, limit=40000000000)
t = play.transcript
check("the walkthrough: both gifts given",
      t.count("Great job warrior, I give you") == 2, t.count("Great job warrior"))
picked = ["egyptian sword", "warriors", "egyptian treasure", "flower of life", "phoenix egg",
          "key of earth", "armor", "moon symbol", "key of wind", "sword of souls", "sun symbol",
          "key of fire", "flames of regret", "key of water", "sword of ice and fire"]
missing = [o for o in picked if "you picked up :" + o not in t]
check("... every object picked up", not missing, missing)
check("... every locked location let in, no move refused, every command understood",
      "aren't ready" not in t and "closed path" not in t
      and "trying to say" not in t and "trying to pick" not in t, t[-800:])
check("... the boss beaten: the end", "you killed the final boss" in t
      and "*end*" in t, t[-600:])
check("... and the game ends by itself, start answering true", got[1].endswith("true."),
      got[1][-80:])

print("FAILS: %d" % fails)
