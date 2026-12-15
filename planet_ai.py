#!/usr/bin/env python3
"""Turn a short description into a Cosmos planet.

    planet_ai.py [--engine auto|ollama|claude|offline] [options] -- "a frozen blue world with pink rings"

Prints {"engine": "...", "planet": {...}}: a planet spec for looks.js
(style, colors, rings, ringColors, spot, rim, name, seed) and its character
(terrain, swirl, haze, ringTilt, ringOpen, ringWidth, features, mood, lore). The model never
draws pixels; it only picks those parameters, and every value is checked
here and again in looks.js.

Engines, tried in this order by "auto":
- hub: only with --hub on. A read-only task on the Workbench Hub, through
  the Coordination plugin's hub_client.py (local.coordination): the Hub
  picks the agent (--hub-agent auto, by its own rules and quotas) or runs
  the one named (claude, codex, copilot, local), on your own subscriptions.
  The task runs in a Hub workspace (--hub-workspace, else one named cosmos
  or omarchy-cosmos, else the first) but is told to touch no file. The
  description goes to that agent; the task shows in the Hub's history.
- cli: your agents straight from their own CLIs, no Hub needed (with --cli
  on, or when the engine is hub: "my agents"). Claude Code (claude -p, no
  tools), Codex (codex exec, read-only sandbox) or Copilot (copilot -p, no
  tools), on your own subscriptions, in an empty temporary folder that is
  removed afterwards. --cli-agent auto picks the one signed in to
  omarchy.agents with the most of its plan left, keeping the Hub's reserve
  (RESERVE) for your own work; else it runs the one named.
- claude: only with --claude on. Uses the official `anthropic` package
  (pip install anthropic) and a key from ANTHROPIC_API_KEY,
  ~/.config/cosmos/anthropic-key or an `ant auth login` profile. The
  description is sent to Anthropic.
- ollama: a local model through Ollama's HTTP API (default 127.0.0.1:11434).
- offline: a small keyword reader, Spanish and English. Always available.
"""
import argparse
import hashlib
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import uuid
import urllib.request
from pathlib import Path

STYLES = ['bands', 'storm', 'ice', 'lava', 'ocean', 'rocky', 'crystal', 'tech']
HEX = re.compile(r'^#[0-9a-fA-F]{6}$')
KEY_FILE = Path.home() / '.config' / 'cosmos' / 'anthropic-key'
HUB_CLIENT = Path.home() / '.config' / 'omarchy' / 'plugins' / 'local.coordination' / 'hub_client.py'
HUB_AGENTS = ('auto', 'local', 'claude', 'codex', 'copilot')
HUB_TIMEOUT = 240            # seconds before the task is cancelled
HUB_POLL = 2
CLI_AGENTS = ('claude', 'codex', 'copilot')
CLI_TIMEOUT = 180
RESERVE = 20   # percent of a plan kept for your own work, as the Hub's assigner
DEFAULT_CLAUDE_MODEL = 'claude-opus-5-5'
MAX_DESCRIPTION = 300
FEATURES = ['craters', 'volcanoes', 'rift', 'cities', 'storms', 'aurora', 'moonlet']
MOODS = ['calm', 'lively', 'wild']
# The character's numbers: (lowest, highest).
RANGES = {'terrain': (0.5, 2.5), 'swirl': (0.0, 1.0), 'haze': (0.0, 1.0), 'ringTilt': (-0.7, 0.7),
          'ringOpen': (0.12, 0.6), 'ringWidth': (0.5, 1.6)}
MAX_LORE = 140

SCHEMA = {
    'type': 'object',
    'properties': {
        'name': {'type': 'string', 'description': 'A short evocative name, 1-3 words'},
        'style': {'type': 'string', 'enum': STYLES},
        'colors': {'type': 'array', 'items': {'type': 'string', 'description': '#rrggbb'},
                   'description': '3 to 6 surface colours, #rrggbb, dark to light'},
        'rings': {'type': 'boolean'},
        'ringColors': {'type': 'array', 'items': {'type': 'string', 'description': '#rrggbb'}},
        'spot': {'type': 'string', 'description': '#rrggbb, the storm spot (storm style only)'},
        'rim': {'type': 'string', 'description': '#rrggbb, the atmosphere glow'},
        'terrain': {'type': 'number', 'description': '0.5 huge continents or wide bands .. 2.5 archipelagos or fine stripes'},
        'swirl': {'type': 'number', 'description': '0 calm, smooth surface .. 1 boiling, turbulent'},
        'haze': {'type': 'number', 'description': '0 thin rim .. 1 thick glowing atmosphere'},
        'ringTilt': {'type': 'number', 'description': '-0.7 .. 0.7, how the rings lean'},
        'ringOpen': {'type': 'number', 'description': '0.12 seen edge-on .. 0.6 seen wide open'},
        'ringWidth': {'type': 'number', 'description': '0.5 thin .. 1.6 wide'},
        'features': {'type': 'array', 'items': {'type': 'string', 'enum': FEATURES},
                     'description': '0 to 3 marks of its own'},
        'mood': {'type': 'string', 'enum': MOODS},
        'lore': {'type': 'string', 'description': "One short evocative sentence about the planet, in the user's language"},
    },
    'required': ['name', 'style', 'colors', 'rings', 'ringColors', 'spot', 'rim', 'terrain', 'swirl', 'haze',
                 'ringTilt', 'ringOpen', 'ringWidth', 'features', 'mood', 'lore'],
    'additionalProperties': False,
}

INSTRUCTIONS = (
    'You design planets for a pixel-art space wallpaper. From the user\'s description, choose: '
    'style (bands = gas giant with stripes, storm = gas giant with a big storm spot, ice = frozen with cracks '
    'and polar caps, lava = dark rock with glowing cracks, ocean = water with continents and clouds, '
    'rocky = desert or barren with craters, crystal = faceted gem world, tech = machine world of metal '
    'plates, seas, glowing fissures and city lights, with an artificial ring, stations and motherships), '
    '3-6 surface colours ordered dark to light (for ocean: deep water, shallow water, land, beach, clouds; '
    'for lava: rock, dark rock, glow, bright glow; for tech exactly 6: plate, seam, ocean, shallows, '
    'fissure, city lights), rings or not, 2-3 ring colours, a storm spot colour, a rim glow colour and a short '
    'name. Colours are #rrggbb. Keep the palette harmonious and readable on a dark night-blue background.\n'
    'Give every planet a personality of its own, so no two look alike: '
    'terrain (0.5 huge continents or wide bands .. 2.5 archipelagos or fine stripes), '
    'swirl (0 calm and smooth .. 1 boiling and turbulent), haze (0 thin rim .. 1 thick glowing atmosphere, '
    'in the rim colour), and for rings ringTilt (-0.7 .. 0.7, how they lean), ringOpen (0.12 edge-on .. 0.6 '
    'wide open) and ringWidth (0.5 thin .. 1.6 wide). Pick 0 to 3 features that fit the story: '
    + ', '.join(FEATURES) + ' (craters = impact scars, volcanoes = glowing cones, rift = one great glowing scar '
    'across the globe, cities = lights on the night side, storms = a swarm of spiral storms in the spot colour, '
    'aurora = polar lights in the spot colour, moonlet = a tiny moon of its own). '
    'mood is how it moves: calm, lively or wild. lore is one short evocative sentence about the planet, in the '
    "language of the user's description, and the name should have character too. Be bold: use the full ranges, "
    'and when the description is vague, invent something surprising rather than a plain default.'
)

# ------------------------------------------------------------------ cleaning


def clean(p):
    """A planet spec with only valid values, or None."""
    if not isinstance(p, dict):
        return None
    style = p.get('style') if p.get('style') in STYLES else 'bands'

    def colors(v, lo, hi):
        out = [c.lower() for c in (v if isinstance(v, list) else []) if isinstance(c, str) and HEX.match(c)]
        return out[:hi] if len(out) >= lo else None

    surface = colors(p.get('colors'), 2, 8)
    if not surface:
        return None
    spec = {'style': style, 'colors': surface, 'rings': bool(p.get('rings'))}
    rings = colors(p.get('ringColors'), 1, 4)
    if rings:
        spec['ringColors'] = rings
    for k in ('spot', 'rim'):
        if isinstance(p.get(k), str) and HEX.match(p[k]):
            spec[k] = p[k].lower()
    for k, (lo, hi) in RANGES.items():
        v = p.get(k)
        if isinstance(v, (int, float)) and not isinstance(v, bool) and v == v and abs(v) != float('inf'):
            spec[k] = round(max(lo, min(hi, float(v))), 2)
    feats = []
    for f in p.get('features') if isinstance(p.get('features'), list) else []:
        if f in FEATURES and f not in feats and len(feats) < 3:
            feats.append(f)
    if feats:
        spec['features'] = feats
    if p.get('mood') in MOODS:
        spec['mood'] = p['mood']
    lore = p.get('lore')
    if isinstance(lore, str):
        lore = re.sub(r'[\x00-\x1f\x7f]', ' ', lore)
        lore = re.sub(r'\s+', ' ', re.sub(r'[<>&"`]', '', lore)).strip()[:MAX_LORE]
        if lore:
            spec['lore'] = lore
    name = p.get('name')
    if isinstance(name, str):
        name = re.sub(r'[^\w .\'-]', '', name, flags=re.UNICODE).strip()[:40]
        if name:
            spec['name'] = name
    return spec


def seed_for(text):
    return int(hashlib.sha256(text.encode('utf-8')).hexdigest()[:6], 16) % 1000


def vary(spec, text):
    """Fill the character a model left out from the description's hash, so
    two planets never share the same defaults; what it chose is kept."""
    digest = hashlib.sha256(('character:' + text).encode('utf-8')).digest()
    for i, (k, (lo, hi)) in enumerate(sorted(RANGES.items())):
        if k not in spec:
            spec[k] = round(lo + (hi - lo) * digest[i] / 255, 2)
    spec.setdefault('mood', MOODS[digest[8] % 3])
    return spec


# ------------------------------------------------------------------ offline

WORDS = {
    'red': ['rojo', 'roja', 'red', 'carmesí', 'carmesi', 'crimson', 'rubí', 'ruby'],
    'orange': ['naranja', 'orange', 'anaranjado'],
    'yellow': ['amarillo', 'amarilla', 'yellow', 'dorado', 'dorada', 'gold', 'golden', 'oro'],
    'green': ['verde', 'green', 'esmeralda', 'emerald', 'jade'],
    'blue': ['azul', 'blue', 'zafiro', 'sapphire', 'marino', 'navy'],
    'cyan': ['cian', 'cyan', 'turquesa', 'turquoise', 'celeste', 'aqua'],
    'purple': ['morado', 'morada', 'violeta', 'purple', 'violet', 'lila', 'lilac', 'amatista', 'amethyst', 'púrpura', 'purpura'],
    'pink': ['rosa', 'rosado', 'rosada', 'pink', 'fucsia', 'magenta'],
    'white': ['blanco', 'blanca', 'white', 'nieve', 'snow', 'plateado', 'silver', 'plata'],
    'black': ['negro', 'negra', 'black', 'oscuro', 'oscura', 'dark', 'obsidiana', 'obsidian'],
    'brown': ['café', 'cafe', 'marrón', 'marron', 'brown', 'tierra', 'chocolate'],
    'gray': ['gris', 'grey', 'gray', 'ceniza', 'ash'],
}
RAMPS = {
    'red': ['#5a1a22', '#a8323a', '#e2524a', '#ff8a7a', '#ffc2b0'],
    'orange': ['#6a3418', '#b5653f', '#ff9447', '#ffc07a', '#ffe0b8'],
    'yellow': ['#6a5418', '#b8962e', '#ffd65a', '#ffe690', '#fff6c8'],
    'green': ['#1f4a2c', '#2a7a4a', '#3fae6a', '#9be37a', '#d6f58a'],
    'blue': ['#16295a', '#1f5fa8', '#3d6fd8', '#7fb0ff', '#c6dcff'],
    'cyan': ['#134a5a', '#1f8aa8', '#58c8ff', '#9fe3ff', '#e0f8ff'],
    'purple': ['#2e1a5a', '#4a2f9a', '#7f5ae6', '#a98bff', '#d6c6ff'],
    'pink': ['#5a1a44', '#a8327a', '#ff6ad5', '#ff9be3', '#ffd0f0'],
    'white': ['#7f8aa8', '#b7c4dd', '#dfe8ff', '#f3f6ff', '#ffffff'],
    'black': ['#0d0c18', '#1b1d2b', '#2d2f45', '#4b5170', '#6b7290'],
    'brown': ['#3a2214', '#6a4024', '#8a5a35', '#b5865a', '#e0b88a'],
    'gray': ['#2d2f45', '#4b5170', '#6b7290', '#a3a9c2', '#d6dae8'],
}
STYLE_WORDS = [
    ('tech', ['tecnológico', 'tecnologico', 'tecnológica', 'tecnologica', 'tech', 'technological', 'máquina', 'maquina',
              'machine', 'mecánico', 'mecanico', 'metálico', 'metalico', 'metal', 'cyberpunk',
              'ecumenópolis', 'ecumenopolis', 'robot', 'industrial', 'fábrica', 'fabrica', 'factory', 'nave', 'naves',
              'nodriza', 'nodrizas', 'satélites', 'satelites', 'estaciones']),
    ('lava', ['lava', 'volcán', 'volcan', 'volcanic', 'volcánico', 'volcanico', 'magma', 'fuego', 'fire', 'infierno', 'hell', 'molten', 'fundido']),
    ('ice', ['hielo', 'helado', 'helada', 'ice', 'icy', 'frozen', 'congelado', 'congelada', 'glaciar', 'glacier', 'nieve', 'snow', 'frío', 'frio', 'cold']),
    ('ocean', ['océano', 'oceano', 'ocean', 'mar', 'sea', 'agua', 'water', 'tierra', 'earth', 'continentes', 'continents', 'islas', 'islands', 'habitable', 'vida', 'life', 'bosque', 'forest']),
    ('crystal', ['cristal', 'crystal', 'gema', 'gem', 'diamante', 'diamond', 'cuarzo', 'quartz', 'brillante', 'shiny']),
    ('storm', ['tormenta', 'storm', 'huracán', 'huracan', 'hurricane', 'ciclón', 'ciclon', 'cyclone', 'mancha', 'spot', 'júpiter', 'jupiter']),
    ('rocky', ['desierto', 'desert', 'roca', 'rock', 'rocoso', 'rocky', 'cráter', 'crater', 'cráteres', 'craters', 'marte', 'mars', 'árido', 'arido', 'arid', 'polvo', 'dust']),
    ('bands', ['gaseoso', 'gas', 'gigante', 'giant', 'bandas', 'bands', 'franjas', 'stripes', 'rayas', 'saturno', 'saturn']),
]
NO_RINGS = re.compile(r'\b(sin anillos?|no rings?|without rings?|ringless)\b')
RINGS = re.compile(r'\b(anillos?|rings?|ringed|aros?)\b')
STYLE_DEFAULT = {'lava': ['black', 'orange', 'yellow'], 'ice': ['cyan', 'white'], 'ocean': ['blue', 'green'],
                 'crystal': ['purple', 'cyan'], 'storm': ['orange', 'brown'], 'rocky': ['red', 'orange'],
                 'bands': ['orange', 'yellow'], 'tech': ['gray', 'cyan', 'orange']}


FEATURE_WORDS = {
    'craters': ['cráter', 'crater', 'cráteres', 'craters', 'impactos', 'impacts', 'meteoritos', 'cicatrices'],
    'volcanoes': ['volcán', 'volcan', 'volcanes', 'volcanoes', 'volcano', 'erupción', 'erupcion', 'eruptions'],
    'rift': ['grieta', 'grietas', 'rift', 'cañón', 'canon', 'canyon', 'fractura', 'roto', 'rota', 'partido', 'scar'],
    'cities': ['ciudad', 'ciudades', 'city', 'cities', 'luces', 'lights', 'civilización', 'civilizacion', 'habitado'],
    'storms': ['tormentas', 'storms', 'huracanes', 'hurricanes', 'remolinos', 'ciclones', 'vórtices', 'vortices'],
    'aurora': ['aurora', 'auroras', 'boreal', 'polar lights'],
    'moonlet': ['luna', 'lunita', 'moon', 'moonlet', 'satélite natural', 'compañera'],
}
MOOD_WORDS = {
    'calm': ['tranquilo', 'tranquila', 'calmo', 'calma', 'sereno', 'serena', 'calm', 'peaceful', 'quiet', 'dormido'],
    'wild': ['salvaje', 'caótico', 'caotico', 'furioso', 'furiosa', 'violento', 'violenta', 'wild', 'chaotic',
             'angry', 'turbulento', 'turbulenta', 'hirviente', 'boiling'],
}


def character(t, toks):
    """The character the words ask for; the rest is left to vary()."""
    out = {}
    feats = [f for f, keys in FEATURE_WORDS.items() if any(k in toks or (' ' in k and k in t) for k in keys)]
    if feats:
        out['features'] = feats[:3]
    for mood, keys in MOOD_WORDS.items():
        if any(k in toks for k in keys):
            out['mood'] = mood
    if out.get('mood') == 'wild':
        out['swirl'] = 0.85
    elif out.get('mood') == 'calm':
        out['swirl'] = 0.1
    if any(k in toks for k in ('archipiélago', 'archipielago', 'islas', 'islands', 'archipelago', 'finas', 'fine')):
        out['terrain'] = 2.2
    elif any(k in toks for k in ('continente', 'continentes', 'continents', 'pangea', 'anchas', 'wide')):
        out['terrain'] = 0.6
    if any(k in toks for k in ('atmósfera', 'atmosfera', 'atmosphere', 'neblina', 'niebla', 'fog', 'haze', 'resplandor',
                               'glow', 'brillo', 'denso', 'densa', 'dense')):
        out['haze'] = 0.8
    if any(k in toks for k in ('inclinado', 'inclinados', 'inclinada', 'tilted', 'vertical', 'verticales')):
        out['ringTilt'] = 0.6
        out['ringOpen'] = 0.45
    if any(k in toks for k in ('anchos', 'anchas', 'enorme', 'enormes', 'gigantes', 'huge', 'wide')):
        out['ringWidth'] = 1.5
    return out


def words(text):
    """Lower-cased words, each with its singular forms too (rosados -> rosado)."""
    out = []
    for w in re.findall(r"[\wáéíóúñü]+", text.lower()):
        out.append(w)
        if len(w) > 3 and w.endswith('es'):
            out.append(w[:-2])
        if len(w) > 3 and w.endswith('s'):
            out.append(w[:-1])
    return out


def color_of(word):
    for c, keys in WORDS.items():
        if word in keys or (word.endswith('s') and word[:-1] in keys) or (word.endswith('es') and word[:-2] in keys):
            return c
    return None


def offline(text):
    t = text.lower()
    toks = words(t)
    style = None
    for s, keys in STYLE_WORDS:
        if any(k in toks for k in keys):
            style = s
            break
    style = style or 'bands'
    named = []
    for tok in re.findall(r"[\wáéíóúñü]+", t):
        c = color_of(tok)
        if c and c not in named:
            named.append(c)
    # A colour right after "anillos"/"rings" ("anillos rosados"), or right
    # before "rings" ("pink rings"), belongs to the rings.
    ring_color = None
    m = re.search(r'\b(?:anillos?|aros?|rings?)\s+(?:de\s+color\s+|color\s+|de\s+)?([\wáéíóúñü]+)', t)
    if m:
        ring_color = color_of(m.group(1))
    m = re.search(r'\b([\wáéíóúñü]+)\s+rings?\b', t)
    if m and not ring_color:
        ring_color = color_of(m.group(1))
    surface = [c for c in named if c != ring_color] or STYLE_DEFAULT[style]
    if style == 'lava':
        warm = [c for c in surface if c in ('red', 'orange', 'yellow', 'pink', 'purple', 'green', 'cyan', 'blue')]
        glow = warm[0] if warm else 'orange'
        cols = ['#2b1d24', '#4a2a2a', RAMPS[glow][2], RAMPS[glow][4]]
    elif style == 'ocean':
        waters = [c for c in surface if c in ('blue', 'cyan', 'purple', 'pink')]
        lands = [c for c in surface if c not in waters and c not in ('white', 'black', 'gray')]
        water = RAMPS[waters[0] if waters else 'blue']
        land = RAMPS[lands[0] if lands else 'green']
        cols = [water[1], water[2], land[2], '#e9cf93', '#ffffff']
    elif style == 'tech':
        # Plate and seam from the first metal-ish colour, seas from a water
        # colour, the fissures from a hot one, city lights from a bright one.
        metal = next((c for c in surface if c in ('gray', 'black', 'white', 'blue', 'purple', 'brown')), 'gray')
        water = next((c for c in surface if c in ('cyan', 'blue', 'green', 'purple')), 'cyan')
        hot = next((c for c in surface if c in ('orange', 'red', 'yellow', 'pink')), 'orange')
        light = next((c for c in surface if c in ('cyan', 'yellow', 'green', 'pink', 'white') and c != water), 'cyan')
        cols = [RAMPS[metal][2], RAMPS[metal][1], RAMPS[water][1], RAMPS[water][3], RAMPS[hot][3], RAMPS[light][4]]
    elif style in ('ice', 'rocky', 'crystal'):
        # Solid worlds read their colours dark to light.
        ramp = RAMPS[surface[0]]
        cols = [ramp[1], ramp[2], ramp[3], ramp[4]]
        if len(surface) > 1:
            cols[2] = RAMPS[surface[1]][3]
    else:
        cols = []
        for i in range(5):
            ramp = RAMPS[surface[i % len(surface)]]
            cols.append(ramp[[1, 3, 2, 4, 0][i]])
    rings = bool(RINGS.search(t)) and not NO_RINGS.search(t)
    if NO_RINGS.search(t):
        rings = False
    elif style in ('bands', 'ice', 'crystal', 'tech') and not RINGS.search(t):
        rings = style in ('bands', 'tech')
    ring_ramp = RAMPS[ring_color] if ring_color else RAMPS[surface[-1]]
    spec = {'style': style, 'colors': cols, 'rings': rings, 'ringColors': [ring_ramp[3], ring_ramp[2], ring_ramp[4]],
            'spot': RAMPS['red'][2], 'rim': cols[2] if style == 'lava' else RAMPS[surface[0]][3]}
    if style == 'tech':
        # An artificial ring: metal rails and deck, running lights like the cities.
        spec['ringColors'] = [cols[0], cols[1], cols[5]]
        spec['rim'] = cols[3]
    spec.update(character(t, toks))
    words_kept = [w for w in re.findall(r"[\wáéíóúñü]+", text) if len(w) > 3][:3]
    spec['name'] = ' '.join(words_kept).title()[:40] or 'Custom world'
    return spec


# ------------------------------------------------------------------ ollama


def http_json(url, payload=None, timeout=90):
    data = json.dumps(payload).encode('utf-8') if payload is not None else None
    req = urllib.request.Request(url, data=data, headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read(2 * 1024 * 1024).decode('utf-8'))


def ollama(text, url, model, opener=http_json):
    url = url.rstrip('/')
    if not re.match(r'^https?://[\w.\-:\[\]]+$', url):
        raise ValueError('bad Ollama URL')
    if not model:
        tags = opener(url + '/api/tags', timeout=3)
        names = [m.get('name') for m in tags.get('models', []) if isinstance(m, dict) and m.get('name')]
        if not names:
            raise RuntimeError('no Ollama models')
        model = names[0]
    out = opener(url + '/api/generate', {
        'model': model, 'stream': False, 'think': False, 'format': SCHEMA,
        'system': INSTRUCTIONS, 'prompt': 'Planet description: ' + text,
        'options': {'temperature': 0.7},
    })
    return json.loads(out.get('response') or '{}')


# ------------------------------------------------------------------ hub


def load_hub_client(path=HUB_CLIENT):
    spec = importlib.util.spec_from_file_location('cosmos_planet_hub_client', path)
    if not spec or not spec.loader or not Path(path).is_file():
        raise RuntimeError('the Coordination plugin (hub_client.py) is not installed')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def hub_prompt(text):
    return (INSTRUCTIONS + '\n\nThis request is not about the files in this workspace: do not read, run or change '
            'anything. Reply with one JSON object and nothing else (no prose, no code fence), with exactly these keys: '
            'name (string), style (one of ' + ', '.join(STYLES) + '), colors (3 to 6 "#rrggbb"), rings (true or '
            'false), ringColors (2 or 3 "#rrggbb"), spot ("#rrggbb"), rim ("#rrggbb"), terrain, swirl, haze, ringTilt, '
            'ringOpen, ringWidth (numbers), features (array of 0-3 of ' + ', '.join(FEATURES) + '), mood (one of '
            + ', '.join(MOODS) + '), lore (string).\n\nPlanet description: ' + text)


# ------------------------------------------------------------------ agents' own CLIs


def cli_command(agent, prompt, folder):
    """The command that asks one agent's CLI for a planet: no tools, no files,
    nothing kept (where the CLI allows it). Returns (argv, answer file or None)."""
    if agent == 'claude':
        return ['claude', '-p', '--tools', '', '--strict-mcp-config', '--no-session-persistence',
                '--output-format', 'text', prompt], None
    if agent == 'codex':
        out = os.path.join(folder, 'answer.txt')
        return ['codex', 'exec', '--sandbox', 'read-only', '--skip-git-repo-check', '--ephemeral', '-C', folder,
                '-o', out, prompt], out
    if agent == 'copilot':
        return ['copilot', '-p', prompt, '--no-custom-instructions', '--available-tools', '', '--no-ask-user',
                '-s'], None
    raise ValueError('unknown agent')


def plan_used(agent, now=None):
    """(signed in or None if unknown, percent of its plan used or None) from
    the omarchy.agents usage file, through fleet_probe's reader."""
    try:
        spec = importlib.util.spec_from_file_location('cosmos_planet_fleet_probe', Path(__file__).with_name('fleet_probe.py'))
        probe = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(probe)
        quota = probe.omarchy_quota(agent, now or time.time())
    except Exception:  # noqa: BLE001 - no reading: unknown
        return None, None
    if not quota:
        return None, None
    if quota.get('login'):
        return False, None
    return True, quota.get('used')


def cli_candidates(agent='auto', which=shutil.which, usage=plan_used):
    """The agents to ask, best first: installed, signed in (when omarchy.agents
    knows), and with more than RESERVE of their plan left; fullest tank first."""
    names = CLI_AGENTS if agent == 'auto' else (agent,)
    out = []
    for name in names:
        if name not in CLI_AGENTS or not which(name):
            continue
        signed, used = usage(name)
        if agent == 'auto' and (signed is False or (used is not None and used >= 100 - RESERVE)):
            continue
        out.append((used if used is not None else 50, CLI_AGENTS.index(name), name))
    return [name for _, _, name in sorted(out)]


def cli(text, agent='auto', run=subprocess.run, which=shutil.which, usage=plan_used, timeout=CLI_TIMEOUT):
    """(planet dict, engine label) from an agent's own CLI."""
    names = cli_candidates(agent, which, usage)
    if not names:
        raise RuntimeError('no agent CLI available' if agent == 'auto' else '%s CLI not available' % agent)
    notes = []
    for name in names[:2]:
        with tempfile.TemporaryDirectory(prefix='cosmos-planet-') as folder:
            argv, answer_file = cli_command(name, hub_prompt(text), folder)
            try:
                done = run(argv, cwd=folder, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL, check=False)
                answer = Path(answer_file).read_text() if answer_file and Path(answer_file).is_file() else done.stdout
                if done.returncode != 0 and not answer.strip():
                    raise RuntimeError('exit %s' % done.returncode)
                return json_in(answer[:200000]), name + ' (CLI)'
            except Exception as e:  # noqa: BLE001 - try the next agent
                notes.append('%s: %s' % (name, str(e)[:80]))
    raise RuntimeError('; '.join(notes))


def json_in(summary):
    """The JSON object in an agent's answer, even with words around it."""
    start, end = summary.find('{'), summary.rfind('}')
    if start < 0 or end <= start:
        raise RuntimeError('no JSON in the answer')
    return json.loads(summary[start:end + 1])


def hub(text, agent='auto', workspace='', client=None, sleep=time.sleep, clock=time.monotonic, timeout=HUB_TIMEOUT):
    """(planet dict, engine label) from a Hub task."""
    if agent not in HUB_AGENTS:
        raise ValueError('unknown Hub agent')
    client = client or load_hub_client()
    snap = client.snapshot()
    if not isinstance(snap, dict) or snap.get('status') != 'ready' or not snap.get('online'):
        raise RuntimeError('the Hub is not online')
    if agent in ('claude', 'codex', 'copilot') and agent not in (snap.get('agents') or []):
        raise RuntimeError('%s is not available on the Hub' % agent)
    spaces = [w for w in snap.get('workspaces') or [] if isinstance(w, str)]
    if workspace and workspace not in spaces:
        raise RuntimeError('no Hub workspace %s' % workspace)
    workspace = workspace or next((w for w in ('cosmos', 'omarchy-cosmos') if w in spaces), spaces[0] if spaces else '')
    if not workspace:
        raise RuntimeError('the Hub has no workspace')
    task = client.call('/tasks', {'request_key': 'cosmos-planet-' + uuid.uuid4().hex, 'prompt': hub_prompt(text),
                                  'workspace': workspace, 'execution': agent, 'allow_external': agent != 'local'})
    task_id = task.get('id') if isinstance(task, dict) else None
    if not isinstance(task_id, str) or not re.fullmatch('[a-f0-9]{32}', task_id):
        raise RuntimeError('the Hub did not take the task')
    deadline = clock() + timeout
    while True:
        state = client.call('/tasks/' + task_id)
        status = state.get('status') if isinstance(state, dict) else None
        if status == 'completed':
            result = state.get('result') or {}
            summary = result.get('summary') if isinstance(result, dict) else ''
            metrics = result.get('metrics') if isinstance(result.get('metrics'), dict) else {}
            used = metrics.get('engine') if metrics.get('engine') in ('local', 'codex', 'claude', 'copilot') else agent
            return json_in(str(summary or '')), 'hub · ' + used
        if status in ('failed', 'cancelled'):
            raise RuntimeError('the Hub task %s' % status)
        if status == 'needs_input' or clock() > deadline:
            try:
                client.call('/tasks/' + task_id + '/cancel', {})
            except Exception:  # noqa: BLE001 - the task is abandoned either way
                pass
            raise RuntimeError('the Hub task asked for input' if status == 'needs_input' else 'the Hub took too long')
        sleep(HUB_POLL)


# ------------------------------------------------------------------ claude


def claude_key():
    if os.environ.get('ANTHROPIC_API_KEY'):
        return None  # the SDK reads it itself
    try:
        if KEY_FILE.is_file():
            key = KEY_FILE.read_text().strip()
            return key or None
    except OSError:
        pass
    return None


def claude(text, model, sdk=None):
    if sdk is None:
        try:
            import anthropic as sdk
        except ImportError:
            raise RuntimeError('the anthropic package is not installed (pip install anthropic)')
    key = claude_key()
    client = sdk.Anthropic(api_key=key) if key else sdk.Anthropic()
    response = client.beta.messages.create(
        model=model or DEFAULT_CLAUDE_MODEL,
        max_tokens=16000,
        betas=['server-side-fallback-2026-07-01'],
        fallbacks='default',
        output_config={'effort': 'low', 'format': {'type': 'json_schema', 'schema': SCHEMA}},
        system=INSTRUCTIONS,
        messages=[{'role': 'user', 'content': 'Planet description: ' + text}],
    )
    if response.stop_reason == 'refusal':
        raise RuntimeError('Claude declined this description')
    body = next((b.text for b in response.content if b.type == 'text'), '')
    return json.loads(body)


# ------------------------------------------------------------------ main


def create(text, engine='auto', ollama_url='http://127.0.0.1:11434', ollama_model='', claude_on=False,
           claude_model='', ollama_fn=ollama, claude_fn=claude, hub_on=False, hub_agent='auto', hub_workspace='',
           hub_fn=hub, cli_on=False, cli_fn=cli):
    text = ' '.join(str(text).split())[:MAX_DESCRIPTION]
    if not text:
        raise ValueError('empty description')
    # "hub" is "my agents": through the Hub when there is one, else their CLIs.
    order = {'auto': ['hub', 'cli', 'claude', 'ollama', 'offline'], 'hub': ['hub', 'cli', 'ollama', 'offline'],
             'cli': ['cli', 'ollama', 'offline'], 'claude': ['claude', 'ollama', 'offline'],
             'ollama': ['ollama', 'offline'], 'offline': ['offline']}.get(engine, ['offline'])
    notes = []
    for name in order:
        label = name
        try:
            if name == 'hub':
                if not hub_on and engine != 'hub':
                    continue
                raw, label = hub_fn(text, hub_agent, hub_workspace)
                spec = clean(raw)
            elif name == 'cli':
                if not cli_on and engine not in ('cli', 'hub'):
                    continue
                if hub_agent == 'local':
                    continue
                raw, label = cli_fn(text, hub_agent)
                spec = clean(raw)
            elif name == 'claude':
                if not claude_on:
                    continue
                spec = clean(claude_fn(text, claude_model))
            elif name == 'ollama':
                spec = clean(ollama_fn(text, ollama_url, ollama_model))
            else:
                spec = clean(offline(text))
        except Exception as e:  # noqa: BLE001 - any engine failure falls through to the next
            notes.append('%s: %s' % (name, str(e)[:120]))
            continue
        if spec:
            spec['seed'] = seed_for(text)
            spec.setdefault('name', 'Custom world')
            vary(spec, text)
            return {'engine': label, 'planet': spec, 'notes': notes}
        notes.append('%s: unusable answer' % name)
    raise RuntimeError('; '.join(notes) or 'no engine worked')


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--engine', default='auto', choices=['auto', 'hub', 'cli', 'ollama', 'claude', 'offline'])
    ap.add_argument('--cli', default='off', choices=['on', 'off'])
    ap.add_argument('--hub', default='off', choices=['on', 'off'])
    ap.add_argument('--hub-agent', default='auto', choices=list(HUB_AGENTS))
    ap.add_argument('--hub-workspace', default='')
    ap.add_argument('--ollama-url', default='http://127.0.0.1:11434')
    ap.add_argument('--ollama-model', default='')
    ap.add_argument('--claude', default='off', choices=['on', 'off'])
    ap.add_argument('--claude-model', default='')
    ap.add_argument('description', nargs='+')
    a = ap.parse_args(argv)
    try:
        workspace = a.hub_workspace if re.fullmatch('[a-zA-Z0-9_-]{0,80}', a.hub_workspace) else ''
        out = create(' '.join(a.description), a.engine, a.ollama_url, a.ollama_model, a.claude == 'on', a.claude_model,
                     hub_on=a.hub == 'on', hub_agent=a.hub_agent, hub_workspace=workspace, cli_on=a.cli == 'on')
    except Exception as e:  # noqa: BLE001
        print(json.dumps({'error': str(e)[:300]}))
        return 1
    print(json.dumps(out, ensure_ascii=False))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
