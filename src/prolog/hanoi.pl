% hanoi.pl -- the towers of Hanoi: each move written as it is made.
% Try: load(hanoi).  hanoi(3).
% (A clause is read whole into the 127-character line, so long clauses keep their
% names short.)

hanoi(N) :- move(N, left, right, middle).

move(0, _, _, _) :- !.
move(N, A, B, C) :-
    M is N - 1,
    move(M, A, C, B),
    write(A), write(' -> '), write(B), nl,
    move(M, C, B, A).
