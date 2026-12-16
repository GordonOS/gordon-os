% arith.pl -- the integers: 13-bit INT cells and 32-bit LONG cells, is/2 and comparisons.
fact(0, 1).
fact(N, F) :- N > 0, N1 is N - 1, fact(N1, F1), F is N * F1.
double(X, Y) :- Y is X * 2.
nth(1, [H|_], H).
nth(N, [_|T], X) :- N > 1, N1 is N - 1, nth(N1, T, X).
