% prolog-prelude.pl -- the built-ins the Prolog interpreter writes in Prolog.
% tools/gen-prolog-prelude.py turns this file into prolog-prelude.inc (screen codes),
% and the interpreter asserts each clause at start. One clause a line; a '%' line is a
% comment. The '$' names are the interpreter's own: '$bag'/4 and '$groups'/2 are
% built-ins in prolog-builtins.inc.
bagof(T, G, L) :- '$bag'(T, G, W, G1), findall(W-T, G1, P), P = [_|_], keysort(P, S), '$groups'(S, Gs), '$mem'(W-L, Gs).
setof(T, G, S) :- bagof(T, G, L), sort(L, S).
'$mem'(X, [X|_]).
'$mem'(X, [_|T]) :- '$mem'(X, T).
retractall(H) :- retract((H :- _)), fail.
retractall(_).
listing :- listing(_).
phrase(G, L) :- phrase(G, L, []).
phrase(G, L, R) :- is_list(G), !, append(G, R, L).
phrase(G, L, R) :- G =.. P, append(P, [L, R], P2), G2 =.. P2, call(G2).
between(L, H, X) :- integer(X), !, L =< X, X =< H.
between(L, H, X) :- L =< H, '$between'(L, H, X).
'$between'(L, _, L).
'$between'(L, H, X) :- L < H, L1 is L + 1, '$between'(L1, H, X).
length(L, N) :- integer(N), !, N >= 0, '$len_make'(N, L).
length(L, N) :- '$len'(L, 0, N).
'$len'([], N, N).
'$len'([_|T], N0, N) :- N1 is N0 + 1, '$len'(T, N1, N).
'$len_make'(0, L) :- !, L = [].
'$len_make'(N, [_|T]) :- N1 is N - 1, '$len_make'(N1, T).
append([], L, L).
append([H|T], L, [H|R]) :- append(T, L, R).
member(X, [X|_]).
member(X, [_|T]) :- member(X, T).
reverse(L, R) :- '$rev'(L, [], R).
'$rev'([], A, A).
'$rev'([H|T], A, R) :- '$rev'(T, [H|A], R).
nth1(I, L, E) :- integer(I), I >= 1, '$nth'(I, L, E).
nth0(I, L, E) :- integer(I), I >= 0, I1 is I + 1, '$nth'(I1, L, E).
'$nth'(1, [E|_], E) :- !.
'$nth'(I, [_|T], E) :- I1 is I - 1, '$nth'(I1, T, E).
last([X], X) :- !.
last([_|T], X) :- last(T, X).
select(X, [X|T], T).
select(X, [H|T], [H|R]) :- select(X, T, R).
sum_list(L, S) :- '$sum'(L, 0, S).
'$sum'([], S, S).
'$sum'([X|T], A, S) :- A1 is A + X, '$sum'(T, A1, S).
max_list([H|T], M) :- '$max'(T, H, M).
'$max'([], M, M).
'$max'([H|T], A, M) :- (H > A -> A1 = H ; A1 = A), '$max'(T, A1, M).
