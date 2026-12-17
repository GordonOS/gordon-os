% dungeon.pl -- a text adventure: find the four keys, the armour and the
% sword, and beat the final boss.
%
% Start it with:  start.
% Then type commands as words and RETURN, e.g.
%   go north   look   enter house   exit   pick key of earth   pick all
%   talk to wise man   give wise man egyptian treasure   inventory   quit
%
% A port to GordonProlog of "adventure-game-prolog" by BENNAYM
% (https://github.com/bennaaym/adventure-game-prolog), written for
% SWI-Prolog. The places, characters, objects, texts and commands are the
% original's, but for the lines that say what a pick or a drop did, which
% the port adds. The port splits long texts and clauses to fit GordonProlog's
% limits, numbers the text lines, defines the list predicates and repeat/0
% that SWI-Prolog has built in, and reads a typed line with get_char/1 and
% the grammar rules below in place of SWI-Prolog's readln/1 (DEL rubs out).
%
% Copyright (c) 2021 BENNAYM
%
% Permission is hereby granted, free of charge, to any person obtaining a
% copy of this software and associated documentation files (the
% "Software"), to deal in the Software without restriction, including
% without limitation the rights to use, copy, modify, merge, publish,
% distribute, sublicense, and/or sell copies of the Software, and to permit
% persons to whom the Software is furnished to do so, subject to the
% following conditions:
%
% The above copyright notice and this permission notice shall be included
% in all copies or substantial portions of the Software.
%
% THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
% OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
% MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN
% NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
% DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
% OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE
% USE OR OTHER DEALINGS IN THE SOFTWARE.

/* connections between the main locations */
connected("forest of giants",[location(east,maze),location(south,dungeon)]).
connected(dungeon,[location(north,"forest of giants"),
 location(south,"final boss room"),location(east,forest)]).
connected(forest,[location(west,dungeon),location(south,temple),
 location(east,village)]).
connected(temple,[location(north,forest)]).
connected(maze,[location(south,village),location(west,"forest of giants"),
 location(east,lake)]).
connected(village,[location(north,maze),location(south,"mage place")]).
connected(village,[location(east,"mountain of despair"),
 location(west,forest)]).
connected("mage place",[location(north,village),
 location(east,"castle of drangleic"),location(south,underworld)]).
connected(underworld,[location(north,"mage place")]).
connected(lake,[location(west,maze)]).
connected("mountain of despair",[location(west,village)]).
connected("castle of drangleic",[location(west,"mage place")]).

/* the places inside a location */
hasPlace(temple,["treasure room"]).
hasPlace(village,["house","guild"]).
hasPlace(underworld,["reaper room"]).
hasPlace(lake,["water hole"]).
hasPlace("mountain of despair",["hut"]).
hasPlace("castle of drangleic",["cave"]).

/* the characters */
hasChar(forest,"wise man").
hasChar("mage place","mage").

/* the objects in each place */
hasObject("forest of giants",["phoenix egg","key of earth"]).
hasObject(maze,["flower of life"]).
hasObject("house",["egyptian sword"]).
hasObject("treasure room",["egyptian treasure"]).
hasObject("guild",[warriors]).
hasObject("hut",["sword of souls","sun symbol"]).
hasObject("castle of drangleic",[armor,"moon symbol"]).
hasObject("reaper room",["flames of regret"]).
hasObject("water hole",["key of water","sword of ice and fire"]).
hasObject("cave",["key of wind"]).
hasObject(underworld,["key of fire"]).

/* what a location asks of you */
require("forest of giants",[warriors]):-!.
require("final boss room",["key of fire","key of water","key of earth",
 "key of wind",armor,"sword of ice and fire"]):-!.
require(temple,["egyptian sword"]):-!.
require(maze,["lantern of truth"]):-!.
require("castle of drangleic",["mage permission"]):-!.
require(underworld,["mage permission","sword of souls"]):-!.
require(lake,["sun symbol","moon symbol","magic stick",
 "flames of regret"]):-!.
require(_,[]).

/* the texts too long for one string: printed a line each by say/1 */
txt(1,"with the help of the other warriors, you were able to").
txt(1,"defeat the giant creature that lives in this forest").
txt(2,"Cerberus attacked you from no where ... , you were").
txt(2,"able to kill him using the power of sword of souls").
txt(3,"the monster protecting this place attacked you.").
txt(3,"you used the power of the magic stick, moon symbol").
txt(3,"and sun symbol to evaporate the lake").
txt(4,"thanks to the **Egyptian sword** you were able to").
txt(4,"defeat Egyptian boss that protects this temple.").
txt(5,"the place is full of giants status and bodies,").
txt(5,"it's not a place you would survive it alone").
txt(6,"it is  nice and quiet but be aware of it's not").
txt(6,"always as it looks like").
txt(7,"welcome to mountain of despair you can see death").
txt(7,"bodies and skillets be carefull or you end like them").
txt(8,"this is a place where warriors come to train, you").
txt(8,"might find someone to accompany you").
txt(9,"such a miserable place, negative energy is everywhere,").
txt(9,"don't stay here long or ...").
txt(10,"a pretty cold cave, you can hear the drop of water").
txt(10,"a powerfull wind is coming from the inside").
txt(11,"the boss attacked  you but your armor is solid enough").
txt(11,"to protect you").
txt(11,"using the sword of ice and fire you killed the final boss").
txt(11,"a secret door opened you can see the one piece of this").
txt(11,"world").
txt(11,"it is the treasure that can give you all what you need").
txt(11,"power,glory and fortune").
txt(11,"***********************end**********************").
txt(12,"Hello warrior, you're at the beginning of a long").
txt(12,"journey. I have a mission for you, bring me the").
txt(12,"egyptian treasure inside the old temple and I'll give").
txt(12,"you the **lantern of truth**.you will need it for the").
txt(12,"rest of the journey").
txt(13,"we can talk after you bring me the ** phoenix egg ,").
txt(13,"flower of life **.try to check the maze and the forest").
txt(13,"of giants if you didn't yet").
txt(20,"warrior, you aren't ready for this yet ...").
txt(20,"you need :").
txt(21,"you're a courageous warrior, this is you're enigma :").
txt(21,"who is the human greatest enemy ?").
txt(14,"sorry warrior, I can't offer you more objects").
txt(15,"Hello warrior, welcome to the dungeon,").
txt(15,"you came here looking after power, glory, and fortune.").
txt(15,"You're standing in front of the dungeon guardian").
txt(15,"he will ask you a question,").
txt(15,"you have to solve the next enigma in order to start").
txt(15,"your journey.").
txt(15,"if you respond wrongly you'll be killed by the guardian").
txt(15,"do you want to accept ? (yes/no)").
txt(16,"Gongrats you've passed your first test").
txt(16,"you can start your journey now good luck").
txt(16,", you will need it...").
txt(17,"you're not qualified to get this journey .").
txt(17,"come back when you get strong").
txt(18,"you're not qualified to get this journey .").
txt(18,"I'll take your soul now . shine!!").
txt(19,"your inventory is empty try to collect some objects").
txt(19,"first :) ").

say(K):-txt(K,S),write(S),nl,fail.
say(_).

write_ln(X):-write(X),nl.

/* the port's own acknowledgement of a pick or a drop */
said(T,X):-write(T),write_ln(X).

/* a boss's story, told once */
beaten(0).
writeNarrative(B):-beaten(B),!.
writeNarrative(B):-nl,say(B),assert(beaten(B)).

/* describe the places */
description(dungeon):-nl,write("it's dark a cold fire, there is no one here ").
description("forest of giants"):-nl,say(5),writeNarrative(1).
description(forest):-nl,say(6).
description(temple):-nl,write("you're inside an Egyptian temple"),nl,
 writeNarrative(4).
description("treasure room"):-nl,
 write("there is a treasure in the middle of the room").
description(village):-nl,write("a casual village with few citizens").
description(maze):-nl,
 write("you can't find your way without the lantern of truth").
description("mage place"):-
 write("a quiet place with a lot of magic power around").
description(underworld):-nl,
 write("you can see souls and hear their screams of regret"),
 writeNarrative(2).
description(lake):-nl,write("you can see a huge lake in front of you"),nl,
 writeNarrative(3).
description("mountain of despair"):-nl,say(7).
description("castle of drangleic"):-nl,
 write("a good place to get an armor...").
description("house"):-nl,write("pretty old house from the midlle ages").
description("guild"):-nl,say(8).
description("hut"):-nl,say(9).
description("cave"):-nl,say(10).
description("water hole"):-write("you can't see much").
description("reaper room"):-write("flames are every where around ...").
description("final boss room"):-nl,say(11),
 retract(finished(no)),asserta(finished(yes)).

/* what the characters ask, give and say */
charRequire("wise man",["egyptian treasure"]).
charRequire("mage",["flower of life","phoenix egg"]).
charGive("wise man",["lantern of truth"]).
charGive("mage",["mage permission","magic stick"]).
charSpeech("wise man",12).
charSpeech("mage",13).

/* talking and giving */
talkTo(C):-currentLocation(L),hasChar(L,C),charSpeech(C,K),say(K),!.
talkTo(_):-write_ln("who are you talking too !!!").

give(C,Os):-currentLocation(L),hasChar(L,C),charRequire(C,R),
 subset(Os,R),inventory(I),subset(Os,I),!,give2(C,Os,I).
give(_,_):-write_ln("warrior!! what are you trying to do").
give2(C,Os,I):-subtract(I,Os,I1),charGive(C,G),append(I1,G,I2),
 setInv(I,I2),give3(C,G).
give3(C,G):-write("Great job warrior, I give you"),write_ln(G),
 write_ln("check your inventory"),give4(C).
give4(C):-retract(charSpeech(C,_)),asserta(charSpeech(C,14)).

/* where you start */
currentLocation(dungeon).

/* entering and leaving the places inside a location */
enter(P):-currentLocation(L),hasPlace(L,Ps),member(P,Ps),
 goto(L,P),look,!.
enter(_):-currentLocation(L),write("the is no such place in the "),
 write_ln(L).

exit:-currentLocation(P),hasPlace(L,Ps),member(P,Ps),
 goto(P,L),write("you have exit from the "),write_ln(P).
goto(A,B):-retract(currentLocation(A)),assert(currentLocation(B)).

/* moving between the main locations */
north:-move(north).
south:-move(south).
east:-move(east).
west:-move(west).

move(D):-currentLocation(L),connected(L,Ls),member(location(D,T),Ls),
 haveRequirement(T),goto(L,T),look,!.
move(_):-write_ln("closed path !").

haveRequirement(T):-inventory(I),require(T,R),subset(R,I),!.
haveRequirement(T):-require(T,R),
 say(20),listReqs(R),fail.

/* looking around */
look:-currentLocation(L),write("you're in the "),write(L),
 description(L),nl,look2(L),!.
look:-currentLocation(L),look3(L),!.
look2(L):-connected(L,_),!,
 dirs(L),nl,look3(L).
look2(L):-look3(L).
look3(L):-listPlaces(L),listChars(L),listObjects(L).
dirs(L):-connected(L,Ls),getDirections(Ls),fail.
dirs(_).

getDirection(location(D,_)):-write("there is a path to :"),write(D),nl,!.

getDirections([]).
getDirections([L|Ls]):-getDirection(L),getDirections(Ls).

listChars(L):-hasChar(L,C),write("you can see :"),write_ln(C),fail.
listChars(_).

listPlaces(L):-hasPlace(L,Ps),listPlaces(Ps),!.
listPlaces([]).
listPlaces([P|Ps]):-write("you can see :"),write_ln(P),listPlaces(Ps).
listPlaces(_).

listObjects(L):-hasObject(L,Os),listObjects(Os),!.
listObjects([]).
listObjects([O|Os]):-write("you can see :"),write_ln(O),listObjects(Os).
listObjects(_).

listReqs([]).
listReqs([H|T]):-tab(2),write("* "),write_ln(H),
 listReqs(T).

/* the inventory and the objects */
inventory([]).

inventory:-inventory([]),say(19),!.
inventory:-inventory(I),listInventory(I).

listInventory([]):-!.
listInventory([O|T]):-tab(2),write("- "),write_ln(O),listInventory(T).

pick(O):-currentLocation(L),hasObject(L,Os),member(O,Os),!,pick2(L,O,Os),
 said("you picked up :",O).
pick(_):-write_ln("what are you trying to pick !!!").
pick2(L,O,Os):-delete(Os,O,R),retract(hasObject(L,Os)),
 asserta(hasObject(L,R)),inventory(I),setInv(I,[O|I]).
setInv(I,I2):-retract(inventory(I)),asserta(inventory(I2)).

pickAll:-currentLocation(L),hasObject(L,Os),Os=[_|_],retract(hasObject(L,Os)),!,
 pickAll(Os).
pickAll:-write_ln("there is nothing pickable here").
pickAll(Os):-inventory(I),append(Os,I,I2),setInv(I,I2),said("you picked up :",Os).

drop(O):-currentLocation(L),inventory(I),member(O,I),!,
 delete(I,O,I2),drop2(L,O),setInv(I,I2),said("you dropped :",O).
drop(_):-write_ln("what are you trying to drop !!!").
drop2(L,O):-hasObject(L,Os),!,retract(hasObject(L,Os)),
 asserta(hasObject(L,[O|Os])).
drop2(L,O):-asserta(hasObject(L,[O])).

/* the list predicates SWI-Prolog has built in */
delete([],_,[]).
delete([X|T],X,R):-!,delete(T,X,R).
delete([H|T],X,[H|R]):-delete(T,X,R).
subset([],_).
subset([H|T],L):-member(H,L),!,subset(T,L).
subtract([],_,[]).
subtract([H|T],L,R):-member(H,L),!,subtract(T,L,R).
subtract([H|T],L,[H|R]):-subtract(T,L,R).

/* readln/1: a typed line as a list of words, each a string. The keys are
   kept last first, so DEL drops the newest one and rubs it out. */
readln(Ws):-rdl([],Cs),phrase(words(Ws),Cs),!.
rdl(R,Cs):-get_char(C),rdk(C,R,Cs).
rdk(end_of_line,R,Cs):-!,nl,reverse(R,Cs).
rdk(end_of_file,R,Cs):-!,reverse(R,Cs).
rdk(del,[_|R],Cs):-!,put_char(del),rdl(R,Cs).
rdk(del,[],Cs):-!,rdl([],Cs).
rdk(C,R,Cs):-put_char(C),rdl([C|R],Cs).

/* the grammar of a line: words between separators */
words(Ws)-->[C],{sep(C)},!,words(Ws).
words([W|Ws])-->letters([L|Ls]),!,{mk([L|Ls],W)},words(Ws).
words([])-->[].
letters([L|Ls])-->[L],{\+ sep(L)},!,letters(Ls).
letters([])-->[].
sep(' ').
sep('.').
sep(',').
sep('?').
sep('!').

/* a word's characters as a string: "..." is '[]'(Code, ...) */
mk(Ls,W):-codes(Ls,Ns),W=..[[]|Ns].
codes([],[]).
codes([C|Cs],[N|Ns]):-code(C,N),codes(Cs,Ns).
code(C,N):-lts(Ls),"abcdefghijklmnopqrstuvwxyz"=..[_|Ns],lk(Ls,Ns,C,N).
lts([a,b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q,r,s,t,u,v,w,x,y,z]).
lk([C|_],[N|_],C,N):-!.
lk([_|Ls],[_|Ns],C,N):-lk(Ls,Ns,C,N).

/* the game */
start:-asserta(finished(no)),nl,say(15),readln(D),
 acceptFirstExam(D),look,gameLoop,!.
start.

repeat.
repeat:-repeat.

gameLoop:-repeat,procSentence(C),execute_command(C),(C==quit;end).

execute_command(look):-look,!.
execute_command(inventory):-inventory,!.
execute_command(north):-north,!.
execute_command(east):-east,!.
execute_command(south):-south,!.
execute_command(west):-west,!.
execute_command(move(D)):-move(D),!.
execute_command(enter(P)):-enter(P),!.
execute_command(exit):-exit,!.
execute_command(pick(O)):-pick(O),!.
execute_command(pickAll):-pickAll,!.
execute_command(drop(O)):-drop(O),!.
execute_command(talkTo(C)):-talkTo(C),!.
execute_command(give((C,Os))):-give(C,Os),!.
execute_command(quit):-quit,!.
execute_command(_):-write_ln("warrior, what are you trying to say !!!"),!.

quit:-write_ln("you quit the game").

end:-finished(yes),!.

answersPool(["himself","human","itself"]).

acceptFirstExam(["yes"]):-nl,say(21),readln(A),firstExamAnswer(A),!.
acceptFirstExam(_):-nl,say(17),nl,
 retract(finished(no)),asserta(finished(yes)),fail.

firstExamAnswer([H|_]):-answersPool(P),member(H,P),nl,say(16),nl,!.
firstExamAnswer(_):-nl,say(18),
 retract(finished(no)),asserta(finished(yes)),fail.

/* understanding a typed sentence */
procSentence(C):-nl,readln(S),sentence(P,S,[]),C=..P,!.
procSentence(_):-
 write_ln("warrior, are you trying to say something ?"),fail.

sentence([P,A])-->verb(P,T),nounphrase(T,A).
sentence([P])-->pred(P).

verb(move,player_move)-->["go"];["move"].
verb(talkTo,talk_to_char)-->["talk","to"];["ask"].
verb(give,give_char)-->["give"].
verb(enter,enter_place)-->["enter"];["go","into"].
verb(pick,pick_object)-->["pick"].
verb(drop,drop_object)-->["drop"].

nounphrase(T,N)-->determiner,noun(T,N).
nounphrase(T,N)-->noun(T,N).

determiner-->["the"].
determiner-->["a"].

noun(player_move,A)-->pred(A).
noun(talk_to_char,A)-->[A].
noun(talk_to_char,"wise man")-->["wise","man"].
noun(give_char,("mage",["phoenix egg","flower of life"]))-->
 ["mage","phoenix","egg","and","flower","of","life"].
noun(give_char,("mage",["phoenix egg","flower of life"]))-->
 ["mage","flower","of","life","and","phoenix","egg"].
noun(give_char,("wise man",["egyptian treasure"]))-->
 ["wise","man","egyptian","treasure"].
noun(enter_place,A)-->[A].
noun(enter_place,"treasure room")-->["treasure","room"].
noun(enter_place,"reaper room")-->["reaper","room"].
noun(enter_place,"water hole")-->["water","hole"].
noun(pick_object,O)-->object(O).
noun(drop_object,O)-->object(O).
noun(drop_object,something)-->[_],more.

more-->[].
more-->[_],more.

object("phoenix egg")-->["phoenix","egg"].
object("egyptian treasure")-->["egyptian","treasure"].
object("flower of life")-->["flower","of","life"].
object("egyptian sword")-->["egyptian","sword"].
object("sword of souls")-->["sword","of","souls"].
object(warriors)-->["warriors"].
object(armor)-->["armor"].
object("sun symbol")-->["sun","symbol"].
object("moon symbol")-->["moon","symbol"].
object("key of earth")-->["key","of","earth"].
object("key of fire")-->["key","of","fire"].
object("key of wind")-->["key","of","wind"].
object("key of water")-->["key","of","water"].
object("sword of ice and fire")-->["sword","of","ice","and","fire"].
object("flames of regret")-->["flames","of","regret"].

pred(look)-->["look"].
pred(look)-->["look","around"].
pred(look)-->["observe"].
pred(exit)-->["exit"].
pred(exit)-->["go","out"].
pred(inventory)-->["inventory"].
pred(inventory)-->["check","inventory"].
pred(north)-->["north"].
pred(east)-->["east"].
pred(south)-->["south"].
pred(west)-->["west"].
pred(pickAll)-->["pick","all"].
pred(quit)-->["quit"].
pred(himself)-->["himself"].
