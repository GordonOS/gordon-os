"""py65 test of the prolog arithmetic (S8), at the console of the built
tasks-out/prolog.bin (tools/py65prolog.py serves the kernel API).

Each line is a query and the line it is answered with. What is checked:

* is/2 over + - * / // mod, unary -, abs and sign, with the precedence of the operator
  table (2 + 3 * 4 is 14);
* the 32-bit range: INT and LONG operands and results, and a result that fits 13 bits
  is the canonical INT -- X is 2 + 3, X == 5 holds; the INT/LONG edges 4095/4096 and
  -4096/-4097; values whose upper word is $0100 or $8000 (plMkNum checks the whole word);
* overflow wraps at 32 bits: 100000 * 100000, 2147483647 + 1, -2147483648 - 1;
* division: // and / truncate toward zero, mod takes the divisor's sign (ISO), with every
  sign combination; a division by zero is an error and the prompt answers again;
* an unbound variable or an atom in an expression is "? bad argument";
* the comparisons =:= =\\= < > =< >= across INT and LONG;
* succ/2 both ways, between/3 generating and testing, length/2 both ways.

Usage: python tests/py65/prolog_arith.py [root]
"""
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.abspath(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools"))

from py65prolog import Session  # noqa: E402

fails = 0


def check(name, cond, detail=""):
    global fails
    print(("ok   " if cond else "FAIL ") + name + ("" if cond else "  -- " + str(detail)))
    if not cond:
        fails += 1


def session(pairs):
    s = Session([q for q, _ in pairs] + ["halt.", "halt."])
    s.run()
    got = [r.strip("\n") for r in s.replies[:len(pairs)]]
    for (q, want), g in zip(pairs, got):
        check("%-40s %s" % (q, want), g == want, "got %r" % g)


session([
    ("X is 2 + 3 * 4.", "X = 14."), ("X is (2 + 3) * 4.", "X = 20."),
    ("X is 10 - 3 - 2.", "X = 5."), ("X is -(5).", "X = -5."), ("X is - 5 + 1.", "X = -4."),
    ("X is abs(-9) + sign(-3) + sign(0) + sign(7).", "X = 9."),
    ("X is 2 + 3, X == 5.", "X = 5."), ("X is 5, X = 5.", "X = 5."),
    ("X is 4095 + 1.", "X = 4096."), ("X is 4096 - 1.", "X = 4095."),
    ("X is -4096 - 1.", "X = -4097."), ("X is -4097 + 1.", "X = -4096."),
    ("X is 100000 + 1.", "X = 100001."), ("X is 65536 * 256.", "X = 16777216."),
    ("X is 16777216 + 0.", "X = 16777216."), ("X is -123456 * 789.", "X = -97406784."),
    ("X is 12 * -3.", "X = -36."),
    ("X is 100000 * 100000.", "X = 1410065408."),
    ("X is 2147483647 + 1.", "X = -2147483648."),
    ("X is -2147483648 - 1.", "X = 2147483647."),
])

session([
    ("X is 7 // 2.", "X = 3."), ("X is -7 // 2.", "X = -3."), ("X is 7 // -2.", "X = -3."),
    ("X is -7 // -2.", "X = 3."), ("X is 7 / 2.", "X = 3."),
    ("X is 7 mod 3.", "X = 1."), ("X is -7 mod 3.", "X = 2."), ("X is 7 mod -3.", "X = -2."),
    ("X is -7 mod -3.", "X = -1."), ("X is 6 mod 3.", "X = 0."), ("X is -6 mod 3.", "X = 0."),
    ("X is 1000000007 mod 97.", "X = 41."), ("X is -1000000007 // 3.", "X = -333333335."),
    ("X is 1 // 0.", "? division by zero"), ("X is 1 mod 0.", "? division by zero"),
    ("X is 2 + 2.", "X = 4."),
    ("X is a + 1.", "? bad argument"), ("X is Y + 1.", "? bad argument"),
    ("X is foo(1).", "? bad argument"),
])

session([
    ("3 =:= 1 + 2.", "true."), ("3 =\\= 3.", "false."), ("1 < 2.", "true."),
    ("2 < 1.", "false."), ("2 > 1.", "true."), ("1 =< 1.", "true."), ("2 >= 3.", "false."),
    ("70000 > 3.", "true."), ("-70000 < 3.", "true."), ("100000 =:= 100000.", "true."),
    ("100000 < 100001.", "true."), ("-5 < -4.", "true."),
    ("X < 3.", "? bad argument"),
])

session([
    ("succ(3, Y).", "Y = 4."), ("succ(X, 4).", "X = 3."), ("succ(X, 65536).", "X = 65535."),
    ("succ(X, 0).", "false."), ("succ(X, Y).", "? bad argument"),
    ("findall(X, between(1, 5, X), L).", "L = [1,2,3,4,5]."),
    ("between(1, 3, 2).", "true."), ("between(1, 3, 4).", "false."),
    ("findall(X, between(3, 1, X), L).", "L = []."),
    ("length([a,b,c], N).", "N = 3."), ("length([], N).", "N = 0."),
    ("length(L, 2).", "L = [_A,_B]."), ("length([a|T], 3).", "T = [_A,_B]."),
    ("findall(N, (length(L, N), N >= 2, !), R).", "R = [2]."),
])

print("FAILS: %d" % fails)
sys.exit(1 if fails else 0)
