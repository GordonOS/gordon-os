% lists.pl -- the list notation: [H|T], [a,b,c], and the usual three programs.
append([], L, L).
append([H|T], L, [H|R]) :- append(T, L, R).
member(X, [X|_]).
member(X, [_|T]) :- member(X, T).
reverse([], []).
reverse([H|T], R) :- reverse(T, RT), append(RT, [H], R).
nth(1, [H|_], H).
nth(N, [_|T], X) :- N > 1, N1 is N - 1, nth(N1, T, X).
