# The GordonOS shell

The shell is the interactive prompt started at boot. It is a reentrant task that
owns a 40x25 shared screen, keeps a line editor and command history, and runs
both built-in commands and external `.com`/`.tsk` programs from the REU
filesystem.

## Starting the shell

Boot loads `shell.tsk` with the startup command `runbatch boot`, so `boot.bat`
runs once and then the prompt appears. `run shell` opens another independent
shell instance; `run shell <command>` executes one command at startup first.
Each shell owns a separate history ring in its REU workspace and a separate
line buffer/instance area.

The shell prints `shell [x]` when it starts. `help` lists the built-in
commands. Type a command and press RETURN.

## Built-in commands

`help`, `cls`, `run`, `view`, `exit`, `print`, `runbatch`, `ver`, `me`, `wait`.

Command tasks such as `pool`, `fsinfo`, `alias` and the directory commands are `.com` tasks; they run on the shell's shared screen and return to the prompt like any other command task.

- `run <name>` loads a `.tsk` task from the REU FS and returns to the prompt.
- `runbatch <name>` runs a `.bat` file line by line.
- `me` prints the shell instance name and slot. `ver` prints the OS version.
- `exit` ends the current shell instance.

## Command tasks

Other commands are `.com` tasks on the REU FS; the shell loads the first word,
waits for it to finish, then prompts again. Examples: `ps`, `dir`, `time`,
`kill`, `type`, `more`, `manual`, `hex`, `grep`, `wc`, `sum`, `attrib`,
`compact`, `crash`, `poolchk`, `fstest`, `ipctest`, `ws`, the directory
commands `mkdir`, `rmdir`, `cd`, `pwd` and `setpath`, and the shell support commands
`pool`, `fsinfo` and `alias`. `pool` shows pool pages, allocation rows and totals.
`mkdir <path>` creates a directory, `rmdir <path>` removes an empty one,
`cd <path>` changes the current directory and `pwd` prints its path from the
root. Directory paths use `/` between 1–11 character components and may be
rooted with a leading `/` or relative to the current directory. `dir` lists the
current directory by default or the named directory. `del`, `copy`, `rename`
and `attrib` accept path operands; mutations resolve relative to the current
directory or an explicit `/` path and never search other directories for a
bare name. Path components `.` and `..` mean the current and parent
directories; `dir` lists virtual `.` and `..` rows when listing a
subdirectory. Reading commands (`type`, `more`, `hex`, `grep`, `wc`, `sum`) accept
paths too and resolve bare names through the cwd and unique-basename fallback.
`del` refuses directories (`rmdir` removes empty ones), `copy`
refuses a directory source, and `rename` can move files and directories between
existing parents (refusing duplicate names, read-only entries and moving a
directory into itself or a descendant).

Task/resource loaders and applications (`run`, `runbatch`, `edit`, `basic`,
`prolog`, `musedit`, games, `setfont`, `banner`, libraries) still take bare
names and use the resident flat lookup (first live match in directory slot
order; cwd and `path.cfg` are not consulted). V1 refuses duplicate basenames
globally, so there is normally one match. When saving a document, an in-place
save keeps the file's folder, while a growing save or write-as creates the new
file in the task cwd — the shell's cwd when the app started — so `cd` to the
file's folder before running the app to keep it there (started from root it
lands at root). BASIC saves `.bas` files under `/basic`. Hidden program work
files stay at the root. `setpath` shows the search path, or
replaces it with directories (`setpath <dir> ...`), adds (`setpath + <dir>`),
removes (`setpath - <dir>`) or clears it (`setpath clear`); entries are
canonicalized rooted paths stored in root `path.cfg`, and bare read lookups
check the cwd, then those directories in order, then the unique-basename
fallback. See [lib-dir.md](lib-dir.md) for the directory library and path rules.

Commands display their output on the shell's shared screen. Missing external
commands report `? no fs or not found` and return to the prompt.

## Editing, history and completion

The prompt shows the current directory before `>`, for example `/>` at the root
or `/music>` after `cd music`; each shell instance has its own current
directory, so its prompt and commands follow that directory while other shells
keep theirs. The prompt uses the kernel line editor: cursor keys move, DEL
deletes, HOME and RUN/STOP work as described in
[quick-start.md](quick-start.md), with the line starting after the prompt
prefix. The prefix is capped at 30 path characters (longer paths show `/>`). Up-arrow and
down-arrow walk the last 16 non-empty command lines (kept in this shell slot's
REU workspace); a repeated consecutive line is stored once. The left arrow
completes the word under the cursor from the REU directory when exactly one
entry matches, and leaves the line alone when the completion is ambiguous or
would exceed the line limit.

## Aliases: `shell.cfg`

A small editable file named `shell.cfg` lives in the REU filesystem and is
seeded by `build-reu.ps1` (writable, unlike the read-only assets). The shell
reloads it at each prompt. Each line defines one alias:

```text
ls=dir
lsh=dir -h
ll=dir /w
```

Defaults shipped in `shell.cfg` are `ls=dir`, `lsh=dir -h` and `ll=dir /w`;
more aliases fit as long as the file stays within 64 bytes. Aliases in the file
and in memory use the same syntax.

- Names are 1-3 characters; expansions are up to 11 characters.
- There is no fixed entry count; aliases are parsed from the 64-byte `shell.cfg` buffer each command.
- The leading word of a typed line or a `runbatch` line is replaced by its
  expansion before command dispatch, once per line.
- Lines beginning with `#`, blank lines, and malformed lines are ignored.
- The whole file is read into the 80-byte line buffer on each reload, so
  `shell.cfg` is limited to 64 bytes. If an expansion would make a command line longer than
  the line buffer, the original line is left unchanged.
- `dir` accepts both `/x` and `-x` option spellings, so `dir -h` is the
  hidden-file listing.

The file is plain ASCII text, seeded writable and padded to 64 bytes; edit it
with `edit shell.cfg` on the machine (`edit` detects ASCII files and saves them
back as ASCII, so the config format is preserved). The shell reloads it at each
prompt, so changes are visible on the next command. The shell converts
lower-case letters to screen codes while loading.

### Updating aliases on the fly: `alias.com`

`alias` is a C `.com` task that edits `shell.cfg` in place:

- `alias` with no arguments lists the aliases as `name=value` lines.
- `alias name=value` (or `alias name value`) adds an alias or replaces an
  existing one. The shell reloads `shell.cfg` at the next prompt, so the change
  is active on the next command.
- `alias ls=dir -h` shows the update in the following `alias` listing.
- If the file would exceed 64 bytes, it prints `? alias full`
  and leaves `shell.cfg` unchanged. Malformed input prints
  `? alias name=value`.
- Comment lines are skipped when loading; `alias.com` rewrites the file with
  only active `name=value` lines inside the 64-byte limit.

## Batch files and arguments

`runbatch <name>` loads `<name>.bat` and executes its non-empty lines in order.
A failing command sets the batch error flag, its own message is printed, and
the batch stops. Nested `runbatch` saves the outer batch position, size and
offset on the stack.

Up to two whitespace-separated arguments may follow the batch name:

```text
runbatch args one two
```

Inside the batch lines `$1` and `$2` are replaced by those argument strings
(up to 7 characters each) before the line runs. With no arguments they expand
to empty text. Other `$` sequences are left alone. For example, `args.bat`
contains:

```text
print $1 $2
```

and prints `one two`.

Conditionals, subroutines and variable assignment are not part of the shipped
batch language; the interpreter is deliberately kept small. The shipped
`boot.bat` and other batch files use this same syntax.

## Argument and wildcard rules

A typed line is split by the shell only for external command dispatch:

- the first word selects the command (with `.com` appended by the shell);
- everything after the first word, up to 36 characters, is copied unchanged
  into `cmdArgsBuf` for the command to parse;
- built-in commands and external commands parse their own arguments from that
  raw text; quoting and spaces are command-specific;
- wildcard matching (`*` and `?`) is implemented by commands that support it
  (`dir`, `del`, `attrib`, etc.) using the shared string-library wildcard
  routine, not by the shell globally;
- names are case-insensitive through the screen-code encoding used by the REU
  filesystem.

This is the compatibility contract new commands should follow.

## Errors and status

The shell reports loader errors (`? run <filename>`, `? not found`,
`? no space in pool`, etc.), prints the pending BRK crash report after each
command, and returns to the prompt. `crash` shows and consumes that record
manually. `pool` is the normal allocation view; `poolchk` is the invariant
audit.

## See also

- [quick-start.md](quick-start.md) - first boot, commands and examples
- [features.md](features.md) - what the OS provides
- [development.md](development.md) - building and testing the image
