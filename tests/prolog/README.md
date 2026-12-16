# The Prolog corpus

What "correct" means for the Prolog interpreter, in files: a program, the queries asked
of it, and the answers it must print. `tests/py65/prolog_corpus.py` runs every case
through the built `prolog.tsk` under py65; `tools/prolog-oracle.py` regenerates an
`.expected` from a host Prolog on a workstation, so CI needs no host Prolog.

## The files

```
tests/prolog/lists.pl        the program: one clause per line, `%` comments allowed
tests/prolog/lists.q         the queries: one goal per line, each ended by `.`
tests/prolog/lists.expected  the answers: one line per query, in the same order
```

A blank line or a `%` comment line in the `.pl` or `.q` file is ignored by the runner.

A case is answered by **typing its clauses at the prompt, then its queries**: a typed
goal is always *asked* (so a fact can be queried and asserted alike), so the runner
types each clause line as `assert(Clause)` -- `assert((Head :- Body))` for a rule -- and
then each `.q` line as it stands. A query may `load/1` one of the sample programs the
image holds (`src/prolog/*.pl`): the runner gives the session those files, encoded as
`tools/build-reu.ps1` seeds them -- the `samples` case has no clauses of its own and
asks the samples what their header comments suggest.
The answer line printed for each query is compared
with the matching `.expected` line.

**An empty `.expected` file means the case is not answered yet.** The runner skips it
and reports how many cases it ran, so the corpus grows one case at a time: a case is
filled in by the step that makes it pass, never before it does.

## The answer format

One line per query, the first solution only:

| Answer | Text |
|---|---|
| bindings | `X = bob`, several joined by `, `: `X = bob, Y = 2`, then `.` |
| a goal with no bindings | `true.` |
| a goal that fails | `false.` |

The values are written in `writeq` form: an atom that is a plain lowercase word is bare
(`bob`), an atom that is not is quoted (`'hello world'`), a list is `[1,2,3]`, a
compound is `f(a,b)`, and a negative number is `-7`.

**Answers in the corpus are ground.** A query whose answer still holds an unbound
variable is not in the corpus: how an unbound variable is named in an answer is the
interpreter's own business, and a host Prolog names variables too differently to compare.

## Regenerating an `.expected` file

With SWI-Prolog (`swipl`) or Trealla (`tpl`) on the machine:

```powershell
python tools/prolog-oracle.py tests/prolog/lists              # print the answers
python tools/prolog-oracle.py --write tests/prolog/lists      # rewrite lists.expected
python tools/prolog-oracle.py --write --all                   # every case in this folder
```

The oracle consults the `.pl` file, reads the `.q` file as a sequence of Prolog terms
(one per line, so each must end in `.`), calls each goal and prints its answer in the
format above. It is a development tool: the answers it writes are committed, and the
runner compares against the committed file, so a change in the interpreter cannot pass
the corpus by moving the expectations.

The oracle's answers have to agree with the interpreter's answer *choice* as well: both
take the first solution of the first clause that succeeds, in file order, so a case
whose first solution depends on clause ordering is only in the corpus when the
interpreter's ordering is the same one (it is: clauses are tried top to bottom, left to
right).
