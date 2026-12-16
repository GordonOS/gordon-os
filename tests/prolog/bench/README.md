# The Prolog benchmark corpus

The same format as the correctness corpus one folder up ([../README.md](../README.md)):
a program (`NAME.pl`), the queries asked of it (`NAME.q`) and the answers it must
print (`NAME.expected`). `tests/py65/prolog_bench.py` runs every case through the built
`prolog.tsk` under py65, checks the answers, and times each query.

## The cases

| Case | Queries | What it measures |
|---|---|---|
| `nrev` | `nrev_bench(30)`, `nrev_bench(100)` | naive reverse over `app/3`: `n(n+1)/2` append calls and `n+1` `nrev/2` calls. 100 is the largest that fits the 128-frame environment stack (300 is `? stack full`) |
| `queens` | `queens_count(4, K)`, `queens_count(6, K)` | N-queens by permutation and check: the backtracking search, 2 and 4 solutions |
| `fib` | `fib(12, F)`, `trib(20, F)` | `fib/2` is the doubly recursive definition (465 calls, `2*fib(n+1)-1`); `trib/2` is the tail-recursive form with two accumulators (21 calls, constant space). `fib(13)` is `? trail full` -- the trail is 256 entries and records the bindings a query makes (220 of them for `fib(12)`) |
| `fam100` | `desc_count(a00, N)`, `ancestor(a00, a25)` | a 100-fact database (four 25-generation chains) and `ancestor/2`: the clause index, the REU clause file and a recursive query |

## How the time is counted

`prolog_bench.py` reads py65's `processorCycles` at every prompt (`kReadString`), so
the cycles between two prompts are the cycles the query and its answer took in the
interpreter's own instructions. At 1 MHz -- 985,248 cycles a second on a PAL C64 --
the cycles give the seconds. The kernel calls the harness serves in Python (printing)
cost nothing in that count, so the figure is a lower bound.

Where the benchmark's own call count is a formula, the run also prints **LIPS** (logical
inferences a second) from it: `nrev_bench(n)` is `n(n+1)/2 + n + 1` calls, `fib(n)` is
`2*fib(n+1)-1`. The query's setup (`findall` over `between/3`, the `length` check) is
inside the measured time, so that figure is a lower bound too.

## Running

```
python tests/py65/prolog_bench.py            # every case
python tests/py65/prolog_bench.py --quick    # the first query of each case
```

The numbers from a run are recorded in [docs/prolog.md](../../../docs/prolog.md) under
*How fast*.
