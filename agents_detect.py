#!/usr/bin/env python3
"""What this computer has for Cosmos' agents and AI, so the Studio can set
itself up: read-only, numbers and names only.

    agents_detect.py [--ollama-url URL]

Prints one JSON object:
- agents: every coding agent found, from the official omarchy.agents plugin
  (its usage files) and from the command line (their CLIs on PATH, never
  run): id, name, whether omarchy.agents knows it, whether it is signed in
  there, its plan's label, and whether its CLI is installed.
- omarchyAgents: whether the omarchy.agents plugin writes its files here.
- hub: the Workbench Hub through the Coordination plugin (local.coordination):
  installed, configured, online, the agents it can run and its workspaces.
- ollama: whether a local Ollama answers at the URL, and its models.
- claude: whether an Anthropic API key is set (never read out) and whether
  the `anthropic` package is installed.

Nothing is written and nothing leaves the computer (Ollama is asked on its
own URL, which must be local or the one the user set).
"""
import importlib.util
import json
import os
import re
import shutil
import sys
from pathlib import Path
from urllib.request import ProxyHandler, Request, build_opener

HOME = Path.home()
OMARCHY_USAGE = HOME / '.local' / 'state' / 'omarchy' / 'agents' / 'usage'
COORDINATION = HOME / '.config' / 'omarchy' / 'plugins' / 'local.coordination'
HUB_CLIENT = COORDINATION / 'hub_client.py'
HUB_CONFIG = HOME / 'Work' / '.workbench' / 'hub' / 'client.json'
CLAUDE_KEY = HOME / '.config' / 'cosmos' / 'anthropic-key'
ID = re.compile(r'[a-z0-9][a-z0-9_-]{0,31}')
URL = re.compile(r'^https?://[\w.\-:\[\]]+$')
WORKSPACE = re.compile(r'[a-zA-Z0-9_-]{1,80}')  # a Hub alias, as hub_client checks it

# Coding agents Cosmos knows by their CLI: id (omarchy.agents' own id when it
# has one), display name, and the commands that run it.
CATALOG = (
    ('claude', 'Claude Code', ('claude',)),
    ('codex', 'Codex', ('codex',)),
    ('copilot', 'GitHub Copilot', ('copilot',)),
    ('local', 'Local models', ('ollama',)),
    ('agy', 'Gemini', ('gemini', 'agy')),
    ('cursor', 'Cursor', ('cursor-agent',)),
    ('opencode', 'OpenCode', ('opencode',)),
    ('qwen', 'Qwen Code', ('qwen',)),
    ('vibe', 'Mistral Vibe', ('vibe',)),
    ('kimi', 'Kimi', ('kimi',)),
    ('grok', 'Grok', ('grok',)),
    ('hermes', 'Hermes', ('hermes',)),
    ('devin', 'Devin', ('devin',)),
    ('crush', 'Crush', ('crush',)),
    ('aider', 'Aider', ('aider',)),
    ('amp', 'Amp', ('amp',)),
    ('goose', 'Goose', ('goose',)),
)


def clean(value, limit=40):
    return re.sub(r'[\x00-\x1f\x7f]', '', value).strip()[:limit] if isinstance(value, str) else ''


def read_usage(path):
    """One omarchy.agents usage file (schema 1, a regular file of ours), or None."""
    try:
        info = os.lstat(path)
        if not path.is_file() or path.is_symlink() or info.st_size > 64 * 1024 or info.st_uid != os.getuid():
            return None
        value = json.loads(path.read_text())
    except (OSError, ValueError):
        return None
    return value if isinstance(value, dict) and value.get('schemaVersion') == 1 else None


def installed_clis(which=shutil.which):
    """{id: command} for the catalog agents whose CLI is on PATH."""
    out = {}
    for agent, _name, commands in CATALOG:
        for command in commands:
            if which(command):
                out[agent] = command
                break
    return out


def agents(directory=OMARCHY_USAGE, which=shutil.which):
    found = {}
    try:
        paths = sorted(Path(directory).glob('*.json'))[:80]
    except OSError:
        paths = []
    for path in paths:
        agent = path.stem
        value = read_usage(path) if ID.fullmatch(agent) else None
        if not value or value.get('id') != agent:
            continue
        found[agent] = {'id': agent, 'name': clean(value.get('name')) or agent, 'omarchy': True,
                        'ready': value.get('ready') is True, 'plan': clean(value.get('tierLabel')), 'cli': ''}
    names = {agent: name for agent, name, _ in CATALOG}
    for agent, command in installed_clis(which).items():
        entry = found.setdefault(agent, {'id': agent, 'name': names[agent], 'omarchy': False, 'ready': False,
                                         'plan': '', 'cli': ''})
        entry['cli'] = command
    order = {agent: i for i, (agent, _, _) in enumerate(CATALOG)}
    return sorted(found.values(), key=lambda a: (not (a['ready'] or a['cli']), order.get(a['id'], 99), a['id']))


def load_hub_client(path=HUB_CLIENT):
    spec = importlib.util.spec_from_file_location('cosmos_detect_hub_client', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def hub(client_path=HUB_CLIENT, config=HUB_CONFIG, loader=load_hub_client):
    out = {'installed': Path(client_path).is_file(), 'configured': Path(config).is_file(), 'online': False,
           'agents': [], 'workspaces': []}
    if not out['installed'] or not out['configured']:
        return out
    try:
        snap = loader(client_path).snapshot()
    except Exception:  # noqa: BLE001 - an unreachable Hub is just offline
        return out
    if isinstance(snap, dict) and snap.get('status') == 'ready':
        out['online'] = snap.get('online') is True
        out['agents'] = [a for a in snap.get('agents') or [] if a in ('claude', 'codex', 'copilot')]
        out['workspaces'] = [w for w in snap.get('workspaces') or [] if isinstance(w, str) and WORKSPACE.fullmatch(w)][:40]
    return out


def ollama(url, opener=None):
    out = {'url': url, 'online': False, 'models': []}
    if not URL.match(url or ''):
        return out
    opener = opener or build_opener(ProxyHandler({}))
    try:
        with opener.open(Request(url.rstrip('/') + '/api/tags'), timeout=1.5) as response:
            data = json.loads(response.read(512 * 1024))
    except Exception:  # noqa: BLE001 - not running is a normal answer
        return out
    out['online'] = True
    for model in data.get('models', []) if isinstance(data, dict) else []:
        name = model.get('name') if isinstance(model, dict) else None
        if isinstance(name, str) and re.fullmatch(r'[\w.:/-]{1,80}', name):
            out['models'].append(name)
    out['models'] = out['models'][:30]
    return out


def claude(environ=os.environ, key_file=CLAUDE_KEY, find_spec=importlib.util.find_spec):
    try:
        has_file = Path(key_file).is_file() and Path(key_file).stat().st_size > 0
    except OSError:
        has_file = False
    try:
        sdk = find_spec('anthropic') is not None
    except (ImportError, ValueError):
        sdk = False
    return {'key': bool(environ.get('ANTHROPIC_API_KEY')) or has_file, 'sdk': sdk}


def detect(ollama_url='http://127.0.0.1:11434'):
    return {'agents': agents(), 'omarchyAgents': OMARCHY_USAGE.is_dir(), 'hub': hub(),
            'ollama': ollama(ollama_url), 'claude': claude()}


def main(argv):
    url = 'http://127.0.0.1:11434'
    if '--ollama-url' in argv:
        i = argv.index('--ollama-url')
        if i + 1 < len(argv) and URL.match(argv[i + 1]):
            url = argv[i + 1]
    try:
        print(json.dumps(detect(url), ensure_ascii=False))
    except Exception as error:  # noqa: BLE001 - the Studio gets a stable shape
        print(json.dumps({'agents': [], 'omarchyAgents': False, 'hub': {'installed': False}, 'ollama': {'online': False},
                          'claude': {'key': False, 'sdk': False}, 'error': type(error).__name__}))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
