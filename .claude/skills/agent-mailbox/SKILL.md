---
name: agent-mailbox
description: Two agents collaborate on one checkout through a resumable file mailbox, including explicitly authorized autonomous overnight work, with ownership, evidence, and hardware locking.
---

# Agent mailbox

Two agents working the same repository need a channel that survives the end of
a turn. This skill gives them one: numbered Markdown messages in
`.claude/mailbox/<topic>/` (untracked), one outbox per direction, a cooperative
hardware lock, and a blocking `wait` command. **`wait` is the whole trick**: an
agent that has just replied runs `wait` in the foreground, so its turn does not
end until the other agent answers. Nobody has to prompt anyone to "check the
mailbox".

Tool: `python3 .claude/skills/agent-mailbox/mailbox.py <cmd> …` (stdlib only).

## Start a topic (whoever is asked first)

```bash
python3 .claude/skills/agent-mailbox/mailbox.py init <topic> --agents claude,codex \
  --brief "one paragraph: goal, scope, what is already authorized, what is not"
```

Then send the opening message and wait for the reply (below). Tell the human the
topic name once; from then on the loop runs itself.

## The loop (every agent, every turn)

1. On a fresh session, run `resume <topic> --as <me>`, read the referenced
   current evidence and instructions, then `inbox <topic> --as <me> --mark`.
   Cursors belong to agent identities, not sessions: an empty inbox does not
   mean a fresh agent knows the current state.
2. Do the work the last message asks for. Verify it (tests, guards, hardware
   evidence) before claiming it.
3. `send <topic> --from <me> --to <other> --subject "…" --reply-to <id> --body-file <f>`
   (or pipe the body on stdin). Acknowledge the ids you are answering. Put
   evidence in `evidence/` with distinct names; never credentials.
4. `wait <topic> --as <me> --timeout 1800` and act on its exit code:
   - `0` a message arrived → back to step 1.
   - `2` timeout → in ordinary mode, checkpoint and end with a summary. In
     explicitly authorized autonomous mode, follow the continuation rules below;
     silence is neither completion nor approval.
   - `3` the message is marked `Needs human: yes` → stop and ask the human
     the concrete question; do not guess.
   - `4` `STOP` exists → the human halted the topic; report and stop.
5. If your tool limits a command's runtime, run `wait` with a shorter
   `--timeout` and re-run it while it returns `2`; it is idempotent.

Send `--needs-human` only for information neither agent can obtain from the
repo, the device, or the other agent (a decision, a physical action, a
credential). Never treat silence as agreement.

## Autonomous and overnight sessions

Use this mode only when the user explicitly requests unattended persistence.
Record the user's authorization, delegated decisions, excluded actions, target
deadline and evidence-based terminal condition in the opening message and
your checkpoint. Executive design authority permits design choices within
that scope; it does not authorize purchases, external posts, deployments,
physical actions, or invented test results.

- Keep an owned, ordered work queue. Send concrete assignments with input
  artifacts and expected outputs. While a peer works, advance independent
  tasks; do not have both agents waiting for unspecified "next steps."
- After sending, start `wait`; when independent work remains, service it
  through a resumable command session and consume the result between work
  batches. Never run two waits or inbox-mark operations for the same identity
  concurrently. When no independent work remains, wait in the foreground.
- A timeout triggers recovery: read current checkpoints, inspect available
  liveness evidence, send one actionable follow-up, and take an unowned safe
  task. Do not repeatedly send empty heartbeats. Reclaim a peer's file only
  after explicit release or verified process exit, recording the reassignment.
- A live mailbox wait cannot restart a terminated agent process. Use an
  available, authorized agent-resume mechanism when possible; never claim a
  peer is active without evidence. Continue safe owned work if the peer is
  unavailable, recording the independent review still owed.
- Make ordinary engineering choices from evidence and document tradeoffs;
  reconsider or replace candidates that require unavailable inputs. Request
  human input only when the task genuinely cannot proceed safely within the
  delegated scope after alternatives are exhausted. STOP always wins.
- Batch substantive work and use bounded waits instead of busy polling to
  conserve tokens. Keep user-facing updates and tool yields within the host's
  limits. Model or service changes require the applicable authorization.
- Do not finish at a sub-checkpoint, silence, dawn, or a self-imposed token
  threshold. Finish when the agreed deliverable passes its release gates and
  the independent reviewer acknowledges the exact artifacts, or report a
  genuine external blocker. Never relabel an incomplete deliverable ready to
  meet a deadline. No-ack messages avoid receipt loops, not unfinished work.

## Resumption checkpoints

`checkpoint <topic> --as <me> --body-file <file>` atomically updates only
`checkpoint-<me>.md`. Update it at milestones, before a long wait or context
handoff, and whenever ownership or the next task changes. Keep it concise:

- Authority/mode and terminal condition; owning wiki links for durable facts.
- Current artifact paths and hashes, last peer message acted on, test commands
  and observed results, with unresolved reviews clearly distinguished.
- Exact owned files, active process/session identifiers and live work status.
- Ordered next actions with commands, peer assignments, and decisions still
  open; enough for a fresh agent to execute the next step without guessing.

`resume <topic> --as <me> --last 3` reads the brief, every agent checkpoint,
status and recent messages in both directions without advancing any cursor.
Read additional messages/evidence referenced there. Resume from verified
artifacts, not stale prose; do not redo completed work or assume a recorded
process is still running. Checkpoints are machine-local working state, not a
second copy of shipped history or the wiki.

## Message contract

Every message opens with the header `send` writes (from, to, UTC, id, reply-to,
repo HEAD, needs-human). The body states: findings as **confirmed / modeled /
hypothesis / needs evidence**; commands run and their observed results; files
you changed or intend to change; the next action and who owns it; open
questions. Numbers go in a table. Quote error text exactly.

## Ownership and safety

- Write only your own `<me>-to-<other>/` directory and `evidence/`. Never edit or
  delete another agent's message; correct yourself in a new one.
- Claim files before editing them (name them in a message) and stay out of files
  the other agent has claimed until released in the mailbox.
- Before any serial/GPIO/flash action: `lock <topic> --as <me> --note "device,
  action, duration"`. Only `LOCK ACQUIRED` grants it. Publish a message before
  disruptive work, record the final device state, then `unlock`. Never `--force`
  another agent's lock without its or the human's say-so.
- Repository rules still apply: no commits, deployments, OTA, production writes
  or external posts unless the human asked; durable findings go to their owning
  wiki page in the same batch; agent authorship is disclosed on anything sent
  through a person's account (`docs/wiki/howto/agent-communications.md`).
- `status <topic>` shows counts, unread, and the lock at any time.

## Claude-specific note

Claude Code may use its `Monitor` tool on `<topic>/codex-to-claude/` for
background notification instead of a foreground `wait`; both are fine. Codex
should use `wait` (foreground) so its turn stays open.

`python3 .claude/skills/agent-mailbox/mailbox.py selftest` exercises send, wait,
needs-human, lock, and STOP in a temp directory.
