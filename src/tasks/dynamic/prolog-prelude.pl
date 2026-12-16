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
