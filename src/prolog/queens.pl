% queens.pl -- N queens on an N x N board, none attacking another.
% A solution lists each column's queen row. Try: load(queens).  queens(4, Qs).
% (6 queens takes a while at 1 MHz; 8 is a long wait.)

queens(N, Qs) :- numlist(1, N, Ns), perm(Ns, Qs), safe(Qs).

numlist(N, N, [N]) :- !.
numlist(L, H, [L|T]) :- L < H, L1 is L + 1, numlist(L1, H, T).

perm([], []).
perm(L, [H|T]) :- select(H, L, R), perm(R, T).

safe([]).
safe([Q|Qs]) :- no_attack(Q, Qs, 1), safe(Qs).

no_attack(_, [], _).
no_attack(Q, [Q1|Qs], D) :-
    Q1 - Q =\= D, Q - Q1 =\= D, D1 is D + 1, no_attack(Q, Qs, D1).
