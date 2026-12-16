% fib.pl -- Fibonacci two ways.
% fib/2 is the doubly recursive definition (the call-heavy benchmark): it fits the
% trail for fib(12) = 465 calls and not for fib(13) = 753 -- the interpreter trails
% the bindings its calls make, 256 entries deep.
% trib/2 is the same answer worked out in constant space (a tail call with two
% accumulators), so trib(20) runs where fib(20) would not.
fib(0, 0) :- !.
fib(1, 1) :- !.
fib(N, F) :- N > 1, N1 is N - 1, N2 is N - 2, fib(N1, F1), fib(N2, F2), F is F1 + F2.
trib(N, F) :- trib(N, 0, 1, F).
trib(0, A, _, A) :- !.
trib(N, A, B, F) :- N > 0, N1 is N - 1, C is A + B, trib(N1, B, C, F).
