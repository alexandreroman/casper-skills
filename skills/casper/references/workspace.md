# Casper workspace

Manage Casper workspaces (each one is a Git worktree) with the `casper
workspace` CLI.

## Read this part even if you read nothing else

Four subcommands exist, and only four: `list`, `current`, `new`, `delete`.

- **There is no `casper workspace close` subcommand**, and no `merge` either.
  Closing (merging) a workspace is the five-step procedure at the bottom of
  this file, ending in `delete`. The CLI rejects the guess, but its usage
  line lists no subcommands at all — only `casper workspace --help` names the
  four — and says nothing about the procedure, so **don't read that rejection
  as "`delete` must be what they meant"**: a session did exactly that, went
  straight to the merge without the rebase, and resolved the resulting
  conflict on its own instead of stopping.
- **Both `new` and `delete` take `--workspace <id-or-name>`**, which targets
  a workspace other than this one (`list` is global and `current` is by
  definition about `$CASPER_WORKSPACE_ID`, so neither has it). For `new`,
  that flag also decides *which Space* the new workspace lands in, so
  creating a workspace in another Space from here is supported. Never
  conclude a Casper operation is impossible from this workspace without
  checking that flag first.
- `new` and `delete` both create or destroy a Git branch, and `delete` cannot
  be undone. Neither is ever run except on an explicit request. The user
  picking an offer you made is one; making the offer is not.

## Read-only: use anytime

```bash
casper workspace list
```

prints a JSON array of every workspace:

```json
[{"workspace":"...","name":"...","branch":"...","path":"..."}]
```

```bash
casper workspace current
```

prints the current workspace (from `$CASPER_WORKSPACE_ID`), with the same
fields as a `list` entry; `name`, `branch` and `path` are left out when Casper
cannot resolve them:

```json
{"workspace":"...","name":"...","branch":"...","path":"..."}
```

Use these to answer questions like "which workspaces are open" — run them in
the same turn as the answer, never from memory (see "Reporting workspaces:
check first" below) — or to resolve an id/name/path to pass as `--workspace`
to this or other Casper skills.

## Creating a workspace: explicit request only

```bash
casper workspace new <branch> [--base <ref>] [--command <cmd>] [--workspace <id-or-name>]
```

creates a new Git worktree workspace on a new branch, printing:

```json
{"workspace":"<new-id>","name":"...","branch":"...","path":"...","command":"..."}
```

`command` echoes `--command`, and is there only when you passed one.

### What `<branch>` may contain

No character is rejected up front: Casper sanitizes `<branch>` into a valid
Git ref first, and the result names the branch, the workspace (`name` is
always the same string as `branch`) and the worktree folder
(`<repo>-<branch>`, with `-2`, `-3`, … appended when that folder is taken;
the branch keeps its name). The sanitizer:

- lowercases everything and turns each run of whitespace into one `-`
  (`My Feature` → `my-feature`);
- replaces `~ ^ : ? * [ ] \`, ASCII control characters, DEL and the `@{`
  sequence with `-`;
- squashes a run of the same separator (`a---b` → `a-b`, `a...b` → `a.b`,
  `a//b` → `a/b`);
- strips a leading `.` and a trailing `.lock` from each `/`-separated part,
  then any `-`, `.` or `/` at either end (`--hello--` → `hello`).

Anything else passes through unchanged, non-ASCII letters included (`café`
stays `café`). Creation still fails when:

- the name sanitizes to nothing or to `@` (`"   "`, `"---"`): `invalid
  branch name: <name>`;
- **the name contains `/`**: it survives sanitizing, but the worktree's Git
  entry is named after the branch and `feat/x` needs a
  `.git/worktrees/feat/` folder that is never made, so `new` fails with
  `failed to make directory '…/.git/worktrees/feat/x'`. Use `-` instead
  (`feat-x`);
- a branch by that name already exists: `new` always creates a fresh
  branch and never reuses one.

The reply is the source of truth, not what you passed. Reuse its `name` or
`branch` in later calls: `--workspace` tries ids first, then matches a name
**exactly** (case-sensitive), so `--workspace "My Feature"` does not find
the `my-feature` workspace.

`--workspace <id-or-name>` decides where the new workspace is created: it
becomes a sibling of *that* workspace, in *that* workspace's Space. Omitted,
it defaults to `$CASPER_WORKSPACE_ID`, so the new workspace is a sibling of
this one. **Creating a workspace in a different Space is therefore a matter
of naming a workspace in that Space** — resolve one with `casper workspace
list` and pass it. Nothing about `new` confines it to the current Space.

`--base` defaults to the Space's primary workspace's branch if omitted.
`--command` is optional — omit it for an empty initial terminal, or pass a
command to run immediately in the new workspace's terminal. **If omitted,
the new workspace's terminal stays an empty shell — nothing runs in it
automatically.**

Running several workspaces that each bind **host ports** (dev server,
database, `docker compose` published ports)? They will collide unless the
repo derives its ports off **`CASPER_PORT`**, the collision-free base Casper
injects per worktree workspace (a reserved band of 10,
`CASPER_PORT`..`CASPER_PORT+9`).
See `references/repo-config.md`'s "Port remapping in parallel workspaces" section.

### Default to launching a new agent instance there

If the request implies work should actually happen in the new
workspace — "explore X in a new workspace", "fix this in a new worktree",
"spin up a workspace and look into Y" — creating the workspace alone does
**not** satisfy that; an empty terminal can't explore or fix anything.
Always add `--command` to start a new coding-agent instance there in the
same call, unless the user explicitly only wants the workspace/worktree
itself with nothing running in it.

By default, launch a fresh instance of **your own agent CLI** — the same
one you're running as — so the new workspace continues in the same kind of
agent. The examples below use `claude` as a concrete stand-in; substitute
whatever CLI actually applies (`claude`, `codex`, `gemini`, `aider`, …),
and if the user names a specific agent, use that one.

`--command`'s value is **typed as literal keystrokes into the new
terminal's real interactive login shell** (whatever `$SHELL` resolves to
for the user — zsh, bash, etc.), followed by Enter — it is not tokenized
or exec'd by Casper itself. Because it's the user's actual login shell, it
already re-sources that shell's own profile (`~/.zshrc`, `~/.bash_profile`,
...) and rebuilds `PATH` on its own, exactly like a normal (commandless)
Casper terminal. That means a bare invocation of the agent CLI just
works — no need to re-export `$PATH` and no `/bin/sh -c` wrapping:

```bash
casper workspace new <name> --command "<agent-cli> <name-flag> <name>"   # e.g. claude -n <name>
```

### Naming the session after the workspace

Give the new instance a session name, so the user can tell it apart from
every other session in their agent's session list instead of renaming it
by hand. Name it after the workspace: the same `<name>` goes to `workspace
new` and to the agent CLI's name flag, in the same call.

Only some agent CLIs take a name at launch:

| Agent CLI | `<name-flag>` |
|---|---|
| `claude` | `-n` (long form `--name`): shown in the prompt box, the `/resume` picker and the terminal title |
| `codex` | none |
| `gemini` | none |
| `opencode` | none: its `--title` belongs to `opencode run`, which is not interactive |
| `aider` | none |

An agent CLI without one is launched unnamed: drop `<name-flag> <name>`
from the command, and never pass another flag in its place.

`codex` takes one flag of another kind: launch it as `codex --no-daemon`.
Without it, Codex runs the session in a background server shared by every
Codex session of the user (one per `CODEX_HOME`), with the environment of
the terminal that started that server. The new instance's hooks and
`casper` calls would then reach that terminal's workspace rather than the
new one, so the integration switches itself off for the session unless
that server was started from the same workspace.

The command is typed before Casper replies, so pick a `<name>` that Casper
keeps exactly as you typed it: lowercase ASCII letters, digits and single
`-` between words (`fix-login`, `review-auth`), already in the form the
sanitizer above would produce. The reply's `name` is then that same
string, and so is the session's. Such a name is also shell-safe: with no
space, quote, `$`, backtick or glob character in it, it needs no quoting
when retyped as keystrokes.

### Giving that instance a task to work on

To have the new instance start on a specific task right away (e.g. "run a
code review in a new workspace") rather than opening an empty agent
prompt, give it an initial prompt. **Write the prompt/context to a
temporary file and have the agent read it in — do not pass it inline on
the command line.** The `--command` value is retyped verbatim as literal
keystrokes into the target shell, so any non-trivial context (multi-line,
quotes, backticks, `$`, long text) is fragile that way; a temp file
sidesteps all of it and keeps the launch command short. This matters even
more here, where the prompt is usually a self-contained handoff (see
below).

Put the file **outside any repository** — use `mktemp` under the system
temp dir — so it can never be staged or committed. Never place it inside
the workspace/worktree, and never commit it. Prefer **Markdown** for the
file (give it a `.md` extension) so the context stays well-structured and
readable. Write the file's instructions in **English**, regardless of the
language of this conversation. Write the full context to the file, then
give the agent a **very short** inline prompt that just tells it to read
that file — do **not** `cat` the file into the prompt:

```bash
# mktemp only substitutes trailing Xs (BSD/macOS), so add the .md after.
prompt_file="$(mktemp /tmp/casper-agent-prompt.XXXXXX)" && mv "$prompt_file" "$prompt_file.md" && prompt_file="$prompt_file.md"
cat > "$prompt_file" <<'EOF'
Review the diff in this workspace for bugs.
<...the full, self-contained context goes here...>
EOF
casper workspace new <name> \
  --command "<agent-cli> <name-flag> <name> \"Read the instructions in $prompt_file and follow them.\""   # e.g. claude -n <name> "Read the instructions in /tmp/… and follow them."
```

The `$prompt_file` path is expanded in your shell, so the launched agent
receives a short instruction naming the file and reads the real context in
itself. The file must still exist when that instance starts; it lives in
the temp dir, stays out of version control, and the OS reclaims it later.

`--command` is a one-shot instruction, not part of the persisted terminal
state — `casper terminal list` never reports a `"command"` field (for this
or any terminal), so don't use its absence to infer the launch failed.

### Offloading a topic to an isolated instance instead of doing it here

The strongest use of a new workspace is to hand a whole topic off to a
separate agent instance in its own worktree, keeping the current session
free. Two ways it starts:

- **The user asks** — "traite ça dans un worktree séparé", "lance une
  instance dédiée", "handle X in isolation". Primary path: create the
  workspace and launch the instance with the task, as above.
- **You may propose it** — on your own judgment, when the topic fits the
  criteria below. Proposing is not launching: you may *suggest* offloading,
  but you may **not** create the workspace or start the instance until the
  user says go.

Propose offloading when the topic is:
- **substantial and self-contained** — a distinct feature, fix, or
  investigation, not a quick inline edit;
- **long-running or parallel** — doing it here would block this session or
  interleave badly with what you're already working on;
- **disposable or experimental** — you want a throwaway sandbox worktree
  that can't touch the current one;
- **tangential** — chasing it here would derail this session's focus.

Do **not** propose it for trivial or inline work, or for work that depends
on this workspace's **uncommitted** state: `workspace new` branches from a
committed ref (`--base`), so your current dirty tree won't be in the new
worktree.

When you do offload, remember the launched instance starts with a **blank
context window** — it can't see this conversation. Make the handoff
self-contained: name the files, the decisions already settled, and the
constraints it must respect. Write that context into the temp file (as
above), not into the inline prompt — the inline prompt stays a short
"read the instructions in this file and follow them".

Whatever the trigger, only *create the workspace or launch the instance*
once the user has explicitly agreed — never act on your own judgment
(propose, don't act). This mirrors the existing rule not to create a Git
branch without being asked: `workspace new` always creates one.

### Reporting workspaces: check first

What you launched is history, not state. The user, another agent or the
instance itself can merge, delete or finish a workspace at any moment, and
nothing tells you, so a list of launches kept in your head goes stale
silently. One session launched workspaces one after another over a long
conversation, then ended a reply with "five instances now run in parallel:
A, B, C, D, E" without checking: three had already been merged and deleted.

Before any sentence about which workspaces exist, are open, still running or
finished, in that same turn:

1. Run `casper workspace list` (and `casper workspace current` when the
   claim is about this one). Match entries by the `workspace` id or `name`
   that `new` replied with.
2. Report only what it shows. A workspace you launched that is missing from
   it is gone — merged or deleted — not running.
3. Word anything you did not check this turn as history: "I launched X and Y
   earlier", not "X and Y are running".

Right after a launch, the `new` reply is that check for the workspace: it
exists. It is not one for the instance, whose command was only typed into a
terminal: say "launched", not "running".

What an instance is doing — busy, done, waiting on the user — is a separate
claim, and `list` does not show it: a listed workspace may hold an instance
that finished long ago, or an empty shell. The source is that workspace's
sidebar state, which the instance's own hooks write:

```bash
casper status get --workspace <id-or-name>   # {"status":"working","workspace":"..."}
```

Say that this is what you checked. It is only as good as that instance's
integration: `unknown`, or an agent CLI without these hooks, tells you
nothing, so say so instead of guessing. If you checked nothing, or a check
failed, say that too.

## Deleting a workspace: explicit request only, and irreversible

```bash
casper workspace delete [--workspace <id-or-name>]
```

deletes a workspace — its worktree folder, its Git branch, and its UI
entry — **immediately**. There is no confirmation prompt and no
`--force`/`-y` gate anywhere in the CLI; calling the command is the only
confirmation there is, and it cannot be undone. `--workspace <id-or-name>`
targets a workspace other than this one; omitted, it deletes this one.

This is a plain, unconditional delete: it does **not** merge or otherwise
preserve the branch's commits anywhere first — once the branch and
worktree are gone, that work is gone with them. Use this when the user
wants to discard the workspace's work entirely; use the "Closing
(merging)" procedure below when they want to keep it.

Only run this when the user explicitly asks. Because this discards the
workspace's work with no undo, **confirm with the `AskUserQuestion` tool
before calling `delete`** — don't settle for a free-text prompt and don't
proceed on implied agreement. Ask a single question whose `header` is
something like "Delete workspace" and whose body names the exact workspace
(id or name) about to be deleted and makes clear its branch and commits go
with it. Offer a "Delete" option first and a "Cancel" option; only run the
command if the user picks the confirming option (or answers "Other" with an
unambiguous go-ahead). This matters most when there's any ambiguity about
*which* workspace — the CLI itself won't stop a mistaken call. (It refuses
to delete a Space's primary workspace on its own: `"cannot delete the
primary workspace"`.)

## Offering to merge and close: when the work is done

When you finish the work in a worktree workspace, don't stop at "done" and
don't offer a bare merge: offer to **merge and close the workspace**. A merge
alone leaves behind a workspace, a worktree and a branch nobody needs.

This takes over the merge option of any generic "finish the branch" workflow
you also follow. Where its menu says "merge locally into the base branch",
offer "Merge and close the workspace" instead, and when the user picks it, run
the closing procedure below rather than that workflow's own merge and cleanup:
`git worktree remove` and `git branch -d` go behind Casper's back. Its other
options (open a pull request, keep the branch as is) can stay.

Offer it only when all of these hold:

- **This is not the Space's primary workspace.** Compare `git rev-parse
  --show-toplevel` with the first line of `git worktree list`: the same path
  means the primary one. There is nothing to close there, and the CLI refuses
  to delete it.
- **The work is finished**, and its tests and checks pass.
- **There is something to merge**: commits the origin branch lacks, or changes
  still to commit. For uncommitted changes, name the commit in the offer
  ("commit, merge and close the workspace"), so the choice covers it too.

Name the workspace's branch and the origin branch in the offer, and say that
the workspace, with its worktree and branch, is deleted after the merge. Ask
it as a question, not as a closing remark ("I can merge it if you'd like"): it
is a blocked state, so notify and set `blocked` as for any other.

**An offer is not a go-ahead.** Merge and delete nothing until the user picks
it. Once they do, that choice is the explicit confirmation the procedure below
needs: run its five steps, stop rules included, without asking again.

## Closing (merging) a workspace: explicit request only, destructive, and irreversible

"Close this workspace" or "merge this workspace/worktree" means running
this exact five-step procedure — not just `casper workspace delete`. If
the user instead wants to throw the workspace's work away without merging
it anywhere, that's the plain delete described above, not this procedure —
confirm which one they mean if it's unclear.

1. Identify the origin branch (the branch this workspace's branch forked
   from — most often `main`).
2. Verify the current branch **and** the origin branch are both clean.
   Stop if either has uncommitted or untracked changes.
3. `git rebase` the current branch onto the origin branch.
4. Merge the current branch into the origin branch with an explicit merge
   commit.
5. Close (delete) the current workspace.

**Confirm the plan before running any of steps 3-5 — unless the user's
request has already clearly confirmed it.** If the user has explicitly
asked to close/merge a specific workspace (the target and the
merge-not-discard intent are both unambiguous), that request *is* the
confirmation: skip the extra prompt and go straight to steps 1-5. So is
picking "merge and close the workspace" when you offered it.

Only ask with the `AskUserQuestion` tool when something is genuinely
unclear — which workspace to close, or whether the user means merge
(this procedure) versus discard (the plain `delete` above). When you do
ask, don't settle for a free-text prompt and don't proceed on implied
agreement. Ask a single question whose `header` is something like "Close
workspace" and whose body states the origin branch, both worktree paths,
and which workspace will be deleted. Offer a "Confirm" option first (so it
reads as the recommended path) and a "Cancel" option; only run steps 3-5
if the user picks the confirming option (or answers "Other" with an
unambiguous go-ahead).

**If any step fails, stop the whole procedure immediately.** Don't attempt
the remaining steps, don't auto-resolve conflicts, and don't delete the
workspace unless Step 4's merge actually succeeded — a conflict that looks
trivial still means stop and let the user decide.

### Step 1: identify the origin branch

```bash
git worktree list
```

The first line is the Space's primary worktree — its branch is the origin
branch (usually `main`). Record its path as `<origin-path>` and its branch
as `<origin-branch>`.

### Step 2: verify both branches are clean

```bash
git -C <current-workspace-path> status --porcelain
git -C <origin-path> status --porcelain
```

Any output (staged, unstaged, or untracked) means that tree is dirty.
**Stop here and report which branch is dirty** — never rebase or merge a
dirty tree.

### Step 3: rebase

```bash
cd <current-workspace-path>
git rebase <origin-branch>
```

On conflict: **stop**, report the conflicting files, and leave the rebase
in progress for the user to resolve (or run `git rebase --abort` if they'd
rather cancel). Do not proceed to Step 4.

### Step 4: merge with a merge commit

```bash
cd <origin-path>
git merge --no-ff <current-branch>
```

`--no-ff` is required — a fast-forward merge would satisfy "merge" but not
"with a merge commit". On conflict: **stop**, report the conflicting files,
and leave the merge in progress for the user to resolve (or
`git merge --abort`). Do not proceed to Step 5.

### Step 5: close the workspace

```bash
casper workspace delete --workspace <current-workspace-id-or-name>
```

Run this from `<origin-path>` (or any workspace other than the one being
closed) — deleting removes that worktree folder out from under the shell's
CWD if run from inside it. Only run this after Step 4's merge succeeded.

When the workspace being closed is your own, its terminals go with it, and
your session with them. Write everything the user still needs to read (the
merge commit, test results, leftovers) before this command, not after it.

## When a command fails

If the command fails or `casper` isn't found, tell the user — a workspace
operation they think happened is worse than one they know did not.
