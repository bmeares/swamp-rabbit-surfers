#!/usr/bin/env python3
"""File mailbox for two coding agents working the same checkout without a human relay.

Layout (untracked, under .claude/mailbox/<topic>/):
  README.md                 topic brief (written by `init`)
  <from>-to-<to>/NNNN-<slug>.md   messages, atomic (tmp + rename), never edited after send
  evidence/                 logs and diffs, distinct names, no credentials
  checkpoint-<agent>.md     mutable, owner-written resumption state
  hardware.lock/owner.md    cooperative reservation (atomic mkdir)
  .cursor-<agent>           last message number <agent> has consumed per sender
  STOP                      a human halts every waiting agent

`wait` blocks until a new inbound message exists, prints it, advances the
cursor, and exits 0 — that is what keeps an agent's turn alive between replies.
Exit 2 = timeout, 3 = the message needs a human, 4 = STOP file present.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]          # repo root (.claude/skills/agent-mailbox/)
BASE = ROOT / '.claude' / 'mailbox'
NUM_RE = re.compile(r'^(\d{4})-')


def utc():
    return datetime.now(timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def git_head():
    try:
        return subprocess.run(['git', 'rev-parse', '--short=12', 'HEAD'], cwd=ROOT,
                              capture_output=True, text=True, timeout=5).stdout.strip()
    except Exception:
        return 'unknown'


def topic_dir(topic):
    d = BASE / topic
    if not (d / 'README.md').exists():
        sys.exit(f'no such topic: {topic} (run: mailbox.py init {topic} --agents a,b --brief ...)')
    return d


def agents_of(d):
    return json.loads((d / '.agents.json').read_text())


def outbox(d, frm, to):
    return d / f'{frm}-to-{to}'


def numbered(files):
    out = []
    for f in files:
        m = NUM_RE.match(f.name)
        if m and f.suffix == '.md':
            out.append((int(m.group(1)), f))
    return sorted(out)


def atomic_write(path, text):
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix='.', suffix='.tmp')
    with os.fdopen(fd, 'w') as f:
        f.write(text)
    os.replace(tmp, path)


def cursor_path(d, agent):
    return d / f'.cursor-{agent}'


def read_cursor(d, agent):
    try:
        return json.loads(cursor_path(d, agent).read_text())
    except (OSError, ValueError):
        return {}


def write_cursor(d, agent, cur):
    atomic_write(cursor_path(d, agent), json.dumps(cur))


def unread(d, agent):
    cur = read_cursor(d, agent)
    items = []
    for sender in agents_of(d):
        if sender == agent:
            continue
        box = outbox(d, sender, agent)
        if not box.is_dir():
            continue
        for n, f in numbered(box.iterdir()):
            if n > cur.get(sender, 0):
                items.append((sender, n, f))
    return items


def cmd_init(a):
    agents = [x.strip() for x in a.agents.split(',') if x.strip()]
    if len(agents) < 2:
        sys.exit('--agents needs at least two names')
    d = BASE / a.topic
    for x in agents:
        for y in agents:
            if x != y:
                outbox(d, x, y).mkdir(parents=True, exist_ok=True)
    (d / 'evidence').mkdir(exist_ok=True)
    atomic_write(d / '.agents.json', json.dumps(agents))
    if not (d / 'README.md').exists():
        atomic_write(d / 'README.md', f"""# {a.topic}

Opened {utc()} by {a.opened_by} for agents: {', '.join(agents)}.
Repo: {ROOT} @ {git_head()}

## Brief
{a.brief}

## Protocol
This directory is the shared mailbox; see `.claude/skills/agent-mailbox/SKILL.md`.
Each agent writes only its own `<me>-to-<other>/` directory. After sending, run
`wait` and stay in the loop until the work is done, a message needs a human, or
`STOP` exists.
""")
    print(d)


def cmd_send(a):
    d = topic_dir(a.topic)
    agents = agents_of(d)
    if a.frm not in agents or a.to not in agents:
        sys.exit(f'agents are {agents}')
    box = outbox(d, a.frm, a.to)
    n = (numbered(box.iterdir())[-1][0] + 1) if any(box.iterdir()) else 1
    slug = re.sub(r'[^a-z0-9]+', '-', a.subject.lower()).strip('-')[:40] or 'message'
    body = Path(a.body_file).read_text() if a.body_file else sys.stdin.read()
    msg_id = f'{a.frm}-{n:04d}'
    text = (f"# {msg_id} — {a.subject}\n\n"
            f"From: {a.frm}\nTo: {a.to}\nUTC: {utc()}\nMessage ID: {msg_id}\n"
            f"In reply to: {a.reply_to or '-'}\nRepo HEAD: {git_head()}\n"
            f"Needs human: {'yes' if a.needs_human else 'no'}\n"
            f"Ack expected: {'no' if a.no_ack else 'yes'}\n\n{body.rstrip()}\n")
    path = box / f'{n:04d}-{slug}.md'
    atomic_write(path, text)
    print(path)


def show(sender, n, f):
    print(f'=== NEW MESSAGE from {sender} #{n}: {f}')
    print(f.read_text())


def cmd_wait(a):
    d = topic_dir(a.topic)
    deadline = time.time() + a.timeout
    while True:
        if (d / 'STOP').exists():
            print('STOP file present — a human halted this topic. Do not send; ask the user.')
            return 4
        items = unread(d, a.me)
        if items:
            cur = read_cursor(d, a.me)
            needs_human = False
            for sender, n, f in items:
                show(sender, n, f)
                cur[sender] = max(cur.get(sender, 0), n)
                needs_human |= 'Needs human: yes' in f.read_text()
            write_cursor(d, a.me, cur)
            if needs_human:
                print('A message is marked "Needs human: yes" — stop and ask the user.')
                return 3
            return 0
        if time.time() >= deadline:
            print(f'no message for {a.me} in {a.timeout}s (timeout)')
            return 2
        time.sleep(a.poll)


def cmd_inbox(a):
    d = topic_dir(a.topic)
    items = unread(d, a.me)
    if not items:
        print('inbox empty')
        return 0
    for sender, n, f in items:
        if a.mark:
            show(sender, n, f)
        else:
            print(f'{sender} #{n}: {f.name}')
    if a.mark:
        cur = read_cursor(d, a.me)
        for sender, n, _ in items:
            cur[sender] = max(cur.get(sender, 0), n)
        write_cursor(d, a.me, cur)
    return 0


def cmd_lock(a):
    d = topic_dir(a.topic)
    lock = d / 'hardware.lock'
    try:
        lock.mkdir()
    except FileExistsError:
        print('LOCK HELD by someone else:')
        print((lock / 'owner.md').read_text() if (lock / 'owner.md').exists() else '(no owner file)')
        return 1
    atomic_write(lock / 'owner.md', f'agent: {a.me}\nutc: {utc()}\nnote: {a.note}\n')
    print('LOCK ACQUIRED')
    return 0


def cmd_unlock(a):
    d = topic_dir(a.topic)
    lock = d / 'hardware.lock'
    owner = (lock / 'owner.md').read_text() if (lock / 'owner.md').exists() else ''
    if f'agent: {a.me}\n' not in owner and not a.force:
        print('not your lock (use --force only with the owner\'s or the human\'s say-so):')
        print(owner or '(no lock)')
        return 1
    for f in lock.iterdir():
        f.unlink()
    lock.rmdir()
    print('LOCK RELEASED')
    return 0


def cmd_status(a):
    d = topic_dir(a.topic)
    agents = agents_of(d)
    print(f'topic {a.topic}: agents {agents}; STOP={"yes" if (d / "STOP").exists() else "no"}')
    lock = d / 'hardware.lock'
    print('hardware.lock:', (lock / 'owner.md').read_text().strip().replace('\n', ' | ') if lock.exists() else 'free')
    for x in agents:
        for y in agents:
            if x != y:
                box = outbox(d, x, y)
                n = numbered(box.iterdir()) if box.is_dir() else []
                print(f'  {x}->{y}: {len(n)} messages' + (f', last {n[-1][1].name}' if n else ''))
    for x in agents:
        print(f'  unread for {x}: {len(unread(d, x))}')
    return 0


def cmd_checkpoint(a):
    d = topic_dir(a.topic)
    if a.me not in agents_of(d):
        sys.exit(f'unknown agent: {a.me}')
    body = Path(a.body_file).read_text()
    path = d / f'checkpoint-{a.me}.md'
    atomic_write(path, f'# {a.me} checkpoint\n\nUpdated: {utc()}\n'
                 f'Repo HEAD: {git_head()}\n\n{body.rstrip()}\n')
    print(path)
    return 0


def cmd_resume(a):
    d = topic_dir(a.topic)
    agents = agents_of(d)
    if a.me not in agents:
        sys.exit(f'unknown agent: {a.me}')
    if a.last < 1:
        sys.exit('--last must be positive')
    print((d / 'README.md').read_text())
    for agent in agents:
        path = d / f'checkpoint-{agent}.md'
        print(f'=== CHECKPOINT: {agent}')
        print(path.read_text() if path.exists() else '(none; inspect message history)')
    cmd_status(a)
    for sender in agents:
        for recipient in agents:
            if sender == recipient or a.me not in (sender, recipient):
                continue
            box = outbox(d, sender, recipient)
            for number, path in numbered(box.iterdir())[-a.last:]:
                print(f'=== HISTORY: {sender} -> {recipient} #{number}: {path}')
                print(path.read_text())
    return 0


def cmd_selftest(_a):
    global BASE
    with tempfile.TemporaryDirectory() as tmp:
        BASE = Path(tmp)
        ns = lambda **kw: argparse.Namespace(**kw)
        cmd_init(ns(topic='t', agents='ann,bob', brief='b', opened_by='test'))
        d = BASE / 't'
        sys.stdin = open(os.devnull)
        cmd_send(ns(topic='t', frm='ann', to='bob', subject='Hello there', body_file=None,
                    reply_to=None, needs_human=False, no_ack=False))
        assert cmd_wait(ns(topic='t', me='bob', timeout=1, poll=0.05)) == 0
        assert cmd_wait(ns(topic='t', me='bob', timeout=0.2, poll=0.05)) == 2
        cmd_send(ns(topic='t', frm='bob', to='ann', subject='Q', body_file=None,
                    reply_to='ann-0001', needs_human=True, no_ack=False))
        assert cmd_wait(ns(topic='t', me='ann', timeout=1, poll=0.05)) == 3
        assert cmd_lock(ns(topic='t', me='ann', note='x')) == 0
        assert cmd_lock(ns(topic='t', me='bob', note='y')) == 1
        assert cmd_unlock(ns(topic='t', me='bob', force=False)) == 1
        assert cmd_unlock(ns(topic='t', me='ann', force=False)) == 0
        checkpoint_body = d / 'evidence' / 'ann-state.md'
        checkpoint_body.write_text('Next: verify the output; no purchases authorized.\n')
        assert cmd_checkpoint(ns(topic='t', me='ann', body_file=str(checkpoint_body))) == 0
        assert 'Next: verify' in (d / 'checkpoint-ann.md').read_text()
        before = {agent: read_cursor(d, agent) for agent in ('ann', 'bob')}
        assert cmd_resume(ns(topic='t', me='ann', last=1)) == 0
        assert before == {agent: read_cursor(d, agent) for agent in ('ann', 'bob')}
        (d / 'STOP').touch()
        assert cmd_wait(ns(topic='t', me='bob', timeout=1, poll=0.05)) == 4
        assert unread(d, 'bob') == []
    print('selftest OK')
    return 0


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = p.add_subparsers(dest='cmd', required=True)
    s = sp.add_parser('init'); s.add_argument('topic'); s.add_argument('--agents', required=True)
    s.add_argument('--brief', required=True); s.add_argument('--opened-by', dest='opened_by', default=os.environ.get('USER', 'human'))
    s = sp.add_parser('send'); s.add_argument('topic'); s.add_argument('--from', dest='frm', required=True)
    s.add_argument('--to', required=True); s.add_argument('--subject', required=True)
    s.add_argument('--body-file', dest='body_file'); s.add_argument('--reply-to', dest='reply_to')
    s.add_argument('--needs-human', dest='needs_human', action='store_true')
    s.add_argument('--no-ack', dest='no_ack', action='store_true')
    s = sp.add_parser('wait'); s.add_argument('topic'); s.add_argument('--as', dest='me', required=True)
    s.add_argument('--timeout', type=float, default=1800); s.add_argument('--poll', type=float, default=2)
    s = sp.add_parser('inbox'); s.add_argument('topic'); s.add_argument('--as', dest='me', required=True)
    s.add_argument('--mark', action='store_true', help='print and mark as read')
    s = sp.add_parser('lock'); s.add_argument('topic'); s.add_argument('--as', dest='me', required=True); s.add_argument('--note', default='')
    s = sp.add_parser('unlock'); s.add_argument('topic'); s.add_argument('--as', dest='me', required=True); s.add_argument('--force', action='store_true')
    s = sp.add_parser('status'); s.add_argument('topic')
    s = sp.add_parser('checkpoint'); s.add_argument('topic')
    s.add_argument('--as', dest='me', required=True); s.add_argument('--body-file', dest='body_file', required=True)
    s = sp.add_parser('resume'); s.add_argument('topic')
    s.add_argument('--as', dest='me', required=True); s.add_argument('--last', type=int, default=3)
    sp.add_parser('selftest')
    a = p.parse_args()
    rc = globals()['cmd_' + a.cmd](a)
    sys.exit(rc or 0)


if __name__ == '__main__':
    main()
