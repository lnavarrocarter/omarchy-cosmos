#!/usr/bin/env python3
"""Fleet probe for Cosmos: what the agents are doing, as numbers only.

Reads, never writes anything but its own cache:
- Hub tasks through the installed local.coordination hub_client (status,
  engine, tokens, elapsed). No prompt or summary text is passed on.
- Today's token use and prompt count from local Claude Code, Codex CLI and
  GitHub Copilot CLI session logs. Only usage numbers, record types and timestamps are read;
  message content is never copied out. Codex also reports its own plan
  limits (percent used per window), which size its fuel when present.
- Optionally (--ollama UNIT, off by default; 'system:NAME' for a system unit) the local model's own token
  counts from its systemd user journal: only the numeric llama.cpp timing
  lines are matched; every other line, including any prompt text the
  server may log, is dropped unread.

Missions without the Hub: each working turn of Claude Code, Codex or Copilot
on this computer is a "session" the scene flies as a mission, to the moon of
the project it runs in. Of a session's folder only the project's name leaves
(the git root's folder name, else the folder's own); never its path.

When the Coordination plugin is installed with its usage.py, agent numbers
come from it instead (same numbers-only rules, one shared count of today's
use per agent and model); otherwise the logs are read here.

Logs are parsed incrementally: the cache keeps a byte offset per file, so a
run only reads what was appended since the last one.
"""
import hashlib
import importlib.util
import json
import os
import re
import stat
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

HOME = Path.home()
CACHE = HOME / '.cache' / 'cosmos' / 'fleet.json'
CLAUDE_ROOT = HOME / '.claude' / 'projects'
CODEX_ROOT = HOME / '.codex' / 'sessions'
COPILOT_ROOT = HOME / '.copilot' / 'session-state'
COORDINATION = HOME / '.config' / 'omarchy' / 'plugins' / 'local.coordination'
HUB_CLIENT = COORDINATION / 'hub_client.py'
COORDINATION_USAGE = COORDINATION / 'usage.py'
# Plan quotas as the official omarchy.agents plugin writes them; the Workbench
# Hub's assigner reads the same files, so the fuel shown here is the balance
# the Hub uses to pick an agent.
OMARCHY_USAGE = HOME / '.local' / 'state' / 'omarchy' / 'agents' / 'usage'
QUOTA_STALE = 30 * 60        # seconds, as the Hub's assigner
QUOTA_MAX_FILE = 64 * 1024
AGENT_ID = re.compile(r'[a-z0-9][a-z0-9_-]{0,31}')
MAX_ROSTER = 40

AGENTS = ('claude', 'codex', 'copilot', 'local')
ENGINES = {'local', 'codex', 'claude', 'copilot'}
EVENT_WINDOW = 180          # seconds of recent prompts handed to the scene
MAX_EVENTS = 24
MAX_READ = 32 * 1024 * 1024  # bytes per file per run
MAX_FILES = 400
MAX_TOKENS = 10 ** 9
ALIAS = re.compile(r'[a-zA-Z0-9_-]{1,80}')
FINAL = ('completed', 'failed', 'cancelled')
TURN_STALE = 1800            # an open CLI turn older than this is a crashed session
HUB_RECENT = 120             # a task that finished since a poll this recent is news
CLAUDE_IDLE = 90             # Claude Code logs no turn end: this long without a record ends it
SESSION_RECENT = 120         # a session turn that ended this recently still flies a sortie
MAX_SESSIONS = 12
MAX_PROJECTS = 8
PROJECT = re.compile(r'[A-Za-z0-9][A-Za-z0-9._-]{0,79}')
UNIT = re.compile(r'(system:)?[a-zA-Z0-9][a-zA-Z0-9_.@-]{0,79}')
# llama.cpp slot timing lines, as Ollama's runner logs them. Numbers only.
OLLAMA_START = re.compile(r'\| processing task\b')
OLLAMA_PROMPT = re.compile(r'\| prompt eval time = +[0-9.]+ ms / +([0-9]{1,9}) tokens')
OLLAMA_EVAL = re.compile(r'\| +eval time = +[0-9.]+ ms / +([0-9]{1,9}) tokens')
OLLAMA_STOP = re.compile(r'\| stop processing\b')


def parse_ts(value):
    if not isinstance(value, str) or len(value) > 40:
        return None
    try:
        return datetime.fromisoformat(value.replace('Z', '+00:00')).timestamp()
    except ValueError:
        return None


def clamp_int(value, high=MAX_TOKENS):
    return value if type(value) is int and 0 <= value <= high else 0


def local_day(ts):
    return datetime.fromtimestamp(ts).strftime('%Y-%m-%d')


def claude_record(record):
    """(kind, tokens, ts, message_id) for one Claude Code log record, or None."""
    if not isinstance(record, dict):
        return None
    ts = parse_ts(record.get('timestamp'))
    if ts is None:
        return None
    kind = record.get('type')
    message = record.get('message')
    if not isinstance(message, dict):
        return None
    if kind == 'assistant':
        usage = message.get('usage')
        if not isinstance(usage, dict):
            return None
        tokens = (clamp_int(usage.get('input_tokens')) + clamp_int(usage.get('output_tokens'))
                  + clamp_int(usage.get('cache_creation_input_tokens')))
        mid = message.get('id') if isinstance(message.get('id'), str) else None
        return ('usage', tokens, ts, mid)
    if kind == 'user' and not record.get('isMeta') and not record.get('isSidechain'):
        content = message.get('content')
        if isinstance(content, str):
            return ('prompt', 0, ts, None)
        if isinstance(content, list) and content and all(
                isinstance(item, dict) and item.get('type') in ('text', 'image') for item in content):
            return ('prompt', 0, ts, None)
    return None


def codex_record(record):
    """(kind, tokens, ts, extra) for one Codex CLI log record, or None.

    kinds: prompt, usage, limits (extra = plan limit windows), meta (extra =
    'subagent' or 'user'), turn_start, turn_end.
    """
    if not isinstance(record, dict) or record.get('type') not in ('event_msg', 'response_item', 'session_meta'):
        return None
    ts = parse_ts(record.get('timestamp'))
    payload = record.get('payload')
    if ts is None or not isinstance(payload, dict):
        return None
    if record['type'] == 'session_meta':
        # Subagents (e.g. the approval "guardian") get prompts from Codex, not you.
        source = payload.get('source')
        return ('meta', 0, ts, 'subagent' if isinstance(source, dict) and 'subagent' in source else 'user')
    if record['type'] == 'response_item':
        # A typed prompt; context the CLI injects starts with a <tag> or is
        # the "# AGENTS.md instructions" preamble.
        if payload.get('type') != 'message' or payload.get('role') != 'user':
            return None
        content = payload.get('content')
        first = content[0] if isinstance(content, list) and content and isinstance(content[0], dict) else {}
        text = first.get('text')
        if isinstance(text, str):
            head = text.lstrip()[:24]
            if not head.startswith('<') and not head.startswith('# AGENTS.md'):
                return ('prompt', 0, ts, None)
        return None
    kind = payload.get('type')
    if kind == 'task_started':
        return ('turn_start', 0, ts, None)
    if kind in ('task_complete', 'turn_aborted'):
        return ('turn_end', 0, ts, None)
    if kind == 'token_count':
        info = payload.get('info')
        last = info.get('last_token_usage') if isinstance(info, dict) else None
        limits = codex_limits(payload.get('rate_limits'))
        if not isinstance(last, dict):
            return ('limits', 0, ts, limits) if limits else None
        fresh = max(0, clamp_int(last.get('input_tokens')) - clamp_int(last.get('cached_input_tokens')))
        return ('usage', fresh + clamp_int(last.get('output_tokens')), ts, limits)
    return None


def codex_limits(value):
    """Codex plan windows as [{used, resets, minutes}], numbers only."""
    if not isinstance(value, dict):
        return None
    out = []
    for key in ('primary', 'secondary'):
        window = value.get(key)
        if not isinstance(window, dict):
            continue
        used = window.get('used_percent')
        resets = window.get('resets_at')
        if type(used) not in (int, float) or not 0 <= used <= 100 or type(resets) not in (int, float):
            continue
        out.append({'used': round(float(used), 1), 'resets': int(resets),
                    'minutes': clamp_int(window.get('window_minutes'), 10 ** 6)})
    return out or None


def copilot_record(record):
    """(kind, tokens, ts, None) for one GitHub Copilot CLI event, or None.

    Prompt text fields are never accessed; a user.message only counts as a
    typed prompt when its source is null (memory, system and agent-<id>
    messages are injected).
    """
    if not isinstance(record, dict):
        return None
    kind = record.get('type')
    data = record.get('data')
    ts = parse_ts(record.get('timestamp'))
    if ts is None or not isinstance(data, dict):
        return None
    if kind == 'session.usage_record':
        usage = data.get('usage')
        if not isinstance(usage, dict):
            return None
        fresh = max(0, clamp_int(usage.get('inputTokens')) - clamp_int(usage.get('cacheReadTokens')))
        return ('usage', fresh + clamp_int(usage.get('outputTokens')), ts, None)
    if kind == 'user.message':
        return ('prompt', 0, ts, None) if data.get('source') is None else None
    if kind == 'assistant.turn_start':
        return ('turn_start', 0, ts, None)
    if kind in ('assistant.turn_end', 'session.shutdown'):
        return ('turn_end', 0, ts, None)
    return None


def record_cwd(agent, record):
    """The working folder a log record names, or None. Nothing else is read."""
    if not isinstance(record, dict):
        return None
    if agent == 'claude':
        cwd = record.get('cwd')
    elif agent == 'codex':
        payload = record.get('payload') if record.get('type') == 'session_meta' else None
        cwd = payload.get('cwd') if isinstance(payload, dict) else None
    elif agent == 'copilot':
        data = record.get('data') if record.get('type') == 'session.start' else None
        context = data.get('context') if isinstance(data, dict) else None
        cwd = context.get('cwd') if isinstance(context, dict) else None
    else:
        return None
    return cwd if isinstance(cwd, str) and cwd.startswith('/') and len(cwd) < 4096 else None


_PROJECTS = {}


def project_of(cwd, home=None):
    """The project a folder belongs to: its git root's name, else its own;
    None for the home folder itself or anything outside it."""
    home = Path(home or HOME)
    if cwd in _PROJECTS:
        return _PROJECTS[cwd]
    name = None
    try:
        path = Path(cwd)
        if path != home and home in path.parents:
            here = path
            for _ in range(8):
                if here == home:
                    break
                if (here / '.git').exists():
                    path = here
                    break
                here = here.parent
            name = path.name if PROJECT.fullmatch(path.name) else None
    except (OSError, ValueError):
        name = None
    if len(_PROJECTS) < 256:
        _PROJECTS[cwd] = name
    return name


def first_folder(cache, agent, path, key, limit=1024 * 1024):
    """The project from a log's first record (Codex, Copilot), or '' if none."""
    cache['folders'][key] = ''
    try:
        with open(path, 'rb') as handle:
            line = handle.readline(limit)
        cwd = record_cwd(agent, json.loads(line))
    except (OSError, ValueError, UnicodeDecodeError):
        return
    if cwd:
        cache['folders'][key] = project_of(cwd) or ''


def session_id(key, start):
    """A stable id for one turn of one log, without the log's path."""
    return 'session-' + hashlib.sha256(('%s|%s' % (key, start)).encode()).hexdigest()[:12]


def end_turn(cache, key, turn):
    agent, last, start = turn[0], turn[1], turn[2] if len(turn) > 2 else turn[1]
    cache['sorties'].append({'id': session_id(key, start), 'agent': agent,
                             'project': cache['folders'].get(key) or '', 'at': last})


def sessions(cache, now):
    """The scene's missions from local sessions: open turns run, turns that
    just ended fly a short sortie. Claude Code turns end after CLAUDE_IDLE."""
    for key, turn in list(cache['turns'].items()):
        if turn[0] == 'claude' and now - turn[1] > CLAUDE_IDLE:
            del cache['turns'][key]
            end_turn(cache, key, turn)
    out = []
    for key, turn in cache['turns'].items():
        if now - turn[1] > TURN_STALE or cache['sources'].get(key, ['user'])[0] == 'subagent':
            continue
        project = cache['folders'].get(key) or ''
        if project:
            cache['projects'][project] = max(cache['projects'].get(project, 0), turn[1])
        out.append({'id': session_id(key, turn[2] if len(turn) > 2 else turn[1]), 'engine': turn[0],
                    'status': 'running', 'workspace': project, 'source': 'session'})
    for sortie in cache['sorties']:
        if now - sortie['at'] <= SESSION_RECENT:
            out.append({'id': sortie['id'], 'engine': sortie['agent'], 'status': 'completed', 'recent': True,
                        'workspace': sortie['project'], 'source': 'session'})
    return out[-MAX_SESSIONS:]


def session_projects(cache):
    """Projects a session worked in today, most recent first."""
    return [k for k, _ in sorted(cache['projects'].items(), key=lambda kv: -kv[1])][:MAX_PROJECTS]


def recent_files(root, since, pattern='*.jsonl'):
    if not root.is_dir():
        return []
    found = []
    for path in root.rglob(pattern):
        try:
            if path.is_file() and not path.is_symlink() and path.stat().st_mtime >= since:
                found.append(path)
        except OSError:
            continue
        if len(found) >= MAX_FILES:
            break
    return found


def agent_totals(cache, day, agent):
    return cache['days'].setdefault(day, {}).setdefault(agent, {'tokens': 0, 'prompts': 0, 'last': 0})


def add_usage(cache, agent, totals, tokens, ts, now):
    totals['tokens'] = min(MAX_TOKENS, totals['tokens'] + tokens)
    if now - ts <= EVENT_WINDOW and cache['events'] and cache['events'][-1]['agent'] == agent:
        cache['events'][-1]['tokens'] = min(MAX_TOKENS, cache['events'][-1]['tokens'] + tokens)


def add_prompt(cache, agent, totals, ts, now):
    totals['prompts'] += 1
    if now - ts <= EVENT_WINDOW:
        cache['events'].append({'agent': agent, 'at': round(ts, 3), 'tokens': 0})


def scan(cache, agent, files, parser, now):
    """Fold newly appended records of each file into today's totals."""
    today = local_day(now)
    totals = agent_totals(cache, today, agent)
    offsets = cache['offsets']
    seen_ids = cache['message_ids']
    sources = cache['sources']
    turns = cache['turns']
    for path in files:
        key = str(path)
        try:
            size = path.stat().st_size
        except OSError:
            continue
        start = offsets.get(key, 0)
        if start > size:
            start = 0
        if start > 0 and agent in ('codex', 'copilot') and key not in cache['folders']:
            # Their folder is only in a log's first record, read before.
            first_folder(cache, agent, path, key)
        if size - start > MAX_READ:
            start = size - MAX_READ
        if start == size:
            continue
        try:
            with open(path, 'rb') as handle:
                handle.seek(start)
                chunk = handle.read(size - start)
        except OSError:
            continue
        end = chunk.rfind(b'\n')
        if end < 0:
            continue
        offsets[key] = start + end + 1
        ids = seen_ids.setdefault(key, [])
        for line in chunk[:end].split(b'\n'):
            if not line.strip():
                continue
            try:
                record = json.loads(line)
            except (ValueError, UnicodeDecodeError):
                continue
            cwd = record_cwd(agent, record)
            if cwd:
                project = project_of(cwd)
                if project:
                    cache['folders'][key] = project
            parsed = parser(record)
            if not parsed:
                continue
            kind, tokens, ts, extra = parsed
            if kind == 'meta':
                sources[key] = [extra, ts]
                continue
            # An open turn keeps the ship flying through long tool calls.
            # Claude Code has no turn events: a typed prompt starts one.
            starts = kind == 'turn_start' or (agent == 'claude' and kind == 'prompt'
                                              and sources.get(key, ['user'])[0] != 'subagent')
            if starts or key in turns:
                old = turns.get(key)
                begun = old[2] if old and len(old) > 2 and not (agent == 'claude' and starts) else ts
                if old and agent == 'claude' and starts and ts - old[1] > CLAUDE_IDLE:
                    end_turn(cache, key, old)
                turns[key] = [agent, ts, begun]
            if kind == 'turn_end' and key in turns:
                end_turn(cache, key, turns.pop(key))
            if kind in ('usage', 'limits') and isinstance(extra, list) and ts >= cache['limits'].get(agent, {}).get('at', 0):
                cache['limits'][agent] = {'at': ts, 'windows': extra}
            if kind == 'usage' and agent == 'codex' and key in sources and ts - sources[key][1] < 1:
                # A forked or subagent session first replays its parent's last usage.
                continue
            if local_day(ts) != today or kind in ('turn_start', 'turn_end', 'limits'):
                continue
            if kind == 'usage' and isinstance(extra, str):
                # Claude Code repeats a streamed message's usage on each chunk.
                if extra in ids:
                    continue
                ids.append(extra)
                del ids[:-64]
            if kind == 'prompt' and sources.get(key, ['user'])[0] == 'subagent':
                continue
            totals['last'] = max(totals['last'], ts)
            if kind == 'usage':
                add_usage(cache, agent, totals, tokens, ts, now)
            else:
                add_prompt(cache, agent, totals, ts, now)


def journal_lines(unit, cursor, since):
    """(lines, cursor) of a user unit's journal after cursor, or since a time."""
    # 'system:ollama' reads a system unit; a bare name is a user unit.
    system = unit.startswith('system:')
    name = unit[len('system:'):] if system else unit
    command = ['journalctl'] + ([] if system else ['--user']) + ['-u', name, '-o', 'short-unix', '--no-pager',
                                                                '--show-cursor', '-q']
    command += ['--after-cursor', cursor] if cursor else ['--since', '@%d' % int(since)]
    try:
        out = subprocess.run(command, capture_output=True, timeout=4, check=False).stdout
    except (OSError, subprocess.SubprocessError):
        return [], cursor
    lines = out[-MAX_READ:].decode('utf-8', 'replace').split('\n')
    for line in reversed(lines[-3:]):
        if line.startswith('-- cursor: '):
            cursor = line[len('-- cursor: '):].strip()[:400]
            break
    return lines, cursor


def scan_ollama(cache, unit, now, reader=journal_lines):
    """Local model use from Ollama's journal: tokens, requests and busy state.

    Only lines that match the numeric llama.cpp timing patterns are used; the
    rest (which may include prompt text) is discarded without being kept.
    """
    state = cache.setdefault('ollama', {})
    if state.get('unit') != unit:
        state.clear()
        state['unit'] = unit
    midnight = datetime.fromtimestamp(now).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
    lines, state['cursor'] = reader(unit, state.get('cursor'), midnight)
    today = local_day(now)
    totals = agent_totals(cache, today, 'local')
    for line in lines:
        head, _, rest = line.partition(' ')
        try:
            ts = float(head)
        except ValueError:
            continue
        if OLLAMA_START.search(rest):
            state['busy'] = ts
        elif OLLAMA_STOP.search(rest):
            state.pop('busy', None)
        else:
            match = OLLAMA_PROMPT.search(rest)
            if match:
                if local_day(ts) == today:
                    totals['last'] = max(totals['last'], ts)
                    add_prompt(cache, 'local', totals, ts, now)
                    add_usage(cache, 'local', totals, clamp_int(int(match.group(1))), ts, now)
                continue
            match = OLLAMA_EVAL.search(rest)
            if not match:
                continue
            if local_day(ts) == today:
                totals['last'] = max(totals['last'], ts)
                add_usage(cache, 'local', totals, clamp_int(int(match.group(1))), ts, now)


def load_module(path, name):
    if not path.is_file():
        return None
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_hub():
    return load_module(HUB_CLIENT, 'cosmos_hub_client')


def load_usage():
    """Coordination's usage.py when installed, else None (Cosmos reads the logs itself)."""
    try:
        module = load_module(COORDINATION_USAGE, 'cosmos_coordination_usage')
    except Exception:
        return None
    return module if module and callable(getattr(module, 'snapshot', None)) else None


class OnceHub:
    """One Hub request per probe, shared by usage.py and the task list."""
    def __init__(self, client):
        self.client = client
        self.result = None

    def snapshot(self):
        if self.result is None:
            try:
                self.result = ('ok', self.client.snapshot())
            except Exception as error:
                self.result = ('error', error)
        if self.result[0] == 'error':
            raise self.result[1]
        return self.result[1]


def usage_agents(module, now, hub_client, use_hub, ollama_unit):
    """(agents, events) in Cosmos' shape from Coordination's usage.py, or None."""
    unit = ollama_unit or getattr(module, 'DEFAULT_UNIT', None)
    try:
        data = module.snapshot(now=now, ollama_unit=unit, use_hub=use_hub and hub_client is not None,
                               hub_client=hub_client)
    except Exception:
        return None
    raw = data.get('agents') if isinstance(data, dict) else None
    if not isinstance(raw, dict):
        return None
    agents = {}
    for name in AGENTS:
        entry = raw.get(name) if isinstance(raw.get(name), dict) else {}
        last = entry.get('last_activity')
        agents[name] = {'tokens_today': clamp_int(entry.get('tokens', 0), MAX_TOKENS * 1000),
                        'prompts_today': clamp_int(entry.get('prompts', 0), 100000),
                        'last_activity': last if type(last) in (int, float) and last > 0 else None,
                        'busy': entry.get('busy') is True}
        used = entry.get('limit_used')
        if type(used) in (int, float) and 0 <= used <= 100:
            agents[name]['limit_used'] = float(used)
    # The models each agent used today ride in its ship as passengers.
    for row in data.get('models') if isinstance(data.get('models'), list) else []:
        if not isinstance(row, dict) or row.get('agent') not in AGENTS or not isinstance(row.get('model'), str):
            continue
        model = re.sub(r'[\x00-\x1f\x7f]', '', row['model']).strip()[:40]
        # usage.py books Hub tasks under the placeholder model 'hub': no real passenger.
        if model and model != 'hub':
            agents[row['agent']].setdefault('models', []).append(
                {'model': model, 'tokens': clamp_int(row.get('tokens', 0), MAX_TOKENS * 1000)})
    for entry in agents.values():
        if 'models' in entry:
            entry['models'] = sorted(entry['models'], key=lambda m: -m['tokens'])[:4]
    events = []
    for event in data.get('events', [])[-MAX_EVENTS:] if isinstance(data.get('events'), list) else []:
        if (isinstance(event, dict) and event.get('agent') in AGENTS and type(event.get('at')) in (int, float)
                and now - event['at'] <= EVENT_WINDOW):
            events.append({'agent': event['agent'], 'at': event['at'], 'tokens': clamp_int(event.get('tokens'))})
    return agents, events


def hub_tasks(cache, now, client=None, local_counted=False):
    """Task states without text; finished tasks add their tokens to today once.

    A task that finished since the previous poll is flagged recent, so the
    scene can still fly it when it ran in less time than one poll takes.
    With local_counted the local model's tokens already come from its own
    log, so local Hub tasks only mark activity.
    """
    if client is None and not HUB_CLIENT.is_file():
        # No Coordination plugin: no Hub here, which is not an outage.
        return {'online': False, 'status': 'missing', 'tasks': [], 'workspaces': []}
    try:
        client = client or load_hub()
        data = client.snapshot() if client else None
    except Exception:
        data = None
    if not isinstance(data, dict):
        return {'online': False, 'status': 'unavailable', 'tasks': [], 'workspaces': []}
    today = local_day(now)
    counted = cache['hub_counted']
    primed = bool(cache.get('hub_primed'))
    fresh = primed and now - cache.get('hub_polled', 0) <= HUB_RECENT
    tasks = []
    raw = data.get('tasks')
    for task in (raw if isinstance(raw, list) else [])[:20]:
        if not isinstance(task, dict):
            continue
        metrics = task.get('metrics') or {}
        engine = metrics.get('engine') if metrics.get('engine') in ENGINES else task.get('execution')
        if engine not in ENGINES:
            # 'auto' routes on the local model first; engine 'none' never left it.
            engine = 'local' if task.get('execution') in ('auto', None) or metrics.get('engine') == 'none' else 'codex'
        tokens = 0
        for key in ('local_tokens', 'external_tokens'):
            usage = metrics.get(key)
            if isinstance(usage, dict):
                tokens += clamp_int(usage.get('input')) + clamp_int(usage.get('output'))
        status = task.get('status')
        task_id = task.get('id')
        if not isinstance(task_id, str) or not ALIAS.fullmatch(task_id):
            continue
        recent = False
        if status in FINAL and task_id not in counted:
            # The first time a finished task is seen it counts for today.
            counted[task_id] = today
            if primed:
                totals = agent_totals(cache, today, engine)
                if not (local_counted and engine == 'local'):
                    totals['tokens'] = min(MAX_TOKENS, totals['tokens'] + tokens)
                totals['last'] = now
                recent = fresh
        workspace = task.get('workspace')
        entry = {'id': task_id, 'status': status, 'engine': engine, 'tokens': tokens,
                 'workspace': workspace if isinstance(workspace, str) and ALIAS.fullmatch(workspace) else '',
                 'elapsed_ms': clamp_int(metrics.get('elapsed_ms'), 900000)}
        if recent:
            entry['recent'] = True
        tasks.append(entry)
    # Tasks already finished before the first run are history, not today's fuel.
    cache['hub_primed'] = True
    cache['hub_polled'] = now
    if len(counted) > 200:
        for key in list(counted)[:-200]:
            counted.pop(key, None)
    workspaces = [w for w in data.get('workspaces', [])[:20] if isinstance(w, str) and ALIAS.fullmatch(w)]
    return {'online': bool(data.get('online')), 'status': str(data.get('status', ''))[:20], 'tasks': tasks,
            'workspaces': workspaces}


def load_cache():
    try:
        cache = json.loads(CACHE.read_text())
        if not isinstance(cache, dict):
            raise ValueError
    except (OSError, ValueError):
        cache = {}
    cache.setdefault('days', {})
    cache.setdefault('offsets', {})
    cache.setdefault('message_ids', {})
    cache.setdefault('events', [])
    cache.setdefault('hub_counted', {})
    cache.setdefault('sources', {})
    cache.setdefault('turns', {})
    cache.setdefault('limits', {})
    cache.setdefault('roster', {})
    cache.setdefault('folders', {})     # log file -> project name
    cache.setdefault('sorties', [])     # session turns that ended: {id, agent, project, at}
    cache.setdefault('projects', {})    # project name -> last time a session worked in it
    return cache


def save_cache(cache, now):
    keep = {local_day(now), local_day(now - 86400)}
    cache['days'] = {day: value for day, value in cache['days'].items() if day in keep}
    cache['events'] = [e for e in cache['events'] if now - e['at'] <= EVENT_WINDOW][-MAX_EVENTS:]
    live = {k for k in cache['offsets'] if Path(k).exists()}
    cache['offsets'] = {k: v for k, v in cache['offsets'].items() if k in live}
    cache['message_ids'] = {k: v for k, v in cache['message_ids'].items() if k in live}
    cache['sources'] = {k: v for k, v in cache['sources'].items() if k in live}
    cache['turns'] = {k: v for k, v in cache['turns'].items() if k in live and now - v[1] <= TURN_STALE}
    cache['folders'] = {k: v for k, v in cache['folders'].items() if k in live}
    cache['sorties'] = [x for x in cache['sorties'] if now - x['at'] <= SESSION_RECENT][-MAX_SESSIONS:]
    cache['projects'] = dict(sorted(((k, v) for k, v in cache['projects'].items() if now - v <= 86400),
                                    key=lambda kv: -kv[1])[:MAX_PROJECTS])
    CACHE.parent.mkdir(parents=True, exist_ok=True)
    tmp = CACHE.with_suffix('.tmp')
    tmp.write_text(json.dumps(cache))
    os.replace(tmp, CACHE)


def limit_used(entry, now):
    """Highest percent used of the plan windows that have not reset yet."""
    windows = entry.get('windows') if isinstance(entry, dict) else None
    if not windows:
        return None
    return max([w['used'] for w in windows if w.get('resets', 0) > now] or [0.0])


def omarchy_quota(agent, now, directory=None):
    """One agent's plan quota from omarchy.agents, or None when unknown.

    Same rules as the Hub's assigner: schema 1, a regular file of ours, fresh
    limits (30 min); a window that has already reset counts as 0 %. Returns
    {'used': percent 0..100, 'window', 'resets', 'tier'} or {'login': True}.
    Only these numbers and labels are passed on (never account names).
    """
    value = read_omarchy(Path(directory or OMARCHY_USAGE) / (agent + '.json'))
    if not value:
        return None
    if isinstance(value.get('authHelpText'), str) and value['authHelpText'].strip():
        return {'login': True}
    fetched, limits = value.get('limitsFetchedAt'), value.get('limits')
    if (value.get('limitsStale') or type(fetched) is not int or now - fetched / 1000 > QUOTA_STALE
            or not isinstance(limits, list) or not limits):
        return None
    used, window, resets = -1.0, '', None
    for limit in limits:
        if not isinstance(limit, dict) or type(limit.get('percent')) not in (int, float):
            return None
        reset = parse_ts(limit.get('resetsAt'))
        percent = 0.0 if reset is not None and reset <= now else min(max(float(limit['percent']), 0.0), 1.0)
        if percent > used:
            used, window, resets = percent, clean_label(limit.get('label')), reset
    quota = {'used': round(used * 100, 1), 'window': window}
    if resets:
        quota['resets'] = round(resets)
    tier = clean_label(value.get('tierLabel'))
    if tier:
        quota['tier'] = tier
    return quota


def clean_label(value):
    return re.sub(r'[\x00-\x1f\x7f]', '', value).strip()[:40] if isinstance(value, str) else ''


def read_omarchy(path):
    """One omarchy.agents usage file (schema 1, a regular file of ours), or None."""
    try:
        info = os.lstat(path)
        if not stat.S_ISREG(info.st_mode) or info.st_size > QUOTA_MAX_FILE or info.st_uid != os.getuid():
            return None
        value = json.loads(path.read_text())
    except (OSError, ValueError):
        return None
    return value if isinstance(value, dict) and value.get('schemaVersion') == 1 else None


def cli_agents():
    """[(id, name)] of the catalogue agents whose CLI is on PATH (never run)."""
    try:
        spec = importlib.util.spec_from_file_location('cosmos_agents_detect', Path(__file__).with_name('agents_detect.py'))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        names = {agent: name for agent, name, _ in module.CATALOG}
        return [(agent, names[agent]) for agent in module.installed_clis()]
    except Exception:  # noqa: BLE001 - without the catalogue, no CLI-only ships
        return []


def extra_agents(cache, now, directory=None, everyone=False):
    """(roster, agents, events) for the agents omarchy.agents knows beyond the core four.

    The roster lists the active ones only: signed in, or used today (id,
    display name, signed in or not); the rest get no hangar. Their numbers
    are today's prompts and tokens as it counts them; a rise since the
    previous probe is activity (the ship patrols) and a prompt event (a
    scout). Every agent is still watched, so one that starts being used
    shows up. Signed-in agents come first.
    """
    root = Path(directory or OMARCHY_USAGE)
    try:
        paths = sorted(root.glob('*.json'))[:MAX_ROSTER * 2]
    except OSError:
        return [], {}, []
    today = local_day(now)
    seen = cache['roster']
    roster, agents, events = [], {}, []
    for path in paths:
        agent = path.stem
        if agent in AGENTS or not AGENT_ID.fullmatch(agent):
            continue
        value = read_omarchy(path)
        if not value or value.get('id') != agent:
            continue
        name = clean_label(value.get('name')) or agent
        tokens = clamp_int(value.get('todayTotalTokens', 0), MAX_TOKENS * 1000)
        prompts = clamp_int(value.get('todayPrompts', 0), 100000)
        before = seen.get(agent) if isinstance(seen.get(agent), dict) else {}
        last = before.get('at') if type(before.get('at')) in (int, float) else None
        if before.get('day') == today and (prompts > before.get('prompts', 0) or tokens > before.get('tokens', 0)):
            last = now
            if prompts > before.get('prompts', 0):
                events.append({'agent': agent, 'at': round(now, 3), 'tokens': max(0, tokens - before.get('tokens', 0))})
        seen[agent] = {'day': today, 'prompts': prompts, 'tokens': tokens, 'at': last}
        if not everyone and value.get('ready') is not True and not prompts and not tokens:
            continue
        roster.append({'id': agent, 'name': name, 'ready': value.get('ready') is True})
        agents[agent] = {'tokens_today': tokens, 'prompts_today': prompts,
                         'last_activity': last if last and local_day(last) == today else None, 'busy': False}
    for agent in [a for a in seen if not (root / (a + '.json')).exists()]:
        del seen[agent]
    if everyone:
        # Agents whose CLI is installed but omarchy.agents does not track
        # (agents_detect.py's catalogue): a ship with no numbers.
        for agent, name in cli_agents():
            if agent not in AGENTS and agent not in agents:
                roster.append({'id': agent, 'name': name, 'ready': False})
                agents[agent] = {'tokens_today': 0, 'prompts_today': 0, 'last_activity': None, 'busy': False}
    roster.sort(key=lambda r: (not r['ready'], r['id']))
    return roster[:MAX_ROSTER], {r['id']: agents[r['id']] for r in roster[:MAX_ROSTER]}, events


def apply_quotas(agents, now, directory=None):
    """omarchy.agents' plan limits override the log-based ones and the budgets."""
    for name, entry in agents.items():
        if name == 'local':
            continue
        quota = omarchy_quota(name, now, directory)
        if not quota:
            continue
        if quota.get('login'):
            entry['login'] = True
            continue
        entry['limit_used'] = quota['used']
        entry['limit_source'] = 'omarchy'
        entry['limit_window'] = quota['window']
        for key in ('resets', 'tier'):
            if key in quota:
                entry['limit_' + key] = quota[key]
    return agents


def scan_logs(cache, now):
    midnight = datetime.fromtimestamp(now).replace(hour=0, minute=0, second=0, microsecond=0).timestamp()
    scan(cache, 'claude', recent_files(CLAUDE_ROOT, midnight), claude_record, now)
    scan(cache, 'codex', recent_files(CODEX_ROOT, midnight), codex_record, now)
    scan(cache, 'copilot', recent_files(COPILOT_ROOT, midnight, 'events.jsonl'), copilot_record, now)


def snapshot(now=None, hub_client=None, use_hub=True, ollama_unit=None, journal_reader=journal_lines,
             usage_module=None, quota_dir=None, all_agents=False):
    now = now or time.time()
    usage = usage_module or load_usage()
    if usage:
        if use_hub:
            try:
                hub_client = OnceHub(hub_client or load_hub())
            except Exception:
                hub_client = None
        result = usage_agents(usage, now, hub_client if use_hub else None, use_hub, ollama_unit)
        if result:
            cache = load_cache()
            # Numbers come from usage.py; the logs are still read for sessions.
            scan_logs(cache, now)
            local = sessions(cache, now)
            # The task list still comes from here; its tokens are already in usage.py's totals.
            hub = (hub_tasks(cache, now, hub_client, local_counted=True) if use_hub
                   else {'online': False, 'status': 'disabled', 'tasks': [], 'workspaces': []})
            agents, events = result
            roster, extras, extra_events = extra_agents(cache, now, quota_dir, all_agents)
            save_cache(cache, now)
            agents.update(extras)
            apply_quotas(agents, now, quota_dir)
            return {'time': round(now, 3), 'agents': agents, 'hub': hub, 'events': events + extra_events,
                    'roster': roster, 'sessions': local, 'projects': session_projects(cache), 'source': 'coordination'}
    cache = load_cache()
    scan_logs(cache, now)
    local = sessions(cache, now)
    if ollama_unit:
        scan_ollama(cache, ollama_unit, now, journal_reader)
    hub = (hub_tasks(cache, now, hub_client, local_counted=bool(ollama_unit)) if use_hub
           else {'online': False, 'status': 'disabled', 'tasks': [], 'workspaces': []})
    today = cache['days'].get(local_day(now), {})
    busy = {v[0] for v in cache['turns'].values() if now - v[1] <= TURN_STALE}
    ollama_busy = (cache.get('ollama') or {}).get('busy')
    if ollama_unit and ollama_busy and now - ollama_busy <= 600:
        busy.add('local')
    agents = {}
    for name in AGENTS:
        totals = today.get(name, {})
        agents[name] = {'tokens_today': clamp_int(totals.get('tokens', 0)),
                        'prompts_today': clamp_int(totals.get('prompts', 0), 100000),
                        'last_activity': totals.get('last') or None,
                        'busy': name in busy}
        used = limit_used(cache['limits'].get(name), now)
        if used is not None:
            agents[name]['limit_used'] = used
    roster, extras, extra_events = extra_agents(cache, now, quota_dir, all_agents)
    agents.update(extras)
    apply_quotas(agents, now, quota_dir)
    events = [e for e in cache['events'] if now - e['at'] <= EVENT_WINDOW][-MAX_EVENTS:] + extra_events
    save_cache(cache, now)
    return {'time': round(now, 3), 'agents': agents, 'hub': hub, 'events': events, 'roster': roster,
            'sessions': local, 'projects': session_projects(cache)}


def main():
    args = sys.argv[1:]
    use_hub = '--no-hub' not in args
    all_agents = '--all-agents' in args
    unit = None
    if '--ollama' in args:
        index = args.index('--ollama')
        unit = args[index + 1] if index + 1 < len(args) else ''
        if not UNIT.fullmatch(unit):
            unit = None
    try:
        print(json.dumps(snapshot(use_hub=use_hub, ollama_unit=unit, all_agents=all_agents)))
    except Exception as error:  # Never break the scene; report a stable shape.
        print(json.dumps({'time': time.time(), 'agents': {}, 'hub': {'online': False, 'status': 'error', 'tasks': []},
                          'events': [], 'error': type(error).__name__}))


if __name__ == '__main__':
    main()
