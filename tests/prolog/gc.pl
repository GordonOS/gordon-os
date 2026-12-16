% gc.pl -- programs that make more cells than the heap holds: what they leave behind
% is garbage, and the collector frees it while they run.
count(0) :- !.
count(N) :- N1 is N - 1, count(N1).
sum_to(0, S, S) :- !.
sum_to(N, A, S) :- A1 is A + N, N1 is N - 1, sum_to(N1, A1, S).
numl(0, []) :- !.
numl(N, [N|T]) :- N1 is N - 1, numl(N1, T).
nrev([], []).
nrev([H|T], R) :- nrev(T, RT), append(RT, [H], R).
loop(0) :- !.
loop(N) :- numl(10, L), nrev(L, _), N1 is N - 1, loop(N1).
