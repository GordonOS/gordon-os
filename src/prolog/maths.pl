% maths.pl -- arithmetic: is/2 works on 32-bit integers.
% Try: load(maths).  fact(12, F).  fib(20, F).  gcd(1071, 462, G).  primes(30, P).

fact(0, 1) :- !.
fact(N, F) :- N1 is N - 1, fact(N1, F1), F is N * F1.

% Fibonacci with two accumulators: linear, not exponential
fib(N, F) :- fib(N, 0, 1, F).
fib(0, A, _, A) :- !.
fib(N, A, B, F) :- N1 is N - 1, C is A + B, fib(N1, B, C, F).

gcd(A, 0, A) :- !.
gcd(A, B, G) :- R is A mod B, gcd(B, R, G).

% the primes up to N, by trial division
primes(N, Ps) :- findall(P, (between(2, N, P), prime(P)), Ps).
prime(2) :- !.
prime(P) :- P > 2, P mod 2 =\= 0, \+ has_factor(P, 3).
has_factor(N, F) :- F * F =< N, N mod F =:= 0, !.
has_factor(N, F) :- F * F =< N, F2 is F + 2, has_factor(N, F2).
