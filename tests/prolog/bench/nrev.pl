% nrev.pl -- naive reverse: the classic Prolog benchmark (append/3 + nrev/2).
% The list is built with findall/3 over between/3 so the query stays inside the
% 127-character line; nrev_bench(N) succeeds when nrev/2 reverses 1..N.
app([], L, L).
app([H|T], L, [H|R]) :- app(T, L, R).
nrev([], []).
nrev([H|T], R) :- nrev(T, RT), app(RT, [H], R).
nrev_bench(N) :- findall(X, between(1, N, X), L), nrev(L, R), length(R, N), R = [N|_].
