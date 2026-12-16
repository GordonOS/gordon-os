% lists.pl -- list predicates written out (the library has append/3, member/2,
% reverse/2, nth0/3, nth1/3, last/2, select/3, sum_list/2 and max_list/2 built in).
% Try: load(lists).  my_length([a,b,c], N).  qsort([3,1,2], S).  flat([a,[b,[c]]], F).
%      merge_sort([5,3,8,1,9,2], S).

my_length([], 0).
my_length([_|T], N) :- my_length(T, M), N is M + 1.

% an accumulator makes the reverse linear
rev(L, R) :- rev(L, [], R).
rev([], A, A).
rev([H|T], A, R) :- rev(T, [H|A], R).

% quicksort: the pivot splits the rest in two
qsort([], []).
qsort([P|T], S) :-
    part(P, T, Lo, Hi), qsort(Lo, SL), qsort(Hi, SH), append(SL, [P|SH], S).
part(_, [], [], []).
part(P, [X|T], [X|Lo], Hi) :- X =< P, !, part(P, T, Lo, Hi).
part(P, [X|T], Lo, [X|Hi]) :- part(P, T, Lo, Hi).

% merge sort: halve the list, sort each half, merge the two sorted halves
merge_sort([], []) :- !.
merge_sort([X], [X]) :- !.
merge_sort(L, S) :-
    halve(L, A, B), merge_sort(A, SA), merge_sort(B, SB), merge(SA, SB, S).
halve([], [], []).
halve([X], [X], []).
halve([X,Y|T], [X|A], [Y|B]) :- halve(T, A, B).
merge([], L, L) :- !.
merge(L, [], L) :- !.
merge([X|Xs], [Y|Ys], [X|Zs]) :- X =< Y, !, merge(Xs, [Y|Ys], Zs).
merge(Xs, [Y|Ys], [Y|Zs]) :- merge(Xs, Ys, Zs).

% flatten a nested list
flat([], []) :- !.
flat([H|T], F) :- !, flat(H, FH), flat(T, FT), append(FH, FT, F).
flat(X, [X]).

% every element that satisfies a test, kept
evens([], []).
evens([X|T], [X|E]) :- X mod 2 =:= 0, !, evens(T, E).
evens([_|T], E) :- evens(T, E).
