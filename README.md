# Casper integration for coding agents

[![License](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

Wires Claude Code's, Codex's, and opencode's own hook/plugin lifecycle to the
[`casper`](https://github.com/alexandreroman/casper) CLI, so a Casper
workspace's sidebar state, progress bar, info panel, and notifications update
automatically while the agent works — no changes to Casper itself required,
and no changes to the agent's own configuration or the user's project either.

## Requirements

- [Casper](https://github.com/alexandreroman/casper) — the `casper` CLI is
  only reachable inside a terminal Casper opened.
- `python3` (ships with Xcode Command Line Tools) — needed by the Claude Code
  and Codex hooks.
- opencode 2 or later, for the opencode plugin. opencode runs it in its own
  JavaScript runtime, so there is nothing else to install; Node is only
  needed to run this repository's opencode tests.

## Installation

Each agent installs the integration through its own installer. None of them
writes into another agent's configuration or into a user's project.

### Claude Code

This repository self-hosts a plugin marketplace:

```
/plugin marketplace add alexandreroman/casper-skills
/plugin install casper@casper
```

### Codex

```
codex plugin marketplace add alexandreroman/casper-skills
codex plugin add casper@casper
```

> [!IMPORTANT]
> Codex hashes every non-managed command hook. After installing, open the
> Codex TUI and run `/hooks` to review and trust this plugin's hooks — until
> they are trusted, the integration is installed but **completely inert**: no
> sidebar updates, no progress bar, no notifications. This is the single most
> likely reason the integration will look broken on Codex, so do not skip it.
> Trust is recorded against each hook's current hash, so an upgrade that
> changes a hook sends it back for review — check `/hooks` again after every
> update, not only the first install.

> [!IMPORTANT]
> In a Casper terminal, start Codex as `codex --no-daemon`. Since 0.169, Codex
> otherwise runs every session in one background server per `CODEX_HOME`,
> started with the environment of the first terminal that launched Codex. The
> hooks and the agent's own commands run there, so they would name that
> terminal's workspace, not the one you are working in. The integration checks
> for this: a session under the shared server whose directory lies outside
> that workspace stays off, and the agent is told why. Starting with
> `--no-daemon` keeps the session in your terminal, with its own workspace.

### opencode

opencode installs a plugin straight from a Git repository, so this one is
distributed exactly like the other two — no npm registry in the picture:

```
opencode plugin add github:alexandreroman/casper-skills
```

That fetches the repository and adds it to `plugins` in your global opencode
config (`~/.config/opencode/opencode.json` when you have none yet). By hand,
the same thing is:

```jsonc
{
  "plugins": ["github:alexandreroman/casper-skills"]
}
```

Any Git spec works in that slot — `github:owner/repo`, `git+https://…`,
`git+ssh://…` for a private clone — or a local checkout (a directory, never a
file). The skill arrives with the plugin; there is nothing to install
alongside it. opencode 1 cannot load this plugin, and opencode 2 ignores the
`plugin` key opencode 1 used: rename an old entry to `plugins`.

The package ships two parts, both loaded from that one entry. The server part
runs in opencode's background server, which every terminal shares; the TUI
part runs in each terminal, and is the one that knows which Casper workspace
it belongs to.

To update — say, because Casper just asked you to update the integration:

```
opencode plugin update
```

`opencode plugin check` says whether an update is waiting. The shared server
reloads the plugin as soon as it is updated; restart opencode in your
terminals so that they load the new TUI part too.

## What it does

Once it is installed there is nothing to run by hand. The agent's own
lifecycle drives the workspace:

| What the workspace shows | When |
|---|---|
| sidebar **working** | the turn starts, and again on every tool call the agent makes itself (a subagent's tool calls leave the state alone, so one still running after the turn cannot write over its `done` or `blocked`; nor, on opencode, does a call that itself runs `casper`) — and it holds when a turn ends with the progress bar still up, which is what work left running in the background looks like, or, on Claude Code, with a background subagent still running |
| sidebar **done** | the turn ends with no bar up, or the session ends — on Codex, a turn you interrupt ends the same way |
| sidebar **blocked**, plus a notification | the agent needs a decision, a credential, a login or an approval from you — a state it reported itself is never written over by the end of the turn, and one reported for a permission dialog lifts once the approved tool has run, or, on opencode, as soon as you approve it or answer the agent's question. One wait is one notification: when the agent already sent its own, the integration adds none. Claude Code holds a permission prompt's notification until the prompt has gone unanswered for a few seconds, so one you answer straight away sends none |
| progress bar | the agent's own task, plan or todo list, mirrored step by step and cleared when the work is over — an agent whose harness has no such list drives the bar itself, and that bar stands until it clears it. Codex 0.169's models run in code mode with no plan tool, so on Codex the agent drives it |
| bar cleared | the session ends, whatever set the bar |
| state, bar and info panel reset | a new session starts — a resume or a compact keeps the bar and the info panel, since that work is still the same |
| sidebar **error** | the turn ends on an API error — a rate limit, an auth or billing problem, an overloaded model. Claude Code and opencode only; Codex has no event that reports one. Every other kind of failure stays the agent's own call |

Apart from that last row, those opencode details, the delay before a Claude Code permission prompt
notifies, a background subagent holding a Claude Code turn at working, and a
turn you interrupt, which ends like any other on Codex but stays `working` on
Claude Code (whose Stop hook does not run for an interruption), the three
agents behave identically.

Outside a Casper terminal the integration does nothing at all, and it never
blocks or fails a turn even when Casper isn't running.

## What the agent can do with it

The rest is judgment no hook can infer, so it ships as a skill — `casper` —
that every session in a Casper workspace is pointed at, and that the agent
loads when a request calls for it:

- tell you it is **blocked** and notify you, instead of ending a turn quietly
  waiting on an answer
- keep the **progress bar** honest on multi-step work
- publish a plan, findings, or a summary in the **info panel**
- open a URL in the **browser panel**, screenshot it, click or type on the
  page, read its console
- open or close the **diff view**, in full or for one file
- open, list, or close extra **terminals**
- list, create, delete, or close/merge **workspaces** and their Git worktrees
- offer to **merge and close the workspace** once its work is done, instead of
  a bare merge into the main branch — nothing is merged until you pick it
- **hand this session off** to a fresh workspace, so another agent instance
  picks the work up with nothing lost
- write a repository's **`.casper.json`**

Each surface has its own reference that the agent reads only when that surface
is in play, so a session loads what it needs and no more.

## Local development / testing

No marketplace or install step is needed for local development. For Claude
Code:

```bash
claude --plugin-dir /path/to/casper-skills
```

loads this plugin for that session only. Run it from inside a Casper
workspace terminal to see the hooks fire for real.

Codex has no such flag. Point a marketplace at the checkout instead, and
reinstall after each edit — the install snapshots the source into
`$CODEX_HOME/plugins/cache/`, so a running session never sees a change and a
new session only sees the last install:

```bash
codex plugin marketplace add /path/to/casper-skills
codex plugin add casper@casper   # again after every edit; it does refresh
                                 # the cache at an unchanged version
```

`codex exec --dangerously-bypass-hook-trust` skips the `/hooks` trust prompt
for one non-interactive run, which is what makes this loop bearable.

For opencode, list the checkout in `plugins` (see above). Its `package.json`
`exports` name the server part (`casper.js`) and the TUI part (`tui.js`). To
keep a probe away from your real setup, give it its own `XDG_CONFIG_HOME`,
and either run `opencode --standalone` or give that config its own
`opencode service set port`: the shared server's port is machine-wide.

## Running the tests

```bash
for t in tests/test_*.sh tests/lib/test_*.sh; do bash "$t"; done
python3 -m unittest discover -s tests -p 'test_*.py' -v
python3 -m unittest discover -s tests/lib -p 'test_*.py' -v
node --test 'tests/opencode/*.test.js'
```

Use the quoted glob form for the opencode tests, not a bare directory —
`node --test tests/opencode` reports a phantom failure on Node 24.

## License

Apache License 2.0 — see [LICENSE](LICENSE).
