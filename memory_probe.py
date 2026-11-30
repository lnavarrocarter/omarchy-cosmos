#!/usr/bin/env python3
"""Memory probe for Cosmos: the Workbench's shared memory as a scene.

Prints one JSON snapshot for MemoryView (memory.js):

- planet    the real Cosmos planet is the memory. Its population (shared
            documents and GB of every project) changes how it looks.
- projects  every ~/Local/project folder (identity = folder name; display
            name and status from .project.json; Hub aliases resolve to it)
            with its city on the planet: GB give the city its extent, each
            agentes/*.md document is a lit building. Each project also
            orbits as a moon (100 MB or more) or a satellite, closer the more
            important it is, coloured by its main language.
- crew      the models each agent used today: the passengers of the fleet.
- memories  agentes/[agent]*.md documents and sections registered with
            tools/memory-context.py: where capsules land and rockets start.
- transfers a new or changed shared Markdown sends a capsule from its moon
            to its city (write); a recall or read registered by
            memory-context.py sends a rocket from that city to the reader.

GB and languages are measured by a detached, low-priority run of this
script (--measure) at most every 30 minutes; the scene uses the last
measurement meanwhile. Read-only except its caches. Only identifiers,
display names, paths relative to ~/Local/project, times and counts leave
this script: never document text, prompts or summaries.
"""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

HOME = Path.home()
PROJECTS_ROOT = HOME / 'Local' / 'project'
COORDINATION = HOME / '.config' / 'omarchy' / 'plugins' / 'local.coordination'
REGISTRY = HOME / '.config' / 'cosmos' / 'memory.json'
CACHE = HOME / '.cache' / 'cosmos' / 'memory-probe.json'
SIZES = HOME / '.cache' / 'cosmos' / 'project-sizes.json'

ENGINES = ('claude', 'codex', 'copilot', 'local')
STATUSES = ('active', 'paused', 'idea', 'archived')
# File extension -> language, for a project's main language (by bytes).
LANGUAGES = {
    '.go': 'go', '.rs': 'rust', '.py': 'python', '.ts': 'typescript', '.tsx': 'typescript',
    '.js': 'javascript', '.jsx': 'javascript', '.mjs': 'javascript', '.qml': 'qml', '.cs': 'csharp',
    '.c': 'c', '.h': 'c', '.cpp': 'cpp', '.hpp': 'cpp', '.cc': 'cpp', '.java': 'java', '.kt': 'kotlin',
    '.php': 'php', '.rb': 'ruby', '.swift': 'swift', '.sh': 'shell', '.lua': 'lua',
    '.html': 'web', '.css': 'web', '.vue': 'web', '.svelte': 'web', '.blend': 'blender', '.md': 'docs',
}
SKIP_LANGUAGE_DIRS = {'.git', 'node_modules', 'vendor', 'target', 'build', 'dist', '.venv', 'venv',
                      '__pycache__', '.cache', '.next', '.gradle'}
MOON_BYTES = 100 * 1024 * 1024
MEASURE_EVERY = 30 * 60
MEASURE_LIMIT_ENTRIES = 3_000_000
MEASURE_LIMIT_SECONDS = 180
FOLDER = re.compile(r'[A-Za-z0-9][A-Za-z0-9._-]{0,79}')
AUTHOR = re.compile(r'^\[(claude|codex|copilot|local)\]')
CONTROL = re.compile(r'[\x00-\x1f\x7f‎‏‪-‮⁦-⁩]')

MAX_PROJECTS = 200
MAX_DOCS = 100
MAX_CREW = 4
HELPER_TIMEOUT = 10
MAX_OUTPUT = 1 << 20


def clean(value, limit=60):
    """Display text: no control or bidi characters, bounded."""
    return CONTROL.sub('', value).strip()[:limit] if isinstance(value, str) else ''


def memory_id(relative, section=''):
    """Same ID as tools/memory-context.py; a whole document uses section ''."""
    return hashlib.sha256(json.dumps([relative, section], ensure_ascii=False).encode()).hexdigest()[:20]


def run_helper(path, *args):
    """JSON from a plugin helper run from its own folder, or None."""
    path = Path(path)
    if path.is_symlink() or not path.is_file():
        return None
    try:
        result = subprocess.run([sys.executable, str(path), *args], cwd=str(path.parent),
                                capture_output=True, timeout=HELPER_TIMEOUT, check=False)
    except (OSError, subprocess.SubprocessError):
        return None
    if len(result.stdout) > MAX_OUTPUT:
        return None
    try:
        data = json.loads(result.stdout)
    except ValueError:
        return None
    return data if isinstance(data, dict) else None


def load_json(path, default):
    try:
        path = Path(path)
        if path.is_symlink() or not path.is_file() or path.stat().st_size > MAX_OUTPUT:
            return default
        data = json.loads(path.read_text(encoding='utf-8'))
        return data if isinstance(data, type(default)) else default
    except (OSError, ValueError, UnicodeError):
        return default


def save_cache(path, data):
    path = Path(path)
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile('w', encoding='utf-8', dir=path.parent,
                                         prefix='.memory-probe-', delete=False) as out:
            json.dump(data, out, ensure_ascii=False)
            temp = Path(out.name)
        os.replace(temp, path)
    except OSError:
        pass


# ---------------------------------------------------------------- projects

def scan_projects(root):
    """{folder: {name, status, tags}} for ~/Local/project folders (no symlinks)."""
    root = Path(root)
    if root.is_symlink() or not root.is_dir():
        return {}
    found = {}
    try:
        entries = sorted(os.scandir(root), key=lambda e: e.name)[:MAX_PROJECTS]
    except OSError:
        return {}
    for entry in entries:
        if entry.name.startswith('.') or not FOLDER.fullmatch(entry.name):
            continue
        if not entry.is_dir(follow_symlinks=False):
            continue
        meta = load_json(Path(entry.path) / '.project.json', {})
        status = meta.get('status') if meta.get('status') in STATUSES else 'active'
        tags = [clean(t, 30) for t in meta.get('tags') or [] if isinstance(t, str)][:8]
        found[entry.name] = {'name': clean(meta.get('name')) or entry.name, 'status': status, 'tags': tags}
    return found


def resolve_alias(alias, folders):
    """A Hub workspace alias is the folder with that name, or the only folder
    ending in -alias (hub -> workbench-hub, workbench -> omarchy-workbench)."""
    if not isinstance(alias, str) or not FOLDER.fullmatch(alias):
        return None
    if alias in folders:
        return alias
    matches = [name for name in folders if name.endswith('-' + alias)]
    return matches[0] if len(matches) == 1 else None


def scan_documents(root, folders):
    """[(relative, author, mtime)] for agentes/[agent]*.md in each project."""
    docs = []
    for folder in folders:
        directory = Path(root) / folder / 'agentes'
        if directory.is_symlink() or not directory.is_dir():
            continue
        try:
            entries = sorted(os.scandir(directory), key=lambda e: e.name)[:MAX_DOCS]
        except OSError:
            continue
        for entry in entries:
            match = AUTHOR.match(entry.name)
            if not match or not entry.name.lower().endswith('.md'):
                continue
            try:
                if not entry.is_file(follow_symlinks=False):
                    continue
                mtime = entry.stat(follow_symlinks=False).st_mtime
            except OSError:
                continue
            docs.append((f'{folder}/agentes/{entry.name}', match[1], round(mtime, 3)))
    return docs


# ----------------------------------------------------------- measurement

def measure_project(path, deadline, budget):
    """(bytes excluding .git, main language) without following symlinks."""
    total, by_language, stack = 0, {}, [(Path(path), True)]
    while stack and budget[0] > 0 and time.monotonic() < deadline:
        directory, count_language = stack.pop()
        try:
            entries = list(os.scandir(directory))
        except OSError:
            continue
        for entry in entries:
            budget[0] -= 1
            try:
                if entry.is_symlink():
                    continue
                if entry.is_dir(follow_symlinks=False):
                    if entry.name == '.git':
                        continue
                    stack.append((Path(entry.path), count_language and entry.name not in SKIP_LANGUAGE_DIRS))
                elif entry.is_file(follow_symlinks=False):
                    size = entry.stat(follow_symlinks=False).st_size
                    total += size
                    if count_language:
                        language = LANGUAGES.get(os.path.splitext(entry.name)[1].lower())
                        if language:
                            by_language[language] = by_language.get(language, 0) + size
            except OSError:
                continue
    code = {k: v for k, v in by_language.items() if k != 'docs'}
    main = max(code, key=code.get) if code else ('docs' if by_language.get('docs') else 'data')
    return total, main


def measure(root, sizes_path):
    """--measure: write {at, projects: {folder: {bytes, language}}}."""
    try:
        os.nice(10)
    except OSError:
        pass
    deadline = time.monotonic() + MEASURE_LIMIT_SECONDS
    budget = [MEASURE_LIMIT_ENTRIES]
    result = {}
    for folder in scan_projects(root):
        size, language = measure_project(Path(root) / folder, deadline, budget)
        result[folder] = {'bytes': size, 'language': language}
    save_cache(sizes_path, {'at': round(time.time(), 3), 'projects': result})


def spawn(command):
    """Run a measurement detached from Cosmos/Asturion, so it never blocks them."""
    subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True, close_fds=True)


def ensure_measured(args, now):
    """The last measurement; start a detached one if it is old and none runs."""
    sizes = load_json(args.sizes, {})
    if args.no_measure or now - (sizes.get('at') or 0) < MEASURE_EVERY:
        return sizes
    lock = Path(str(args.sizes) + '.lock')
    try:
        try:
            started = float(lock.read_text(encoding='utf-8'))
        except (OSError, ValueError):
            started = 0.0
        if now - started < MEASURE_LIMIT_SECONDS + 60:
            return sizes  # a measurement started recently and may still run
        lock.parent.mkdir(parents=True, exist_ok=True)
        lock.write_text(str(now), encoding='utf-8')
        spawn([sys.executable, str(Path(__file__).resolve()), '--measure',
               '--projects-root', str(args.projects_root), '--sizes', str(args.sizes)])
    except OSError:
        pass
    return sizes


# ------------------------------------------------------------------ crew

def crew(usage):
    """{agent: [{model, tokens}]} for today: the fleet's passengers."""
    out = {}
    for row in usage.get('models') or []:
        if not isinstance(row, dict) or row.get('agent') not in ENGINES:
            continue
        model = clean(row.get('model'), 40)
        # usage.py books Hub tasks under the placeholder model 'hub': no real passenger.
        if model and model != 'hub':
            out.setdefault(row['agent'], []).append({'model': model, 'tokens': int(row.get('tokens') or 0)})
    return {agent: sorted(rows, key=lambda r: -r['tokens'])[:MAX_CREW] for agent, rows in out.items()}


# --------------------------------------------------------------- the scene

def importance(project, docs, gb, last_write, working, now):
    status_weight = {'active': 6, 'idea': 2, 'paused': 1, 'archived': 0}[project['status']]
    days = (now - last_write) / 86400 if last_write else 999
    recency = max(0.0, 7 - days)
    return round(docs * 3 + status_weight + recency + 2 * math.log10(1 + gb * 1024) + (10 if working else 0), 2)


def build(args, now):
    cache = load_json(args.cache, {})
    registry = load_json(args.registry, {})
    usage = run_helper(Path(args.coordination) / 'usage.py', '--json') or {}
    reports = run_helper(Path(args.coordination) / 'coordination.py') or {}
    hub = {} if args.no_hub else (run_helper(Path(args.coordination) / 'hub_client.py', 'status') or {})
    sizes = ensure_measured(args, now).get('projects') or {}
    folders = scan_projects(args.projects_root)

    # Memories: shared documents, then registered sections.
    docs = scan_documents(args.projects_root, folders)
    memories = {}
    for relative, author, _ in docs:
        ident = memory_id(relative)
        memories[ident] = {'id': ident, 'project': relative.split('/')[0], 'document': relative, 'author': author}
    for row in registry.get('memories') or []:
        if isinstance(row, dict) and isinstance(row.get('id'), str) and row.get('project') in folders:
            memories[row['id']] = {'id': row['id'], 'project': row['project'],
                                   'document': clean(row.get('document'), 200),
                                   'section': clean(row.get('section'), 120),
                                   'author': row.get('author') if row.get('author') in ENGINES else None}

    # Capsules for documents that are new or changed since the last run.
    known = cache.get('mtimes')
    writes = cache.get('writes') or []
    mtimes = {}
    for relative, author, mtime in docs:
        mtimes[relative] = mtime
        if known is not None and known.get(relative) != mtime:
            writes.append({'id': hashlib.sha256(f'{relative}@{mtime}'.encode()).hexdigest()[:24],
                           'kind': 'write', 'memory': memory_id(relative), 'project': relative.split('/')[0],
                           'revision': relative in known, 'at': mtime, 'agent': author})
    cache['mtimes'] = mtimes
    cache['writes'] = writes[-64:]
    transfers = list(cache['writes'])
    for row in (registry.get('transfers') or [])[-64:]:
        if (isinstance(row, dict) and row.get('kind') in ('read', 'write') and isinstance(row.get('id'), str)
                and row.get('memory') in memories and row.get('project') in folders):
            transfers.append({'id': row['id'], 'kind': row['kind'], 'memory': row['memory'],
                              'project': row['project'], 'revision': bool(row.get('revision')),
                              'at': row.get('at') or 0,
                              'agent': row.get('agent') if row.get('agent') in ENGINES else None})
    transfers.sort(key=lambda row: row['at'] or 0)

    # Where agents work now: running Hub tasks and Coordination reports.
    working = set()
    for task in (hub.get('tasks') or [])[:20]:
        if isinstance(task, dict) and task.get('status') in ('queued', 'running'):
            folder = resolve_alias(task.get('workspace'), folders)
            if folder:
                working.add(folder)
    for report in reports.get('reports') or []:
        if (isinstance(report, dict) and report.get('status') in ('running', 'assigned') and not report.get('stale')
                and isinstance(report.get('document'), str) and '/agentes/' in report['document']):
            folder = report['document'].split('/')[0]
            if folder in folders:
                working.add(folder)
    aliases = {}
    for alias in hub.get('workspaces') or []:
        folder = resolve_alias(alias, folders)
        if folder:
            aliases.setdefault(folder, []).append(alias)

    doc_count, last_write = {}, {}
    for relative, _, mtime in docs:
        folder = relative.split('/')[0]
        doc_count[folder] = doc_count.get(folder, 0) + 1
        last_write[folder] = max(last_write.get(folder, 0), mtime)

    projects = []
    for folder, meta in folders.items():
        measured = sizes.get(folder) if isinstance(sizes.get(folder), dict) else {}
        size = measured.get('bytes') if isinstance(measured.get('bytes'), int) else 0
        gb = round(size / 1024 ** 3, 3)
        language = measured.get('language') if isinstance(measured.get('language'), str) else 'data'
        projects.append({
            'id': folder, 'name': meta['name'], 'status': meta['status'], 'tags': meta['tags'],
            'aliases': sorted(aliases.get(folder, [])), 'language': clean(language, 20),
            'gb': gb, 'docs': doc_count.get(folder, 0), 'working': folder in working,
            'form': 'moon' if size >= MOON_BYTES else 'satellite',
            'importance': importance(meta, doc_count.get(folder, 0), gb, last_write.get(folder), folder in working, now),
        })
    projects.sort(key=lambda p: (-p['importance'], p['id']))

    save_cache(args.cache, cache)
    return {
        'time': round(now, 3),
        'planet': {'docs': len(docs), 'gb': round(sum(p['gb'] for p in projects), 3),
                   'cities': sum(1 for p in projects if p['docs'] or p['gb'] >= 0.01),
                   'measured': bool(sizes)},
        'projects': projects,
        'crew': crew(usage),
        'memories': list(memories.values()),
        'transfers': transfers[-128:],
        'sources': {'usage': bool(usage), 'reports': bool(reports), 'hub': bool(hub),
                    'registry': bool(registry), 'documents': len(docs)},
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--projects-root', type=Path, default=PROJECTS_ROOT)
    parser.add_argument('--coordination', type=Path, default=COORDINATION)
    parser.add_argument('--registry', type=Path, default=REGISTRY)
    parser.add_argument('--cache', type=Path, default=CACHE)
    parser.add_argument('--sizes', type=Path, default=SIZES, help='measurement shared with Asturion')
    parser.add_argument('--no-hub', action='store_true', help='skip the Hub entirely')
    parser.add_argument('--no-measure', action='store_true', help='never start a measurement')
    parser.add_argument('--measure', action='store_true', help='measure GB and languages now, then exit')
    parser.add_argument('--now', type=float, help=argparse.SUPPRESS)
    args = parser.parse_args(argv)
    args.projects_root = args.projects_root.expanduser()
    if args.measure:
        measure(args.projects_root, args.sizes)
        return
    print(json.dumps(build(args, args.now if args.now is not None else time.time()), ensure_ascii=False))


if __name__ == '__main__':
    main()
