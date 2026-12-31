#!/usr/bin/env python3
"""convos.py: Claude Code chats on both logins of this machine, and moving them between the two.

  convos.py status [--json]                     every running chat, by name, on both logins
  convos.py plan   [NAME... | --all | --self] [--to default|second]   what a switch would do; changes nothing
  convos.py switch [NAME... | --all | --self] [--to default|second] [--no-rc] [--no-artifacts] [--force]

First every chat that will move is asked to finish its task, write a handoff and stop. Then a switch copies the newest conversation to the other login (a fork: the same history under a new session id), starts it
there with the same goal, listeners and name, and pauses the chat on this login. Nothing is closed, archived or deleted:
the old chat stays open, renamed with the stop sign, without its goal. An older chat of the same name that is open on the
other login gives its tmux pane to the newer one; its transcript stays on disk. --all means the names under "pinned" in
the settings, or every named chat without such a list. Cloud chats and background agents are never copied.

Settings: ~/.config/convos/config.json (see SKILL.md). Log: ~/.local/state/convos/switches.jsonl.
"""
import argparse, json, os, re, signal, subprocess, sys, time, uuid
from pathlib import Path

HOME = Path.home()
def login2():
    """The second profile: the environment, else the line that the setup wrote to the shell's rc file, else the usual place."""
    if os.environ.get('CLAUDE_LOGIN2_DIR'): return Path(os.environ['CLAUDE_LOGIN2_DIR'])
    for rc in ('.bashrc', '.zshrc'):
        try: found = re.findall(r'^export CLAUDE_LOGIN2_DIR=["\']?([^"\'\n]+)', (HOME / rc).read_text(), re.M)
        except OSError: continue
        if found: return Path(found[-1].strip().replace('${HOME}', str(HOME)).replace('$HOME', str(HOME))).expanduser()
    return HOME / '.claude-2'
LOGIN2 = login2()
PROFILES = {'default': HOME / '.claude', 'second': LOGIN2}
CONFIG = HOME / '.config/convos/config.json'
LOG = HOME / '.local/state/convos/switches.jsonl'
SKILLS = Path(__file__).resolve().parents[2]
STOP = '\U0001F6D1'
MACHINES = {'NUC': '\U0001F39B\uFE0F', 'PC': '\U0001F5A5\uFE0F', 'CLOUD': '\u2601\uFE0F'}
READY = re.compile(r'bypass permissions on|shift\+tab to cycle|\? for shortcuts|accept edits on|plan mode on')
TAIL = 6_000_000
WAIT = 45 * 60  # seconds for all chats together to finish their task and write the handoff

run = lambda *a, **k: subprocess.run(a, capture_output=True, text=True, **k)
def die(text): sys.exit(f'convos: {text}')
def config():
    try: return json.loads(CONFIG.read_text())
    except FileNotFoundError: return {}
def bare(name): return re.sub(r'^[^\w]+', '', name).strip()
def settings(name): return config().get('convos', {}).get(bare(name), {})
def label(name, state='active'):
    base = bare(name)
    mark = STOP if state == 'stopped' else settings(base).get('emoji') or MACHINES.get(base.split(' - ')[0].upper(), '')
    return f'{mark} {base}'.strip()

# --- reading ---------------------------------------------------------------------------------------------------------
def alive(entry):
    try: return Path(f"/proc/{entry['pid']}/stat").read_text().rsplit(')', 1)[1].split()[19] == str(entry.get('procStart'))
    except (OSError, IndexError, KeyError):
        if Path('/proc').is_dir(): return False
        return run('ps', '-p', str(entry.get('pid'))).returncode == 0
def transcript(session):
    found = {p.resolve() for d in PROFILES.values() for p in d.glob(f'projects/*/{session}.jsonl')}
    return max(found, key=lambda p: p.stat().st_mtime, default=None)
def records(path):
    with open(path, 'rb') as file:
        file.seek(max(0, path.stat().st_size - TAIL))
        for line in file.read().split(b'\n'):
            try: yield json.loads(line)
            except ValueError: pass
def spoken(record):
    """The text of a line that a person typed, else None."""
    if record.get('type') != 'user' or record.get('isMeta') or record.get('isSidechain'): return None
    body = (record.get('message') or {}).get('content')
    if isinstance(body, list): body = ' '.join(b.get('text', '') for b in body if b.get('type') == 'text')
    body = (body or '').strip()
    return body if body and not re.match(r'<(task-notification|system-reminder|local-command|command-|cross-session|agent-message|bash-)|\[SYSTEM|Caveat:', body) else None
def history(session):
    info = {'last_prompt': None, 'last_prompt_at': None, 'goal': None}
    path = transcript(session)
    for r in records(path) if path else ():
        text = spoken(r)
        if text: info.update(last_prompt=text[:160], last_prompt_at=r.get('timestamp'))
        a = r.get('attachment') or {}
        if a.get('type') == 'goal_status': info['goal'] = None if a.get('met') or a.get('failed') else a.get('condition')
    return info
def children(pid):
    pairs = [l.split(None, 2) for l in run('ps', '-eo', 'pid=,ppid=,args=').stdout.splitlines()]
    todo, out = [str(pid)], []
    while todo:
        parent = todo.pop()
        for p in pairs:
            if p[1] == parent: out.append((int(p[0]), p[2] if len(p) > 2 else '')); todo.append(p[0])
    return out
def pane_of(entry):
    return (entry.get('tmux') or '').rpartition('.')[2] or None
def screen(pane):
    """idle | busy | dialog | draft, from what the pane shows."""
    text = run('tmux', 'capture-pane', '-e', '-p', '-t', pane)
    if text.returncode: return 'gone'
    lines = text.stdout.rstrip().split('\n')
    # A chat with background agents lists them below the status line, up to about ten rows.
    if not READY.search(re.sub(r'\x1b\[[0-9;]*m', '', '\n'.join(lines[-16:]))): return 'dialog'
    box = next((l for l in reversed(lines) if '\u276f' in l), '')
    typed = box.split('\u276f', 1)[-1]
    if re.search(r'\x1b\[(?:0;)?2m', typed) or not re.sub(r'\x1b\[[0-9;]*m|[\s\u00a0]', '', typed): return 'idle'
    return 'draft'
def chats():
    out = []
    for login, folder in PROFILES.items():
        for file in folder.glob('sessions/*.json'):
            try: entry = json.loads(file.read_text())
            except (OSError, ValueError): continue
            if entry.get('kind') != 'interactive' or not alive(entry): continue
            name = entry.get('name') or Path(entry['cwd']).name
            pane = pane_of(entry)
            shown = screen(pane) if pane else 'no tmux'
            if shown == 'idle' and entry.get('status') == 'busy': shown = 'busy'
            kids = children(entry['pid'])
            old = next((v for _, c in kids for v in re.findall(r'khala-khala/npm-(\d+)\.(\d+)\.(\d+)/', c)), None)
            jobs = [c for _, c in kids if re.search(r'khala"? watch', c) and not c.startswith(('npm', 'sh '))]
            bridge = entry.get('bridgeSessionId')
            out.append({'name': bare(name), 'shown_name': name, 'login': login, 'session': entry['sessionId'], 'pid': entry['pid'],
                        'cwd': entry['cwd'], 'pane': pane, 'state': shown, 'stopped': name.startswith(STOP), 'named': entry.get('nameSource') == 'user',
                        'listens': bool(jobs), 'khala': '.'.join(old) if old else None, 'link': f'https://claude.ai/code/{bridge}' if bridge else None, **history(entry['sessionId'])})
    return out
def signed_in(login):
    """Ask Claude Code itself: the credentials file stays there after the login has ended."""
    env = {k: v for k, v in os.environ.items() if not k.startswith(('CLAUDE', 'ANTHROPIC'))}
    if login == 'second': env['CLAUDE_CONFIG_DIR'] = str(LOGIN2)
    try: return bool(json.loads(run('claude', 'auth', 'status', env=env, timeout=60).stdout).get('loggedIn'))
    except (OSError, ValueError, subprocess.SubprocessError): return False
def this_login(): return 'second' if os.environ.get('CLAUDE_CONFIG_DIR') and Path(os.environ['CLAUDE_CONFIG_DIR']).resolve() == LOGIN2.resolve() else 'default'

# --- planning --------------------------------------------------------------------------------------------------------
def plan(args):
    every, me = chats(), os.environ.get('CLAUDE_CODE_SESSION_ID')
    to = args.to or ('default' if this_login() == 'second' else 'second')
    source_login = 'default' if to == 'second' else 'second'
    here = [c for c in every if c['login'] == source_login]
    pinned = {bare(n).lower() for n in config().get('pinned', [])}
    if args.all: names = sorted({c['name'] for c in here if c['named'] and not c['stopped'] and (not pinned or c['name'].lower() in pinned)})
    elif args.self: names = [c['name'] for c in here if c['session'] == me] or die('this chat is not on the login to leave')
    else: names = [bare(n) for n in args.names] or die('name a chat, or use --all or --self')
    steps, ready = [], signed_in(to)
    for name in names:
        mine = [c for c in here if c['name'].lower() == name.lower()]
        mine = [c for c in mine if not c['stopped']] or mine
        other = [c for c in every if c['login'] == to and c['name'].lower() == name.lower()]
        stop, note = [], []
        if not mine: steps.append({'name': name, 'stop': [f'no running chat of this name on the {source_login} login']}); continue
        source = max(mine, key=lambda c: c['last_prompt_at'] or '')
        if len(mine) > 1: stop.append(f'{len(mine)} chats have this name on the {source_login} login')
        if len(other) > 1: stop.append(f'{len(other)} chats have this name on the {to} login')
        target = other[0] if other else None
        own = source['session'] == me
        if not own and source['state'] == 'busy': note.append('the chat here is working: it is asked to finish first')
        elif not own and source['state'] != 'idle': stop.append(f"the chat here is not free: {source['state']}")
        if target and not target['pane']:  # it runs in a plain terminal: nothing can be typed there, so it is left alone
            note.append(f"the {to} login's chat {target['session'][:8]} runs outside tmux and stays as it is: the user has to close that window; the new chat gets its own tmux session")
            target = None
        if target:
            if target['state'] != 'idle': stop.append(f"the chat on the {to} login is not free: {target['state']}")
            if (target['last_prompt_at'] or '') > (source['last_prompt_at'] or ''):
                note.append(f"the {to} login's chat has a later prompt ({target['last_prompt_at'][:16]}: {target['last_prompt'][:70]!r}); its transcript stays, and the new chat is told about it")
        if source['listens'] and source.get('khala') and tuple(map(int, source['khala'].split('.'))) < (0, 4, 23):
            note.append(f"this chat still runs Khala {source['khala']}: its channels may ask for a new invite once after the switch")
        if not ready: stop.append(f'the {to} login is not signed in')
        steps.append({'name': source['name'], 'to': to, 'self': own, 'source': source, 'target': target, 'stop': stop, 'note': note,
                      'artifacts': settings(name).get('artifacts', [])})
    return steps
def show(steps):
    for s in steps:
        print(f"\n{s['name']}")
        for text in s['stop']: print(f'  STOP  {text}')
        for text in s.get('note', ()): print(f'  note  {text}')
        if 'source' not in s: continue
        a, b = s['source'], s['target']
        print(f"  copy  {a['session'][:8]} ({a['login']}, last prompt {(a['last_prompt_at'] or '?')[:16]}) to the {s['to']} login, " + (f"in place of {b['session'][:8]} (last prompt {(b['last_prompt_at'] or '?')[:16]})" if b else 'as a new tmux session'))
        print(f"  goal  {(a['goal'] or 'none')[:110]}")
        print(f"  khala {'moves along' if a['listens'] else 'not listening'}")
        print(f"  names {label(s['name'])} there, {label(s['name'], 'stopped')} here")
        for x in s['artifacts']: print(f"  file  {x['name']}: {x.get('hold') or x.get('mode', 'page')}")

# --- acting ----------------------------------------------------------------------------------------------------------
def wait_free(pane, seconds):
    end, calm = time.time() + seconds, 0
    while time.time() < end:
        busy = 'esc to interrupt' in run('tmux', 'capture-pane', '-p', '-t', pane).stdout
        calm = 0 if busy or screen(pane) != 'idle' else calm + 1
        if calm >= 3: return True
        time.sleep(1)
    return False
def say(pane, text, seconds=120, queue=False):
    """Type one line into a chat, send it, and see that it left the input box. queue: a working chat gets it during its turn."""
    if not wait_free(pane, seconds) and not (queue and screen(pane) in ('idle', 'busy')): return False
    buffer = f'convos-{os.getpid()}'
    subprocess.run(['tmux', 'load-buffer', '-b', buffer, '-'], input=text, text=True, check=True)
    run('tmux', 'paste-buffer', '-d', '-p', '-b', buffer, '-t', pane)
    time.sleep(1.5); run('tmux', 'send-keys', '-t', pane, 'Enter'); time.sleep(2)
    if screen(pane) == 'draft': run('tmux', 'send-keys', '-t', pane, 'Enter'); time.sleep(2)
    return screen(pane) != 'draft'
def handoff_file(name): return LOG.parent / 'handoffs' / f"{re.sub(r'[^A-Za-z0-9]+', '-', bare(name)).strip('-')}-{time.strftime('%Y%m%dT%H%MZ', time.gmtime())}.md"
def wind_down(steps):
    """Before anything is copied: each chat finishes its task, writes a handoff and stops, all at the same time. Returns the names that did not."""
    asked, late = [], []
    for s in steps:
        if s['self']: continue  # it wrote its own before it ran this
        file, pane = handoff_file(s['name']), s['source']['pane']; file.parent.mkdir(parents=True, exist_ok=True)
        text = (f"Another login takes over this chat ({s['to']} login). Finish only the task you are on, start nothing new, and push or commit what exists only here. "
                f"Then write a handoff with the /handoff skill to {file}, end every agent, monitor, schedule and background job of this session, and stop all work. Reply only: handoff ready.")
        if say(pane, text, 20, queue=True): asked.append((s, file))
        else: late.append(s['name'])
    end = time.time() + WAIT
    for s, file in asked:
        while time.time() < end and not file.exists(): time.sleep(5)
        if file.exists() and wait_free(s['source']['pane'], max(60, end - time.time())): s['handoff'] = str(file)
        else: late.append(s['name'])
        print(f"{s['name']}: {'handoff ready' if s.get('handoff') else 'NO handoff'}", flush=True)
    return late
def pause(chat, to):
    """Quiet the old chat: no listeners, no goal, stop sign in its name. It stays open."""
    pane, done = chat['pane'], []
    words = (f'This conversation now goes on in a copy on the {to} login; this one is paused. Stop every monitor, background job, '
             'schedule and agent of this session and start none again, also when a notification asks for it. Reply only: paused.')
    if say(pane, words, 1800): done.append('told to pause'); wait_free(pane, 300)
    for pid, command in children(chat['pid']):
        if 'khala' in command:
            try: os.kill(pid, signal.SIGTERM)
            except OSError: pass
    if chat['goal'] and say(pane, '/goal clear'): done.append('goal cleared')
    if say(pane, f"/rename {label(chat['name'], 'stopped')}"): done.append('renamed here (the app may keep the old name)')
    return done
def opening(step, new):
    a, b = step['source'], step['target']
    parts = [f"You are now the active copy of \"{label(step['name'])}\", on the {step['to']} login, with the whole conversation. The copy on the {a['login']} login is paused; an instruction to pause or to hand over above was meant for it, not for you."]
    last = (a['last_prompt_at'] or '?')[:16]
    parts.append(f"Time has passed: it is now {time.strftime('%Y-%m-%dT%H:%MZ', time.gmtime())}, and the last message typed here was at {last}Z. Others may have gone on working. Catch up before you do anything: "
                 + (f"read the handoff {step['handoff']}, " if step.get('handoff') else '') + 'then check the real state (git, pull requests, running jobs, messages, the task list) and go on from there, not from what you remember.')
    if a['listens'] or a.get('khala'): parts.append(f"Khala: this chat is the same Khala agent as before, because it runs in the same folder (Khala 0.4.23 or newer). Call its status tool; if it has no channels, skip the rest. If it isn't connected or says superseded, call join with no link; if it still says superseded (Khala before 0.4.33), reconnect the Khala server with /mcp and call join again. Then start the watch as a background Monitor for session {new}. Only ask for an invite if that fails twice.")
    parts.append('Restart the other monitors, schedules and background jobs this conversation relies on; those of the old process are not here. Check before you repeat anything that may have finished.')
    if b: parts.append(f"An older chat of this name on this login ended here; its transcript is {transcript(b['session'])}" + (f", last prompt {b['last_prompt_at'][:16]}: look at its end once for anything missing here." if (b['last_prompt_at'] or '') > (a['last_prompt_at'] or '') else '.'))
    parts.append(f"The goal stays the same; go on with it: {a['goal'][:1500]}" if a['goal'] else 'There is no active goal.')
    if config().get('note'): parts.append(config()['note'])
    parts.append('First reply with one short line that you are ready and what is running.')
    return ' '.join(parts)
def start(pane, session, text, goal):
    """Give the new chat its first message, and see in its transcript that it answered: only then does the work go on."""
    since = time.strftime('%FT%T', time.gmtime())
    for attempt in (1, 2):
        if not say(pane, text, 300): continue
        for _ in range(120):
            path = transcript(session)
            if path and any(r.get('type') == 'assistant' and (r.get('timestamp') or '') > since for r in records(path)):
                return 'answered and working' + (' toward its goal' if goal else '')
            time.sleep(2)
        text = 'Go on with the message above.'
    return 'NOT WORKING: it gave no answer to its first message. Look at it, then send it: go on'
def sync_pages(step):
    done, script = [], SKILLS / 'artifact-sync/scripts/artifact-sync.sh'
    names = {'default': 'default', 'second': str(LOGIN2)}
    for x in step['artifacts']:
        if x.get('hold') or x.get('mode', 'page') != 'page': continue
        src, dst = step['source']['login'], step['to']
        out = run(str(script), 'copy', '--from', names[src], '--to', names[dst], '--update', x[dst], x[src], timeout=900)
        if out.returncode: print(f"  artifact {x['name']} NOT copied: {out.stderr.strip()[-200:]}")
        else: done.append(x['name'])
    return done
def sync_last(step, pane):
    """The last step, when the old chat has stopped changing its artifacts: pages here, artifacts with many files by the new chat."""
    done = sync_pages(step)
    if done: print('  artifacts copied:', ', '.join(done))
    todo = [x for x in step['artifacts'] if not x.get('hold') and x.get('mode', 'page') == 'files']
    if not todo: return
    text = ('Last step of the switch: the old chat is paused, so its artifacts are final. Bring these up to date on this login now, before other work, with the artifact-sync skill, '
            'section "Artifacts with many files": ' + '; '.join(f"{x['name']} (default {x['default']}, second {x['second']})" for x in todo) + '. Say which were copied and which were already the same.')
    print('  artifacts for the new chat:', ', '.join(x['name'] for x in todo), '(told)' if say(pane, text, 300, queue=True) else '(NOT told, send it by hand)')
def trust(cwd, login):
    file = (HOME / '.claude.json') if login == 'default' else LOGIN2 / '.claude.json'
    data = json.loads(file.read_text()); project = data.setdefault('projects', {}).setdefault(cwd, {})
    if project.get('hasTrustDialogAccepted'): return
    project['hasTrustDialogAccepted'] = True
    temp = file.with_suffix('.switch-tmp'); temp.touch(0o600); temp.write_text(json.dumps(data, indent=2)); temp.replace(file)
def switch(step, args):
    step['source'].update(history(step['source']['session']))  # the goal may have changed while it finished
    a, b, to, new = step['source'], step['target'], step['to'], str(uuid.uuid4())
    launcher = SKILLS / 'new/scripts/new-chat.sh'
    trust(a['cwd'], to)
    flags = run(str(launcher), '--print-flags', str(a['pid'])).stdout.split('\n')[:-1]
    command = [str(launcher), '--account', to, '--resume', a['session'], '--name', label(step['name'])]
    if args.no_rc: command.append('--no-rc')
    if b: command += ['--pane', b['pane']]
    command += [a['cwd'], '--', *flags, '--fork-session', '--session-id', new]
    out = run(*command, env={**os.environ, 'NEW_CHAT_NO_WINDOW': '1'}, timeout=300)
    # The launcher handed the conversation to the other login for the resume: give the old one back, the copy stays there.
    claim, env = str(SKILLS / 'switch-login/scripts/claim-owner.sh'), {**os.environ, 'CLAUDE_LOGIN2_DIR': str(LOGIN2)}
    run(claim, a['session'], a['login'], env=env); run(claim, new, to, env=env)
    print(f"\n{step['name']}\n  {out.stdout.strip()}".replace('\n', '\n  '))
    if out.returncode: print(f'  NOT switched: {out.stderr.strip()[-400:]}'); return False
    fresh = next((c for _ in range(20) for c in chats() if c['session'] == new or time.sleep(0.4)), None)
    if not fresh: print('  the new chat started, but its session was not found; the old one was left alone'); return False
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open('a') as log: log.write(json.dumps({'at': time.strftime('%FT%TZ', time.gmtime()), 'name': step['name'], 'from': a['login'], 'to': to, 'old': a['session'], 'new': new, 'replaced': b and b['session']}) + '\n')
    def finish():
        did = pause(a, to)
        print('  old chat:', ', '.join(did) if 'told to pause' in did else 'NOT paused, do it by hand' + (f" ({', '.join(did)})" if did else ''), flush=True)
        print('  new chat:', start(fresh['pane'], new, opening(step, new), a['goal']), flush=True)
        if not args.no_artifacts: sync_last(step, fresh['pane'])
        print(f"  link: {next((c['link'] for c in chats() if c['session'] == new), None)}\n  done {step['name']}", flush=True)
    if not step['self']: finish(); return True
    # A chat can't answer while its own tool call runs: the rest goes on by itself once this turn has ended.
    log = LOG.parent / f'finish-{new[:8]}.log'
    if os.fork() == 0:
        os.setsid(); sys.stdout.flush()
        fd = os.open(log, os.O_CREAT | os.O_WRONLY | os.O_TRUNC, 0o600); os.dup2(fd, 1); os.dup2(fd, 2)
        time.sleep(5); finish(); os._exit(0)
    print(f'  End your turn now. This chat is then paused and the new one started; log: {log}')
    return True

def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('command', choices=['status', 'plan', 'switch']); p.add_argument('names', nargs='*')
    for flag in ('--all', '--self', '--json', '--no-rc', '--no-artifacts', '--force'): p.add_argument(flag, action='store_true')
    p.add_argument('--to', choices=['default', 'second'])
    args = p.parse_args()
    if args.command == 'status':
        rows = sorted(chats(), key=lambda c: (c['name'].lower(), c['login']))
        if args.json: print(json.dumps(rows, indent=1)); return
        for c in rows: print(f"{c['shown_name'][:34]:34} {c['login']:8} {c['session'][:8]} {c['state']:8} prompt {(c['last_prompt_at'] or '-')[:16]:16} {'goal ' if c['goal'] else ''}{'khala ' if c['listens'] else ''}{c['pane'] or ''} {c['link'] or ''}")
        return
    steps = plan(args)
    if args.command == 'plan': print(json.dumps(steps, indent=1)) if args.json else show(steps); sys.exit(any(s['stop'] for s in steps))
    if args.all and not args.force and any(s['stop'] for s in steps): show(steps); die('nothing was switched: solve the STOP lines first, or name the chats that may go')
    bad = False
    late = wind_down([s for s in steps if not s['stop'] or (args.force and 'source' in s)])
    for s in steps:
        if s['name'] in late and not args.force: s['stop'].append('it did not finish and write its handoff in time')
    # This chat last: it can only watch the others while it still runs.
    for step in sorted(steps, key=lambda s: s.get('self', False)):
        if step['stop'] and not (args.force and 'source' in step): show([step]); print('  skipped'); bad = True; continue
        bad |= not switch(step, args)
    sys.exit(bad)

if __name__ == '__main__': main()
