% queens.pl -- N-queens by permutation and check: the classic search benchmark.
% queens_count/2 answers the number of solutions of queens/2.
queens(N, Qs) :- findall(X, between(1, N, X), L), perm(L, Qs), safe(Qs).
perm([], []).
perm(L, [H|T]) :- select(H, L, R), perm(R, T).
safe([]).
safe([Q|Qs]) :- noattack(Q, Qs, 1), safe(Qs).
noattack(_, [], _).
noattack(Q, [Q1|Qs], D) :- Q =\= Q1 + D, Q =\= Q1 - D, D1 is D + 1, noattack(Q, Qs, D1).
queens_count(N, K) :- findall(Qs, queens(N, Qs), L), length(L, K).
