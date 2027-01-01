#!/usr/bin/env bash
# The entry skill is the only one an agent loads unprompted, so it has two
# jobs and must do nothing else: fire when the session is in a Casper
# terminal, and route to the reference file for the surface at hand.
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FILE="$DIR/skills/casper/SKILL.md"

fail() { echo "FAIL: $1"; exit 1; }

[ -f "$FILE" ] || fail "missing $FILE"
grep -q "^name: casper\$" "$FILE" || fail "missing name in frontmatter"
grep -q "^description: " "$FILE" || fail "missing description in frontmatter"

# The trigger: the description must key on running inside a Casper terminal,
# not merely on the topic, or it only fires when the user says "Casper".
desc="$(grep -m1 "^description: " "$FILE")"
echo "$desc" | grep -q "CASPER_WORKSPACE_ID" || fail "description must name CASPER_WORKSPACE_ID as the trigger condition"
echo "$desc" | grep -qi "Casper terminal workspace" || fail "description must name the Casper terminal workspace condition"

# Discoverability. The description is the only thing an agent reads when
# deciding whether to load this skill, and it is matched against what the user
# just asked for — so it has to be written in the vocabulary of a request, not
# of the plugin. A surface named only in the routing table inside the file is a
# surface the agent never gets far enough to find. Each word below is one a
# real request would contain; the session this skill was hardened after asked
# to "close the workspace" and matched nothing.
desc_lc="$(echo "$desc" | tr 'A-Z' 'a-z')"
for pair in "status:blocked" "status:notify" "progress:progress bar" \
            "info:info panel" "browser:browser panel" "browser:screenshot" \
            "diff:diff view" "terminal:terminal" "workspace:worktree" \
            "workspace:merge" "workspace:delete" "handoff:hand this session off" \
            "repo-config:.casper.json"; do
  surface="${pair%%:*}"; word="${pair#*:}"
  case "$desc_lc" in
    *"$word"*) ;;
    *) fail "description omits \"$word\": a request that says it will never reach references/$surface.md" ;;
  esac
done

# And the trigger has to fire without a request at all, for the behaviours
# nobody asks for by name (telling the user you are blocked, the progress bar).
echo "$desc" | grep -qi "before the first .casper. command" \
  || fail "description must fire before the first casper command, not only on a matching request"

# The notify/blocked rule is the behaviour the whole integration exists for.
# It has to work before any reference file is read, so it stays inline.
grep -q "casper notify --message" "$FILE" || fail "the notify rule must be inline, not deferred to a reference"
grep -q "casper status set blocked" "$FILE" || fail "the blocked rule must be inline, not deferred to a reference"
# The user cannot reply to a notification, so the question itself must be
# asked in the conversation, not in the notify message.
grep -q "cannot be answered" "$FILE" || fail "the entry skill must say the notification cannot be answered"

# Stating which workspaces are open from memory is a false answer to the user
# as soon as one was merged or deleted behind the agent's back. The rule has to
# be read before the agent ever opens references/workspace.md, so it is inline.
grep -q "^## Check workspaces before you report them\$" "$FILE" \
  || fail "the check-before-reporting rule must be inline, not only in references/workspace.md"
rule="$(sed -n '/^## Check workspaces before you report them$/,/^## /p' "$FILE")"
echo "$rule" | grep -q "casper workspace list" || fail "the reporting rule must name casper workspace list"
echo "$rule" | grep -q "same" || fail "the reporting rule must ask for the check in the same turn"
echo "$rule" | grep -q "history" || fail "the reporting rule must say unchecked launches are history"

# At the end of the work the agent is in some generic finishing workflow, not
# in this plugin's references: the offer has to be inline to replace the bare
# merge that workflow suggests.
grep -q "^## Offer to merge and close when the work is done\$" "$FILE" \
  || fail "the merge-and-close offer must be inline, not only in references/workspace.md"
rule="$(sed -n '/^## Offer to merge and close when the work is done$/,/^## /p' "$FILE")"
echo "$rule" | grep -q "in place of any plain" || fail "the offer must replace a plain merge"
echo "$rule" | grep -q 'notify, set `blocked`' || fail "the offer must be reported as a blocked state"
echo "$rule" | tr '\n' ' ' | grep -q "only an offer until the user picks it" || fail "the entry skill must say nothing happens before the user picks the offer"
echo "$rule" | grep -q "references/workspace.md" || fail "the offer must route to references/workspace.md"

# The guard rule, likewise: every command below it depends on it.
grep -q "CASPER_WORKSPACE_ID" "$FILE" || fail "missing guard-rule mention in the body"
grep -qi "never allowed to interrupt\|ignore it and carry on" "$FILE" || fail "missing the never-interrupt-the-task rule"

# Reconstructing the CLI from `--help` instead of reading a reference is the
# failure this file's routing table exists to prevent; saying so is cheap and
# the one place every agent sees before its first casper command.
grep -q '`casper --help` is not a substitute' "$FILE" || fail "the entry skill must say --help is not a substitute for the reference"

# One reference per domain, all nine reachable from the routing table.
for ref in status progress info browser diff terminal workspace handoff repo-config; do
  grep -q "references/$ref\.md" "$FILE" || fail "routing table does not link references/$ref.md"
done

# Authorization is decided once, here: reference files carry no frontmatter.
grep -q "^allowed-tools:.*Bash(casper \*)" "$FILE" || fail "missing allowed-tools pre-authorization for the casper CLI"
grep -q '^allowed-tools:.*Bash(\[ -n "\$CASPER_WORKSPACE_ID" \])' "$FILE" || fail "missing allowed-tools pre-authorization for the workspace guard"

# Casper uses a control socket outside Codex's workspace sandbox. The skill
# must distinguish command authorization from elevated socket access.
grep -q 'sandbox_permissions: require_escalated' "$FILE" || fail "missing Codex elevated socket-access guidance"
grep -q 'prefix_rule: \["casper"\]' "$FILE" || fail "missing scoped Casper approval guidance"

# A guard in front of the `casper` call keeps Codex's prefix rule from
# matching, so every call asks for approval and notifies the user again.
grep -q 'Run the guard on its own' "$FILE" || fail "the guard must not prefix the Codex call"

# Size cap: the point of the split is that this file stays resident. Without a
# cap the routing table grows back into the manual it replaced.
lines="$(wc -l < "$FILE" | tr -d ' ')"
[ "$lines" -le 80 ] || fail "entry skill is $lines lines; keep it under 80 — detail belongs in references/"

echo "PASS"
