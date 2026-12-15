# Cosmos

**A living pixel-art space scene for [Omarchy](https://omarchy.org), spanning every monitor as one panorama.**

[Español](README.es.md) · [Website](https://lnavarrocarter.github.io/omarchy-cosmos/)

![Cosmos across three monitors: the dog flies out to fight pirates, then the planet overloads and the station turns its searchlight on it](docs/three-screens.gif)

One simulation drives every screen. Rocks, space cats, satellites and comets keep their momentum as they cross from one
monitor to the next and bend around the planet's gravity. A castaway astronaut lives on a floating island with a cat and
a dog. Every few minutes a short story plays somewhere in the panorama: there are 107 of them.

![One monitor: the cat chases the dog around the island, with the planet and the station as companions](docs/one-screen.gif)

## Install

```bash
omarchy plugin add https://github.com/lnavarrocarter/omarchy-cosmos --enable
```

When you are asked where to put the bar widget, pick a section or skip it; the scene does not need it.

For the matching look (palette, nebula window borders, motion and frosted glass), install the theme too:

```bash
omarchy theme install https://github.com/lnavarrocarter/omarchy-cosmos-theme
```

The scene draws on the desktop layer, under your windows, and lets clicks through to the desktop.

**Requirements.** Omarchy 4 (tested on 4.0.0-alpha), Hyprland, `python3`. Optional: `nvidia-smi` or an AMD GPU for GPU
readings.

**Update and remove.**

```bash
omarchy plugin update lnavarrocarter.cosmos
omarchy plugin remove lnavarrocarter.cosmos
```

## What's on screen

Zones are assigned to monitors from left to right:

| Monitors | Zones |
| --- | --- |
| 1 | the island |
| 2 | planet, island |
| 3 | planet, island, station |
| 4 or more | planet, island in the middle, station on the last one, open sky in between |

- **Planet**: a ringed gas giant with orbiting moons.
- **Island**: the astronaut, the cat and the dog take turns at vignettes: fishing for stars, waving at a passing shuttle,
  sleeping by the fire, the cat chasing a fish, stargazing.
- **Station**: a turning wheel and a habitat whose crew walk past the windows. A shuttle docks now and then.

Episodes only play where their zone exists, so with one screen you get the island and sky stories.
To keep Cosmos on some monitors only, list them in `monitors`.

![Two monitors: a UFO abducts a cow next to the turning planet](docs/two-screens.gif)

### Episodes

107 short stories. They play like a deck of cards: one comes back only after most of the others that can play
at that moment have had their turn, and Cosmos remembers what played in `~/.config/cosmos/episodes.json`, so a
restart does not shuffle the deck again.

- A UFO abducts a cow.
- The dog sneaks out to fight pirates while the astronaut sleeps.
- Pizza delivery by scooter.
- A whale, a dragon, a giant rubber duck.
- A wormhole, a real eclipse, fireflies that spell the time.

Some depend on the date or time of day: a sleigh in December, a ghost ship in October, fireworks on New Year's Eve, a
rooster at dawn.

The scenery joins in: wind bends the palm, the station's windows throw a party.

- **Click** the island for a random episode, or click the dog, the cat or the astronaut for one of their own reactions.
- **Drag** a drifting rock and throw it: it keeps your pointer's speed until gravity and drag take over.
- **Your computer** stirs the weather:
  - CPU brings storms and the aurora to the planet;
  - RAM thickens the asteroid field;
  - GPU spins the station's wheel.
- **Your computer lives in the planet** (`planetMachine`, on by default): the fuller your home disk, the further the
  polar caps reach, and nearly full (90 %) their edge cracks and glows; the RAM in use brings clouds (up to ten); a busy
  CPU spins the planet up to three times faster and brings its big moments (storms, eruptions, geysers) sooner. Your
  design stays the same: on another computer, the same planet lives differently. The billboard's tooltip and the
  Studio say what each part is doing now.
- **Day cycle**: the sun crosses the panorama between `sunrise` and `sunset`, and the moon shows its real phase at night.
  A rocket crosses every hour with the time.
- **Screensaver**: after Omarchy's `idle.screensaver` delay, the scene covers every screen with a clock, and episodes
  play back to back.
  - Omarchy's own terminal screensaver runs at the same moment. Turn it off with `omarchy toggle screensaver` if you
    prefer Cosmos.
  - Preview it with `omarchy-shell lnavarrocarter.cosmos preview`.

## Cosmos Studio: make it yours

Right-click the bar widget, or run `omarchy-shell lnavarrocarter.cosmos studio`. A card opens over a live view of the
scene, and every change shows as you make it:

- **Scene**: turn each animation on or off (episodes, comets, warp, sun and moon, the hourly rocket, throwing rocks,
  weather), how often episodes play, how many rocks, cats and satellites drift by, the screensaver and the frame rate.
- **What's on screen**: which of the planet, your little world and the station appear, and the hero: with one or two
  screens the hero stays big and the others join as small companions to one side, so a single screen can hold all
  three.
- **Home, station & planet**: where the castaway lives (an island, a tiny planet with a house and a tree, a floating
  castle or a starship); the space station (classic, a big turning **torus**, a **spire** with solar wings and a hangar,
  or a hexagonal **citadel**), each with shuttles that come and go and crew on spacewalks; and the planet: ten presets
  (ringed, storm, amethyst, ice, lava, ocean, desert, toxic, crystal, and **Broken Forge**, a machine world with an
  artificial broken ring, satellites, stations, motherships, a space elevator, ring turrets that shoot scrap down, and
  chunks of crust that tear off at the fissures and spill their seas), rings on or off, or **one made from your own
  description**. Every planet has a **character**: its terrain (huge continents to archipelagos), turbulence,
  atmosphere, how its rings lean, open and spread, up to three marks of its own (craters, volcanoes, a great rift,
  cities, storms, aurora, a moonlet), a mood (calm, lively, wild: how fast it lives) and a line of lore. The AI picks
  them; the Studio lets you tune them by hand. **Keep and share**: a gallery of up to 12 planets (the AI's are kept on their own), and **Copy code**,
  a `cosmos-planet:1:…` code of the planet's design to paste anywhere; pasting one back gives the same planet, checked
  like any other, so a code can carry nothing but a planet.
- **Characters**: colours for the astronaut's suit, visor and accent, the cat, the dog and the shuttle. Episodes use
  them too.
- **Home, station & planet** also holds **memory and projects**: the memory scene, project moons and how many, and the
  projects folder.
- **Fleet**: the optional agent fleet; also inactive agents or not, how many hangars of their own before the others
  share one, **ships that wear out** (the more of its plan an agent spends, the more beaten its ship; a full tank shines
  like new), and per agent (the core four and every omarchy.agents one): its ship's shape, its colour, and whether it
  shows at all.
- **AI**: what this computer has (coding agents from omarchy.agents and their CLIs on `PATH`, never run; the Workbench
  Hub; Ollama and its models; whether a Claude API key is set, never read out), found by `agents_detect.py` each time
  the Studio opens, and **Set up for me**, which shows what it would change before applying it. Then who makes your
  planets (automatic, your agents through the Hub, a local model, Claude with a key, or no AI), each marked available or
  why not, and the engine it would really use right now. Advanced options: the Hub's agent and workspace, Ollama's
  model and address, Claude's API key switch and model.

### Planets from a description

Write something like "a frozen blue world with pink rings" and press *Create planet*, or run
`omarchy-shell lnavarrocarter.cosmos planet "a frozen blue world with pink rings"`. The model only chooses parameters
(style, colours, rings, a name); Cosmos draws the pixel art, and every value is checked before it is used. Engines, best
first:

| Engine | What it needs | Privacy |
| --- | --- | --- |
| Workbench Hub | turned on in the Studio (AI tab), a running Hub and the Coordination plugin (`local.coordination`); it uses your agents' own subscriptions | the description goes to the agent the Hub runs, as a read-only task in its history |
| Your agents' CLIs (no Hub) | Claude Code, Codex or Copilot installed and signed in; used with **My agents** chosen, or in automatic once allowed in the Studio. Automatic picks the one with most plan left (omarchy.agents) and keeps a 20 % reserve | the description goes to that agent, run with no tools (Codex: read-only sandbox) in an empty temporary folder that is removed; on your subscription |
| Claude | turned on in the Studio, `pip install anthropic`, and a key in `ANTHROPIC_API_KEY`, `~/.config/cosmos/anthropic-key` or an `ant auth login` profile | the description is sent to Anthropic |
| Ollama | a local [Ollama](https://ollama.com) with any model (`ai.ollamaUrl`, `ai.ollamaModel`) | stays on your computer |
| Built-in reader | nothing: it understands colours, styles and rings in English and Spanish | stays on your computer |

"Best available" tries them in that order; the Hub and Claude are off until you turn them on.

## Commands

```bash
omarchy-shell lnavarrocarter.cosmos episodes            # list episode ids
omarchy-shell lnavarrocarter.cosmos episode <id|random> # play one now
omarchy-shell lnavarrocarter.cosmos click dog           # dog, cat or astronaut
omarchy-shell lnavarrocarter.cosmos event idle          # simulate an event (see below)
omarchy-shell lnavarrocarter.cosmos rocket              # launch the hourly rocket now
omarchy-shell lnavarrocarter.cosmos planetEvent auto    # the planet's big moment now (or name one: eruption, hurricane…)
omarchy-shell lnavarrocarter.cosmos story blackHole     # an interactive story now; `stories` lists the endings you found
omarchy-shell lnavarrocarter.cosmos preview             # screensaver preview (stop to end)
omarchy-shell lnavarrocarter.cosmos showcase 60         # scene over your windows, no clock, for recording
omarchy-shell lnavarrocarter.cosmos status              # version, zones, readings, options
omarchy-shell lnavarrocarter.cosmos studio              # open or close Cosmos Studio
omarchy-shell lnavarrocarter.cosmos studioTab world     # open it at a tab: scene, world, crew, fleet, ai
omarchy-shell lnavarrocarter.cosmos planet "<words>"    # create a planet from a description
```

## Configuration

The Studio covers most of it. Everything is saved in `~/.config/cosmos/config.json`, outside the plugin folder, so
updates and reinstalls never touch it and edits apply on save. `config.example.json` in the plugin lists every key.
(Older versions kept a `config.json` in the plugin folder; it is copied to the new place on first start.)

| Key | Meaning |
| --- | --- |
| `enabled` | turn the scene off without removing the plugin |
| `fps` | visual update rate, 10–144 (30 halves the CPU use) |
| `bezelGap` | pixels of hidden world between monitors, so motion lines up across bezels |
| `verticalOffsets` | per-monitor vertical shift in px, e.g. `{"DP-2": 40}` |
| `zones` | per-monitor zone (`planet`, `castaway`, `station`, `void`), e.g. `{"HDMI-A-1": "station"}` |
| `monitors` | only these monitors show Cosmos, e.g. `["DP-2"]`; empty means all (zones follow the ones listed) |
| `show` | which places appear: `{"planet": true, "castaway": true, "station": true}` |
| `hero` | with one or two screens, the place shown big (`planet`, `castaway` or `station`); the rest join as small companions to one side |
| `rocks`, `cats`, `tourists`, `satellites` | how many drifting bodies |
| `comets`, `cometEvery` | comets on or off, and their interval range in seconds |
| `sceneSeconds` | min and max length of each island vignette |
| `pauseOnFullscreen` | hide the scene under fullscreen windows; pause when every screen has one |
| `seed` | changes the starting layout |
| `weather`, `weatherSeconds` | CPU, RAM, GPU and home disk readings, and how often to take them |
| `sessionMissions` | a working Claude Code, Codex or Copilot turn flies a mission to its project's moon, no Hub needed |
| `planetMachine` | the computer lives in the planet: disk → polar caps, RAM → clouds, CPU → spin and big moments |
| `planetGallery` | the Studio's kept planets (designs only, at most 12) |
| `dayCycle`, `sunrise`, `sunset` | sun and moon; times as `"HH:MM"` (default 06:35 and 20:40) |
| `planetSpin`, `spinMinutes` | the planet turns, a full turn every `spinMinutes` (default 40) |
| `planetFx` | life on the planet to suit its style: clouds and sun glint on oceans, erupting vents on lava, aurora and sparkle on ice, dust and impacts on rock, prism glints on crystal, beacons and sparks on the forge |
| `planetEvents`, `planetEventEvery` | a big planet moment now and then (seconds between, default 180–420): superstorm, hurricane, eruption, geyser, meteor shower, resonance or overload |
| `couriers` | shuttles and rockets travel between the planet, the island and the station, across monitors (or between the main place and its companions on one screen); a big planet moment sends the station's shuttle out, the station turns a searchlight on it and the island notices |
| `stories` | interactive stories that unlock as you play: click the dog a few times and a tiny black hole appears (drag the dog away from it, then choose who closes it); click the cat a few times and a spell book glows on the sand (throw the yarn to stop the evil cat's spell, then break it). Around the station and the planet, stories turn up by chance: an astronaut adrift, a blackout, a satellite going down, a rocket lift-off and a whale tangled in the ring. You click, drag, press SPACE again and again, and choose; every choice has its own ending, and the ones you found are kept |
| `hourlyRocket` | a rocket every hour |
| `warp` | stars streak when you switch workspace |
| `screensaver`, `marathon` | the scene as screensaver; back-to-back episodes while it shows |
| `episodes`, `episodeEvery` | random episodes, and their interval range in seconds (default 120–300) |
| `eventEpisodes`, `idleSeconds` | episodes that answer events; seconds idle before you count as away |
| `specialDates` | your own dates, e.g. `{"birthday": "05-14"}` (an episode plays that day) |
| `throwRocks` | rocks can be dragged and thrown |
| `look` | colours (`astronaut`, `cat`, `dog`, `shuttle`, `ships`), `home` (`island`, `planetoid`, `castle`, `ship`), `station` (`classic`, `torus`, `spire`, `citadel`) and `planet` (a `preset`, or `style`, `colors`, `rings`, `ringColors`…) |
| `ai` | planets from a description: `engine` (`auto`, `hub` = my agents, `cli`, `ollama`, `claude`, `offline`), `cli` (your agents' CLIs allowed in automatic or not), `hubAgent` (`auto` or the agent), `claude` (allowed or not), `ollamaUrl`, `ollamaModel`, `claudeModel` |

Events that trigger episodes:

- `idle`: you step away;
- `back`: you come back;
- `cpuSpike`: the CPU goes over 85 %;
- `hour`: every hour, on the hour;
- `clickDog`, `clickCat`, `clickAstronaut`: clicks on the characters.

With the agent fleet on, there are also `taskDone`, `taskFailed`, `needsInput` and `prompt`.

## Optional: agent fleet

Off by default. With `"fleet": true` the station becomes a base for your AI coding agents (Claude Code, Codex, Copilot
and a local model). Each one gets a hangar, a ship and a fuel tank sized by `budgets`, a daily token budget per agent.

- Each prompt you send launches a small scout across the screens.
- Episodes answer your agents' work: confetti when a task finishes, the dog repairs a ship when one fails, a question
  mark when an agent waits for you.
- The bar widget shows a fleet light and the fuel per agent.
- The other agents `omarchy.agents` knows (Gemini, Cursor, Grok…) join the fleet while they are active: signed in, or
  used today. While there are at most seven hangars in all, each gets one; past that they share one big hangar with a
  badge each, and their ships fly out of it when their prompt count rises. The row of hangars always fits on the screen
  of the place it sits under, closer together or smaller when that screen is narrow.

**What it reads.** `fleet_probe.py` reads usage numbers only: today's token counts and prompt times from the Claude Code
(`~/.claude/projects`), Codex (`~/.codex/sessions`) and GitHub Copilot CLI (`~/.copilot/session-state`) session logs. Prompt and answer text is never read out. Its cache
lives in `~/.cache/cosmos/`. Nothing leaves your computer. When the official `omarchy.agents` plugin is installed, each
tank shows the most used plan window it reports (`~/.local/state/omarchy/agents/usage/<agent>.json`, fresh within 30
minutes; account names are never read out), the same balance the Workbench Hub uses to assign tasks. Without it, Codex's
own logged limits are used, and `budgets` for the rest. A red mark on each tank shows `fuelReserve` (default `0.2`, the
Hub's reserve for your interactive work).

**Missions from your sessions, no Hub needed** (`sessionMissions`, on by default). While Claude Code, Codex or Copilot
works on a turn on this computer, its ship flies a mission to the moon of the project it works in (with `projectMoons`;
else it orbits the planet), and comes home when the turn ends. A Codex or Copilot turn lasts from its start to its end
event; a Claude Code turn from your prompt until 90 seconds without a new record. Of a session's folder only the
project's name is used: the folder name of its git root, or of the folder itself; never its path, and never your home
folder's name. Without the Coordination plugin the billboard shows `SESSIONS: N WORKING` in blue instead of a Hub
status. Hub tasks, when there is a Hub, come first.

Otherwise a ship patrols while its CLI is in use: a prompt or answer in the last `interactiveSeconds`. Hub tasks that
finish faster than one probe still fly a short mission.

The local model ship (Qwen) counts Hub tasks only, unless you set `ollamaJournal`: then it also counts direct use of
Ollama from its systemd journal. Only the numeric llama.cpp timing lines (`prompt eval time`, `eval time`, `processing
task`) are matched; every other line, including any prompt text the server logs, is discarded. Hub tasks run on the
same Ollama, so their local tokens are not added twice.

`"hub": true` also reads tasks from the Coordination plugin (`local.coordination`) when it is installed. Clicking a ship
opens it.

When the Coordination plugin ships `usage.py` (its "Today's usage" tab), the agent numbers come from it instead, so
Cosmos and Coordination show the same counts; it applies the same numbers-only rules and also reads the
`workbench-ollama` journal unless `ollamaJournal` names another unit. Without it, Cosmos reads the logs itself as above.

| Key | Meaning |
| --- | --- |
| `fleet`, `hub` | show the fleet; read Hub tasks |
| `fleetSeconds` | how often to probe |
| `interactiveSeconds` | how recent CLI use must be for a ship to patrol |
| `ollamaJournal` | off (`""`) by default; the systemd unit that runs Ollama, to count direct local model use: a user unit by name (`"workbench-ollama"`), a system unit as `"system:ollama"` |
| `budgets` | daily token budget per agent, used when no plan limit is known, e.g. `{"claude": 5000000}` |
| `fuelReserve` | fraction of each plan marked as reserve on the tank (`0` hides the mark) |
| `projectMoons`, `maxMoons` | one moon per project, if the Workbench plugin (`local.workbench`) is installed |

## What works without the Hub

Cosmos stands on its own. A few extras read companion tools from the author's own setup; when they are missing the
extra simply does not show, with no errors.

| Part | Works out of the box | Needs |
| --- | --- | --- |
| Scene, island, station, episodes, rocks, warp, screensaver | yes | `python3` |
| Day and night (the planet and moons are lit by the hour) | yes, on by default | nothing |
| CPU, RAM and GPU weather | yes | `nvidia-smi` or an AMD GPU for GPU readings |
| Agent fleet: ships patrol while you use a coding CLI | yes, with `"fleet": true` | the CLI's own local logs |
| Fleet missions from Hub tasks, clicking a ship | no | the Coordination plugin (`local.coordination`) and `"hub": true` |
| One moon per project (`projectMoons`) | no | the Workbench plugin (`local.workbench`) |
| Memory scene (cities on the planet) | partly, with `"memoryScene": true` | a projects folder (`projectsRoot`); see below |

## Optional: memory scene

Off by default. With `"memoryScene": true`, each folder in `projectsRoot` (`~/Local/project` by default; set it to
wherever you keep your repositories, e.g. `"~/code"`) becomes a city on the planet. If the folder is missing or empty,
nothing changes.

| On screen | What drives it |
| --- | --- |
| A project's city | Its size grows with the project's GB (log scale) and its colour comes from its main language. Hover it for the name, size and documents. Cities light up on the night side. |
| Buildings | Each `agentes/[agent]*.md` file in the project (notes that coding agents leave for each other, e.g. `agentes/[claude]review.md`). Without that convention, cities have no buildings. |
| Moons and satellites | Each project orbits as a moon (100 MB or more) or a satellite, closer the more active it is. A `.project.json` with `"status": "paused"` or `"archived"` dims it. |
| Red beacon, passengers | Someone working on the project, and the models each agent used today. These need the Coordination plugin. |

`memory_probe.py` builds the scene every `memorySeconds` (15 by default). Project sizes and languages are measured in a
separate low-priority run at most every 30 minutes and cached in `~/.cache/cosmos/project-sizes.json`. The probe only
reports names, relative paths, times and counts, never document text.

| Key | Meaning |
| --- | --- |
| `memoryScene` | show project cities on the planet |
| `projectsRoot` | the folder whose subfolders are your projects (`~` allowed) |
| `memorySeconds` | how often to probe |

## Make your own episodes

Episodes are data: each pack in `episodes/*.js` describes actors moving along keyframed paths, plus particles, shots,
ropes and beams, and when the episode may play.

- **`EPISODES.md`** documents the format (in Spanish) and the catalog.
- `node tools/storyboard.js <id> out.png [times…]` draws moments of an episode to a PNG, so you can check it without
  watching the desktop.
- `node tools/planet-storyboard.js out.png [preset] [times…]` and `node tools/station-storyboard.js out.png [time]
  [models…]` do the same for the planet screen and the station models.

## Development

```bash
node --test "tests/*.test.js"                       # engine, physics and every episode in every pack
python3 -m unittest discover -s tests    # probes
omarchy plugin validate .
```

After editing QML, run `omarchy restart shell`: service plugins are not always recreated by the hot reload.

## License

[MIT](LICENSE) © lnavarrocarter
