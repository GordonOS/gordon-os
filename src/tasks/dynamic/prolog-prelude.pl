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
