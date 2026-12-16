% family.pl -- a family tree, and the relations a query can ask of it.
% Try: load(family).  grandparent(tom, X).  ancestor(X, jim).  sibling(ann, S).

parent(tom, bob).
parent(tom, liz).
parent(bob, ann).
parent(bob, pat).
parent(pat, jim).
parent(pat, kim).

male(tom).
male(bob).
male(jim).
female(liz).
female(ann).
female(pat).
female(kim).

father(F, C) :- parent(F, C), male(F).
mother(M, C) :- parent(M, C), female(M).
grandparent(G, C) :- parent(G, P), parent(P, C).
sibling(A, B) :- parent(P, A), parent(P, B), A \= B.

% ancestor/2 is recursive: a parent, or a parent's ancestor.
ancestor(A, D) :- parent(A, D).
ancestor(A, D) :- parent(A, P), ancestor(P, D).
