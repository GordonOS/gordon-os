#!/usr/bin/env python3
"""prolog-oracle.py -- regenerate a corpus .expected file with a host Prolog.

    python tools/prolog-oracle.py tests/prolog/lists            # print the answers
    python tools/prolog-oracle.py --write tests/prolog/lists    # rewrite lists.expected
    python tools/prolog-oracle.py --write --all                 # every case in the folder

The corpus format is tests/prolog/README.md. This is a development tool that needs
SWI-Prolog (`swipl`) or Trealla (`tpl`) on the PATH; the answers it writes are committed,
so the tests never need a host Prolog.

The driver it runs (written into a temp file) consults the `.pl` file, reads the `.q`
file as a sequence of terms -- one per line, so each must end in `.` -- calls each goal
and prints its answer: the named, bound variables as `Name = Value` joined by `, `,
then `.`; `true.` for a goal with no bindings; `false.` when it fails. Values are
`writeq` output, and the first solution is the only one asked for.
"""
import os
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORPUS = os.path.join(ROOT, "tests", "prolog")

DRIVER = r'''
main :-
    current_prolog_flag(argv, [Pl, Q]),
    consult(Pl),
    open(Q, read, S),
    loop(S),
    close(S),
    halt.

loop(S) :-
    read_term(S, Goal, [variable_names(VNs)]),
    (  Goal == end_of_file
    -> true
    ;  answer(Goal, VNs),
       loop(S)
    ).

answer(Goal, VNs) :-
    (  catch(Goal, E, (write('? '), writeq(E), nl, fail)) ->
       pairs(VNs, Ps),
       (  Ps == []
       -> write(true)
       ;  print_pairs(Ps)
       ),
       write('.')
    ;  write(false),
       write('.')
    ),
    nl.

pairs([], []).
pairs([P|Vs], Ps) :-
    (  want(P)
    -> Ps = [P|Rs]
    ;  Ps = Rs
    ),
    pairs(Vs, Rs).

want(N=V) :-
    \+ sub_atom(N, 0, 1, _, '_'),
    \+ var(V).

print_pairs([P]) :-
    write_pair(P).
print_pairs([P|Ps]) :-
    Ps \== [],
    write_pair(P),
    write(', '),
    print_pairs(Ps).

write_pair(N=V) :-
    write(N),
    write(' = '),
    writeq(V).
'''

PROLOGS = [
    ("swipl", lambda drv, pl, q: ["swipl", "-q", "-s", drv, "-g", "main", "-t", "halt",
                                  "--", pl, q]),
    ("tpl", lambda drv, pl, q: ["tpl", "-q", "-s", drv, "--", pl, q]),
]


def find_prolog():
    for exe, command in PROLOGS:
        if shutil.which(exe):
            return exe, command
    sys.exit("prolog-oracle: no host Prolog on the PATH -- install SWI-Prolog (swipl) "
             "or Trealla (tpl); the committed .expected files are what the tests use")


def case_stems(args):
    if "--all" in args:
        return sorted(os.path.join(CORPUS, f[:-2]) for f in os.listdir(CORPUS)
                      if f.endswith(".q"))
    stems = []
    for a in args:
        if a.startswith("-"):
            continue
        stem = a
        if not os.path.exists(stem + ".q") and os.path.exists(os.path.join(CORPUS, a + ".q")):
            stem = os.path.join(CORPUS, a)
        if not os.path.exists(stem + ".q") or not os.path.exists(stem + ".pl"):
            sys.exit("prolog-oracle: %s has no .pl and .q pair" % a)
        stems.append(stem)
    return stems


def answers(exe, command, stem):
    """The host Prolog's answer lines for one corpus case."""
    with tempfile.TemporaryDirectory() as tmp:
        drv = os.path.join(tmp, "driver.pl")
        with open(drv, "w", encoding="ascii") as fh:
            fh.write(DRIVER)
        cmd = command(drv, os.path.abspath(stem + ".pl"), os.path.abspath(stem + ".q"))
        r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit("prolog-oracle: %s failed (%d):\n%s%s"
                 % (exe, r.returncode, r.stdout, r.stderr))
    return [l.rstrip() for l in r.stdout.splitlines() if l.strip()]


def main():
    args = sys.argv[1:]
    write = "--write" in args
    stems = case_stems(args)
    if not stems:
        sys.exit("prolog-oracle: name a corpus case (.pl and .q), or --all")
    exe, command = find_prolog()
    for stem in stems:
        got = answers(exe, command, stem)
        name = os.path.basename(stem)
        if write:
            with open(stem + ".expected", "w", encoding="ascii", newline="\n") as fh:
                fh.write("".join(l + "\n" for l in got))
            print("%-8s %d answers written with %s" % (name, len(got), exe))
        else:
            print("%s:" % name)
            for l in got:
                print("  " + l)
    return 0


if __name__ == "__main__":
    sys.exit(main())
