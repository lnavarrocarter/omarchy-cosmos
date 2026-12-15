import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "physics.js" as Physics
import "sprites.js" as Sprites
import "fleet.js" as Fleet
import "memory.js" as Memory
import "daycycle.js" as Day
import "machine.js" as Machine
import "episodes.js" as Episodes
import "looks.js" as Looks
import "stationlife.js" as StationLife
import "zones.js" as Zones
import "planetfx.js" as PlanetFx
import "stories.js" as Stories

// Cosmos: one living space scene spread across every screen.
//
// The screens are laid side by side into one wrapped world (with optional
// bezel gaps and per-screen vertical leveling). A single simulation drives
// it, so a rock leaving one monitor enters the next with the same momentum.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // ------------------------------------------------------------ config

  readonly property var defaults: ({
    enabled: true,
    fps: 60,
    bezelGap: 0,
    verticalOffsets: ({}),
    zones: ({}),
    monitors: [],
    // Which places to show, and the hero: with fewer screens than places the
    // hero stays big and the rest join as small companions (zones.js).
    show: ({ planet: true, castaway: true, station: true }),
    hero: "castaway",
    timeScale: 1,
    rocks: 12,
    cats: 2,
    tourists: 1,
    satellites: 2,
    comets: true,
    cometEvery: [25, 70],
    sceneSeconds: [14, 26],
    pauseOnFullscreen: true,
    seed: 1987,
    fleet: false,
    memoryScene: false,
    stories: true,
    memorySeconds: 15,
    projectsRoot: "~/Local/project",
    hub: false,
    fleetSeconds: 10,
    interactiveSeconds: 120,
    ollamaJournal: "",
    budgets: ({ claude: 5000000, codex: 3000000, copilot: 1000000 }),
    fuelReserve: 0.2,
    // The fleet's crew (Studio, Fleet tab): also the agents omarchy.agents
    // knows that are not active, agents hidden from the scene, hangars of
    // their own before the others share one, and ships that age as an
    // agent's plan runs down.
    fleetAll: false,
    // A working turn of Claude Code, Codex or Copilot on this computer flies
    // as a mission to its project's moon, with or without the Hub.
    sessionMissions: true,
    hiddenAgents: [],
    maxHangars: 7,
    shipWear: true,
    weather: true,
    weatherSeconds: 15,
    projectMoons: false,
    maxMoons: 8,
    warp: true,
    screensaver: true,
    dayCycle: true,
    planetSpin: true,
    spinMinutes: 40,
    planetFx: true,
    // The computer lives in the planet (machine.js): disk → polar caps,
    // RAM → clouds, CPU → spin and big moments.
    planetMachine: true,
    // Planets kept in the Studio (looks.js gallery): designs only.
    planetGallery: [],
    planetEvents: true,
    planetEventEvery: [180, 420],
    couriers: true,
    sunrise: "06:35",
    sunset: "20:40",
    hourlyRocket: true,
    episodes: true,
    episodeEvery: [120, 300],
    eventEpisodes: true,
    idleSeconds: 120,
    specialDates: ({}),
    marathon: true,
    throwRocks: true,
    look: ({}),
    // Planets from a description (planet_ai.py): engine auto | hub | ollama | claude | offline.
    // hub: a Workbench Hub task; hubAgent auto (the Hub picks) or one agent;
    // hubWorkspace "" lets planet_ai.py pick one.
    ai: ({ engine: "auto", ollamaUrl: "http://127.0.0.1:11434", ollamaModel: "", claude: false, claudeModel: "",
           hub: false, hubAgent: "auto", hubWorkspace: "", cli: false })
  })
  property var cfg: defaults

  function pluginPath(name) {
    return decodeURIComponent(String(Qt.resolvedUrl(name)).replace(/^file:\/\//, ""))
  }

  // What the user wrote in config.json, as written: the Studio edits this
  // and saves it back, so defaults never get copied into the file.
  property var userConfig: ({})
  property string layoutKey: ""

  function readConfig(text) {
    var merged = ({}), user = ({})
    for (var k in defaults) merged[k] = defaults[k]
    try {
      user = JSON.parse(text || "{}")
      if (!user || typeof user !== "object" || Array.isArray(user)) user = ({})
      for (var u in user) if (u in defaults && user[u] !== null) merged[u] = user[u]
    } catch (e) {
      console.warn("cosmos: config.json is not valid JSON, using defaults:", e)
      user = ({})
    }
    merged.fps = Math.max(10, Math.min(144, Number(merged.fps) || 60))
    merged.bezelGap = Math.max(0, Math.min(800, Number(merged.bezelGap) || 0))
    userConfig = user
    cfg = merged
    // Only what changes the layout restarts the simulation; colours, the
    // planet and switches take effect in place.
    var normLook = Looks.normalize(merged.look)
    var key = JSON.stringify([merged.bezelGap, merged.verticalOffsets, merged.zones, merged.monitors, merged.rocks,
      merged.cats, merged.tourists, merged.satellites, merged.seed, normLook.home, normLook.station, merged.show, merged.hero])
    if (key !== layoutKey) { layoutKey = key; rebuild() }
  }

  // Write a whole config (the Studio's undo and reset).
  function replaceConfig(obj) {
    var text = JSON.stringify(obj && typeof obj === "object" ? obj : {}, null, 2) + "\n"
    configFile.setText(text)
    configMissing = false
    readConfig(text)
  }

  // Save some keys into config.json (look is merged one level deep, so
  // { look: { cat: {...} } } keeps the rest of look). null removes a key.
  function saveConfig(patch) {
    var out = JSON.parse(JSON.stringify(userConfig || {}))
    for (var k in patch) {
      if (!(k in defaults)) continue
      var v = patch[k]
      if (v === null) { delete out[k]; continue }
      if (k === "look" && v && typeof v === "object") {
        var look = out.look && typeof out.look === "object" ? out.look : ({})
        for (var part in v) {
          if (v[part] === null) delete look[part]
          else if (v[part] && typeof v[part] === "object" && !Array.isArray(v[part]) && part !== "planet") {
            var g = look[part] && typeof look[part] === "object" ? look[part] : ({})
            for (var f in v[part]) g[f] = v[part][f]
            look[part] = g
          } else look[part] = v[part]
        }
        out.look = look
      } else out[k] = v
    }
    var text = JSON.stringify(out, null, 2) + "\n"
    configFile.setText(text)
    configMissing = false
    readConfig(text)
  }

  // Settings live in ~/.config/cosmos/config.json, outside the plugin
  // folder: Omarchy reloads a plugin whenever a file in its folder changes,
  // which would restart the scene (and close the Studio) on every edit, and
  // `omarchy plugin update`/`remove` would fight with it. A config.json left
  // in the plugin folder by older versions is still read until the first save.
  readonly property string configDir: Quickshell.env("HOME") + "/.config/cosmos"
  Process {
    command: ["mkdir", "-p", root.configDir]
    running: true
  }

  FileView {
    id: configFile
    path: root.configDir + "/config.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { root.configMissing = false; root.readConfig(text()) }
    onLoadFailed: { root.configMissing = true; legacyConfig.reload() }
  }
  property bool configMissing: false

  FileView {
    id: legacyConfig
    path: root.pluginPath("config.json")
    printErrors: false
    // Move it (or an empty config) to the new place, so it is watched there.
    onLoaded: if (root.configMissing) root.adoptConfig(text())
    onLoadFailed: if (root.configMissing) root.adoptConfig("{}\n")
  }
  function adoptConfig(text) {
    configFile.setText(text)
    configMissing = false
    readConfig(text)
    Qt.callLater(function() { configFile.reload() })
  }

  // ------------------------------------------------------------ world layout

  property var world: ({ width: 1920, height: 1080 })
  property var screenGeo: ({})
  property var zones: []
  property var attractors: []
  property var bodies: []
  property int layoutVersion: 0
  property var sprites: ({})

  // The screens Cosmos draws on: cfg.monitors by name, or all of them. A
  // list that matches no connected screen falls back to all.
  readonly property var usedScreens: {
    var all = Quickshell.screens, want = Array.isArray(cfg.monitors) ? cfg.monitors : []
    if (!want.length) return all
    var out = []
    for (var i = 0; i < all.length; i++) if (want.indexOf(all[i].name) >= 0) out.push(all[i])
    return out.length ? out : all
  }
  onUsedScreensChanged: rebuild()

  function zoneCenter(kind) {
    for (var i = 0; i < zones.length; i++) if (zones[i].kind === kind) return zones[i]
    return null
  }

  function rebuild() {
    var list = []
    for (var i = 0; i < usedScreens.length; i++) list.push(usedScreens[i])
    list.sort(function(a, b) { return a.x - b.x || a.y - b.y })
    if (list.length === 0) return

    var gap = cfg.bezelGap
    var offset = 0, height = 0, geo = ({}), zs = []
    var plan = Zones.plan(list.map(function(sc) { return { name: sc.name } }),
      { zones: cfg.zones, show: cfg.show, hero: cfg.hero })
    // Every place on every screen: the screen's main one at full size, and
    // any companions, scaled down.
    var places = []
    for (var j = 0; j < list.length; j++) {
      var s = list[j]
      var lift = Number((cfg.verticalOffsets || {})[s.name]) || 0
      geo[s.name] = { x: offset, y: lift, w: s.width, h: s.height }
      var kind = plan[j].kind
      zs.push({ kind: kind, name: s.name, x: offset + s.width / 2, w: s.width, h: s.height, y0: lift })
      if (kind !== "void") places.push({ kind: kind, x: offset + s.width * plan[j].fx, fy: plan[j].fy, scale: 1 })
      for (var q = 0; q < plan[j].companions.length; q++) {
        var cp = plan[j].companions[q]
        places.push({ kind: cp.kind, x: offset + s.width * cp.fx, fy: cp.fy, scale: cp.scale })
      }
      offset += s.width + gap
      height = Math.max(height, s.height)
    }
    world = { width: offset, height: height }
    screenGeo = geo
    zones = zs

    var at = []
    var homeLay = Looks.HOME_LAYOUT[look.home] || Looks.HOME_LAYOUT.island
    var base = {
      planet: { gm: 353000, soft: 30, radius: 250 },
      castaway: { gm: 45000, soft: 60, radius: homeLay.radius || 175, solidDy: homeLay.solidDy || 0 },
      station: { gm: 60000, soft: 50, radius: StationLife.layout(look.station).radius }
    }
    for (var w = 0; w < places.length; w++) {
      var pl = places[w], b = base[pl.kind], k = pl.scale
      at.push({ kind: pl.kind, x: pl.x, y: height * pl.fy, gm: b.gm * k * k, soft: b.soft * k, radius: b.radius * k,
        solidDy: (b.solidDy || 0) * k, scale: k })
    }
    // Places that moved (a monitor came or went, another hero) slide from
    // where they were to their new spot instead of jumping (SkyView).
    // Each kind of place shows once, as a main place or a companion.
    var from = ({})
    for (var o = 0; o < attractors.length; o++) {
      var old = attractors[o]
      for (var nw = 0; nw < at.length; nw++) {
        var now = at[nw]
        if (now.kind === old.kind && (now.x !== old.x || now.y !== old.y || now.scale !== old.scale))
          from[old.kind] = { x: old.x, y: old.y, scale: old.scale || 1 }
      }
    }
    // The places take a moment to load on their new screens; they hold where
    // they were until then and slide after. A second rebuild right behind
    // the first (screens and config both changed) finds nothing moved and
    // leaves the slide running.
    if (Object.keys(from).length) {
      morphFrom = from
      morphStart = t + 0.5
    }
    attractors = at

    buildSprites()
    spawn()
    nextComet = randRange(cfg.cometEvery)
    pickScene()
    episode = ""
    episodeState = null
    story = null
    pendingEvent = null
    nextEpisode = t + Math.min(60, randRange(episodeRange()))
    fleetCtx = Fleet.layout(world, attractors, fleetRoster, zones)
    fleetCtx.moons = moonMap
    layoutVersion++
  }

  // What everything looks like (config `look`, checked by looks.js). The
  // sprites are rebuilt when it changes, so the Studio's edits show live.
  readonly property var look: Looks.normalize(cfg.look)
  readonly property var agentColors: {
    var out = ({})
    for (var a in Fleet.COLORS) out[a] = look.ships[a] || Fleet.COLORS[a]
    var extra = fleetRoster.agents
    for (var i = 0; i < extra.length; i++) if (!out[extra[i]]) out[extra[i]] = Fleet.colorFor(extra[i])
    return out
  }

  // One ship sprite per agent: the core four from their kinds, the others
  // omarchy.agents knows from fleet.js' shipKind and colorFor.
  function shipSprites(shipColor) {
    var out = ({})
    var list = fleetRoster.agents
    for (var i = 0; i < list.length; i++) out[list[i]] = Sprites.ship(Fleet.shipKind(list[i], look.shipKinds), shipColor(list[i]))
    return out
  }
  // Every agent's ship at each wear level (0 new .. 3 wrecked, fleet.js wear).
  function wornShips(shipColor) {
    var out = ({})
    var list = fleetRoster.agents
    for (var i = 0; i < list.length; i++) {
      var kind = Fleet.shipKind(list[i], look.shipKinds), c = shipColor(list[i])
      out[list[i]] = [0, 1, 2, 3].map(function(w) { return Sprites.ship(kind, c, w) })
    }
    return out
  }
  function rosterOpts() { return { hidden: cfg.hiddenAgents, maxPads: cfg.maxHangars } }
  // The crew changed (new agents, or the Studio's choices): new pads and ships.
  function refreshRoster() {
    var crew = Fleet.roster(fleetData, rosterOpts())
    if (crew.key === fleetRoster.key) return
    fleetRoster = crew
    fleetCtx = null
    if (sprites.planet) {
      var color = function(a) { return look.ships[a] || Fleet.colorFor(a) }
      var sp = Object.assign({}, sprites)
      sp.ships = shipSprites(color)
      sp.shipWear = wornShips(color)
      sprites = sp
    }
    if (world && attractors.length) { fleetCtx = Fleet.layout(world, attractors, fleetRoster, zones); fleetCtx.moons = moonMap }
    fleetVersion++
  }
  onCfgChanged: { refreshRoster(); syncCaps() }
  property string spritesKey: ""
  onLookChanged: buildSprites()

  function buildSprites() {
    var key = JSON.stringify(look)
    if (sprites.planet && key === spritesKey) return
    var pal = Looks.palettes(look)
    // From look itself: agentColors may not have caught up yet in onLookChanged.
    var shipColor = function(a) { return look.ships[a] || Fleet.colorFor(a) }
    var lay = Looks.HOME_LAYOUT[look.home] || Looks.HOME_LAYOUT.island
    var sp = ({
      planet: newPlanet(planetLight, quietPlanet()),
      home: Sprites.home(look.home, 4),
      decoLeft: Sprites.decor(lay.left),
      decoRight: Sprites.decor(lay.right),
      astronaut: Sprites.astronaut(pal.astronaut),
      astronautWave: Sprites.astronautWave(pal.astronaut),
      cat: Sprites.cat(pal.cat),
      catSit: Sprites.catSit(pal.cat),
      fish: Sprites.fish(),
      satellite: Sprites.satellite(),
      shuttle: Sprites.shuttle(pal.shuttle),
      wheel: Sprites.wheel(40),
      habitat: Sprites.habitat(44, 16),
      // The chosen station model and the machine planet's orbit (orbital.js).
      stationBody: look.station === "torus" ? Sprites.stationTorus(70) : look.station === "spire" ? Sprites.stationSpire()
        : look.station === "citadel" ? Sprites.stationCitadel() : null,
      stationSpindle: look.station === "torus" ? Sprites.stationSpindle(210) : null,
      orbit: look.planet.style !== "tech" ? null : ({
        wheel: Sprites.orbStation("wheel"), cross: Sprites.orbStation("cross"),
        mothership: [Sprites.mothership(3, "#ffd65a"), Sprites.mothership(10, "#ff9447"), Sprites.mothership(17, "#ffd65a")],
        junk: [Sprites.junk(0), Sprites.junk(1), Sprites.junk(2), Sprites.junk(3), Sprites.junk(4)],
        chunk: [0, 1, 2].map(function(i) {
          return Sprites.crustChunk(i, look.planet.colors[2], look.planet.colors[0], look.planet.colors[4])
        }),
        climber: Sprites.climber(), turret: Sprites.turret()
      }),
      fire: [Sprites.fire(0), Sprites.fire(1), Sprites.fire(2)],
      moon: [Sprites.moon(2, 7, "#b9c3d9"), Sprites.moon(5, 5, "#d9a7b9"), Sprites.moon(9, 6, "#9fd9c4"),
             Sprites.moon(13, 6, "#e0c48f"), Sprites.moon(17, 5, "#a9b8ff"), Sprites.moon(21, 7, "#f0a8a0"),
             Sprites.moon(25, 5, "#c9d98f"), Sprites.moon(29, 6, "#d8b4f0")],
      rock: [Sprites.rock(3, 9), Sprites.rock(7, 6), Sprites.rock(11, 4), Sprites.rock(19, 7)],
      ships: shipSprites(shipColor),
      shipWear: wornShips(shipColor),
      crate: Sprites.crate(),
      sun: [Sprites.sun(22, 0), Sprites.sun(22, 1)],
      rocket: Sprites.rocket(),
      dog: Sprites.dog(pal.dog),
      dogWag: Sprites.dogWag(pal.dog),
      catBlink: Sprites.catBlink(pal.cat),
      catSwish: Sprites.catSwish(pal.cat),
      ep: Episodes.buildArt(Sprites, pal),
      moonNow: null
    })
    spritesKey = key
    moonDay = ""
    sprites = sp
  }

  // ------------------------------------------------------------ simulation

  property var rand: Physics.rng(1987)
  property real t: 0
  property int frame: 0
  property real accum: 0
  property real nextComet: 30

  // Where places were before the last rebuild ({ kind: { x, y, scale } }),
  // and when it happened: SkyView slides them over morphSeconds.
  property var morphFrom: ({})
  property real morphStart: -100
  readonly property real morphSeconds: 1.8
  function morphFor(kind, to) {
    var f = morphFrom[kind]
    var u = (t - morphStart) / morphSeconds
    if (!f || !to || u >= 1) return null
    u = Math.max(0, u)
    var e = 1 - Math.pow(1 - u, 3)
    var k = to.scale || 1
    return { dx: (f.x - to.x) * (1 - e), dy: (f.y - to.y) * (1 - e), s: (f.scale + (k - f.scale) * e) / k }
  }

  // The planet turns: the surface comes round one column at a time
  // (sprites.js planetRig/planetFrame), a full turn every spinMinutes.
  property var planetRig: null
  property real planetSpin: 0
  property int spinShift: 0
  function newPlanet(light, quiet) {
    planetRig = Sprites.planetRig(80, cfg.planetMachine ? Machine.planetSpec(look.planet, machine) : look.planet, light, quiet)
    return Sprites.planetFrame(planetRig, planetSpin)
  }
  function turnPlanet(dt) {
    // With project cities on it the planet is a map: it holds still so
    // every city stays over the same ground.
    if (!cfg.planetSpin || !planetRig || quietPlanet()) return
    var minutes = Math.max(2, Number(cfg.spinMinutes) || 40) / (cfg.planetMachine ? Machine.spin(cpu) : 1)
      / Looks.pace(look.planet.mood)
    // Leftwards to rightwards, like the sun's path across the panorama.
    planetSpin -= dt * Math.PI * 2 / (minutes * 60)
    var shift = Math.round(planetSpin * 80)
    if (shift === spinShift) return
    spinShift = shift
    var sp = Object.assign({}, sprites)
    sp.planet = Sprites.planetFrame(planetRig, planetSpin)
    sprites = sp
  }

  // A rare big moment on the planet, its kind set by the planet's style
  // (planetfx.js): { kind, at, length, lon, lat }. Other places react to it.
  property var planetEvent: null
  property real nextPlanetEvent: 150
  function startPlanetEvent(kind) {
    if (!look || !look.planet) return ""
    kind = kind || PlanetFx.eventFor(look.planet.style)
    // Somewhere on the side facing us, away from the poles.
    planetEvent = { kind: kind, at: t, length: PlanetFx.eventLength(kind),
                    lon: planetSpin + (rand() - 0.5) * 1.4, lat: (rand() - 0.5) * 1.1 }
    nextPlanetEvent = t + randRange(cfg.planetEventEvery || [180, 420]) * (cfg.planetMachine ? Machine.eventWait(cpu) : 1)
      / Looks.pace(look.planet.mood)
    fireEvent("planetEvent", { kind: kind })
    return kind
  }
  function stepPlanetEvent() {
    if (planetEvent && t - planetEvent.at > planetEvent.length) planetEvent = null
    if (!planetEvent && cfg.planetEvents && cfg.planetFx && t >= nextPlanetEvent) startPlanetEvent("")
  }
  property bool running: false

  function randRange(pair) {
    return pair[0] + rand() * (pair[1] - pair[0])
  }

  function spawn() {
    rand = Physics.rng(Number(cfg.seed) || 1987)
    var list = []
    var id = 0
    var planet = null
    for (var i = 0; i < attractors.length; i++) if (attractors[i].kind === "planet") planet = attractors[i]
    var n
    for (n = 0; n < cfg.rocks * 2; n++)
      list.push(Physics.driftBody(id++, "rock", world, rand, { r: 12 + (n % 4) * 3, active: n < cfg.rocks }))
    for (n = 0; n < cfg.cats; n++)
      list.push(Physics.driftBody(id++, "cat", world, rand, { r: 20, va: (rand() - 0.5) * 30, kick: 0.12 }))
    for (n = 0; n < cfg.tourists; n++)
      list.push(Physics.driftBody(id++, "tourist", world, rand, { r: 22, kick: 0.1 }))
    for (n = 0; n < cfg.satellites; n++)
      list.push(Physics.driftBody(id++, "satellite", world, rand, { r: 22, va: (rand() - 0.5) * 10, kick: 0.04, maxSpeed: 45 }))
    if (cfg.comets) {
      for (n = 0; n < 2; n++)
        list.push({ id: id++, kind: "comet", active: false, g: 0, kick: 0, r: 4, a: 0, va: 0,
          maxSpeed: 1000, minSpeed: 0, x: 0, y: -999, vx: 0, vy: 0, trail: [] })
    }
    bodies = list
    moonKeys = ""
    syncMoons()
  }

  // ------------------------------------------------------------ project moons

  // Each Workbench project and Hub workspace is a moon around the planet;
  // Hub missions orbit the moon of their workspace. Names are untrusted text
  // and are only ever shown as plain text.
  property var projectNames: []
  property var workspaceNames: []
  property string moonKeys: ""
  property int moonVersion: 0

  function cleanName(value) {
    if (typeof value !== "string") return ""
    return value.replace(/[\u0000-\u001f\u007f]/g, "").trim().slice(0, 40)
  }

  function moonEntries() {
    if (!cfg.projectMoons) return []
    var max = Math.min(8, Number(cfg.maxMoons) || 8)
    var aliases = workspaceNames.map(cleanName).filter(function(a) { return !!a })
    // With the memory scene, projects orbit by importance with their own look.
    if (cfg.memoryScene && memoryData.projects.length) {
      var known = memoryData.projects.map(function(p) {
        return { id: p.id, name: cleanName(p.name), aliases: p.aliases, importance: p.importance,
                 form: p.form, gb: p.gb, language: p.language, status: p.status }
      })
      return Memory.memoryMoonPlan(known, aliases, max)
    }
    var projects = projectNames.map(function(p) { return { name: cleanName(p.name), id: p.id || "" } })
    return Memory.moonPlan(projects, aliases, max)
  }

  function syncMoons() {
    var planet = null
    for (var i = 0; i < attractors.length; i++) if (attractors[i].kind === "planet") planet = attractors[i]
    var entries = moonEntries()
    var keys = JSON.stringify(entries)
    if (keys === moonKeys && bodies.length) return
    moonKeys = keys
    var kept = ({}), list = [], maxId = 0
    for (var b = 0; b < bodies.length; b++) {
      maxId = Math.max(maxId, bodies[b].id)
      if (bodies[b].kind === "moon") kept[bodies[b].label || ("#" + bodies[b].variant)] = bodies[b]
      else list.push(bodies[b])
    }
    var moons = []
    if (planet) {
      if (entries.length === 0) entries = [{ name: "", kind: "decor" }, { name: "", kind: "decor" }]
      for (var k = 0; k < entries.length; k++) {
        var key = entries[k].name || ("#" + k)
        var radius = (350 + k * 22) * (planet.scale || 1)
        var body = kept[key]
        if (!body || Math.abs(body.orbitRadius - radius) > 1)
          body = Physics.orbitBody(++maxId, "moon", planet, radius, k * 2.4 + 0.4, false,
            { variant: k, r: 16, orbitRadius: radius })
        body.label = entries[k].name
        body.moonKind = entries[k].kind
        body.aliases = entries[k].keys || []
        // A project's own look (memory scene): moon or satellite, seeded and tinted.
        var look = entries[k].look
        body.form = look ? look.form : "moon"
        body.tint = look ? look.tint : ""
        body.art = look && look.form === "moon" ? Sprites.moon(look.seed, look.R, look.tint, planetLight) : null
        moons.push(body)
      }
    }
    bodies = moons.concat(list)
    var map = ({})
    for (var m = 0; m < moons.length; m++) {
      if (moons[m].label) map[moons[m].label] = moons[m]
      // The fleet looks moons up by Hub alias, the memory scene by folder.
      var keys = moons[m].aliases || []
      for (var a = 0; a < keys.length; a++) if (!map[keys[a]]) map[keys[a]] = moons[m]
    }
    if (fleetCtx) fleetCtx.moons = map
    moonMap = map
    moonVersion++
  }
  property var moonMap: ({})

  function advance(frameTime) {
    // timeScale slows the whole scene down (or speeds it up) for recording
    // demos frame by frame; 1 is real time.
    var dt = Math.min(Math.max(frameTime, 0), 0.05) * Math.max(0.02, Math.min(4, Number(cfg.timeScale) || 1))
    if (dt <= 0) return
    t += dt
    Physics.step(world, bodies, attractors, dt, rand)
    for (var tb = 0; tb < bodies.length; tb++) {
      var th = bodies[tb]
      if (th.baseMax !== undefined && th.maxSpeed > th.baseMax) th.maxSpeed = Math.max(th.baseMax, th.maxSpeed * (1 - 0.6 * dt))
    }

    if (cfg.comets) {
      nextComet -= dt
      if (nextComet <= 0) {
        for (var i = 0; i < bodies.length; i++) {
          if (bodies[i].kind === "comet" && !bodies[i].active) {
            Physics.launchComet(bodies[i], world, rand)
            break
          }
        }
        nextComet = randRange(cfg.cometEvery)
      }
    }

    turnPlanet(dt)
    stepPlanetEvent()

    if (t >= sceneEnd) pickScene()
    if (story) stepStory(dt)
    if (episode && t >= episodeEnd) {
      var ending = story ? Stories.stage(Stories.get(story.id), story.stage) : null
      episode = ""
      episodeState = null
      if (ending) endStory(ending.end || "")
      // While the screensaver shows, episodes follow one another (marathon).
      nextEpisode = t + (screensaver.active && cfg.marathon ? 4 : randRange(episodeRange()))
      // Something happened meanwhile: answer it now, if it is still fresh.
      var queued = pendingEvent
      pendingEvent = null
      if (queued && t - queued.at < 90) startEpisode(queued.id, queued.vars)
      // A story waiting for its turn goes next.
      if (storyReady()) nextEpisode = Math.min(nextEpisode, t + 6)
    } else if (!episode && cfg.episodes && t >= nextEpisode) {
      var ready = storyForTurn()
      if (!(ready && startStory(ready)) && !startEpisode("")) nextEpisode = t + 60
    }

    // Space weather eases toward the latest readings.
    var k = Math.min(1, dt * 0.5)
    cpu += (cpuTarget - cpu) * k
    ram += (ramTarget - ram) * k
    gpu += (gpuTarget - gpu) * k
    wheelAngle = (wheelAngle + dt * (4 + gpu * 40)) % 360
    rockClock += dt
    if (rockClock > 2) { rockClock = 0; syncRocks() }

    accum += dt
    if (accum >= 1 / cfg.fps - 0.002) {
      accum = 0
      if (episode) episodeState = storyFrame(Episodes.state(episode, episodeTime(), episodeCtx()))
      frame++
    }
  }

  // ------------------------------------------------------------ vignettes

  // Little scenes on the castaway asteroid, in the spirit of the old living
  // screensavers: each one plays for a while, then something else happens.
  readonly property var sceneNames: ["idle", "fish", "wave", "sleep", "cat", "fish", "stargaze"]
  property string scene: "idle"
  property real sceneStart: 0
  property real sceneEnd: 20
  property int caught: 0

  function pickScene() {
    var next = scene
    var guard = 0
    while (next === scene && guard++ < 10) next = sceneNames[Math.floor(rand() * sceneNames.length)]
    enterScene(next, randRange(cfg.sceneSeconds) + (next === "wave" ? 6 : 0))
  }

  function enterScene(next, seconds) {
    if (scene === "fish") caught = Math.min(6, caught + Math.floor((t - sceneStart) / 6))
    scene = next
    sceneStart = t
    sceneEnd = t + seconds
    if (next === "fish" && caught >= 6) caught = 0
    // Stargazing is better with a shooting star.
    if (next === "stargaze" && cfg.comets) nextComet = Math.min(nextComet, 2)
  }

  // ------------------------------------------------------------ episodes

  // Every few minutes a short story crosses the panorama. The stories are
  // data in episodes/*.js (see EPISODES.md); episodes.js turns the running
  // one into episodeState each frame and EpisodeView draws it. Some only
  // happen at night, on certain dates or under load (their `when`).
  property string episode: ""
  property real episodeStart: -1000
  property real episodeEnd: -1000
  property real nextEpisode: 60
  // What played lately (so it does not come back soon) and how often each
  // episode has played, kept across restarts in episodes.json.
  property var recentEpisodes: []
  property var episodePlays: ({})
  FileView {
    id: episodesFile
    path: root.configDir + "/episodes.json"
    printErrors: false
    onLoaded: {
      try {
        var d = JSON.parse(text())
        if (Array.isArray(d.recent)) root.recentEpisodes = d.recent.filter(function(id) { return typeof id === "string" }).slice(-Episodes.MEMORY)
        if (d.plays && typeof d.plays === "object") root.episodePlays = d.plays
      } catch (e) {}
    }
  }
  property var episodeState: null

  function episodeRange() {
    var r = cfg.episodeEvery
    var lo = Array.isArray(r) ? Number(r[0]) : NaN, hi = Array.isArray(r) ? Number(r[1]) : NaN
    lo = isFinite(lo) ? Math.max(20, lo) : 120
    hi = isFinite(hi) ? Math.max(lo, hi) : Math.max(lo, 300)
    return [lo, hi]
  }

  function episodeCtx() {
    var p = null, c = null, s = null
    for (var i = 0; i < attractors.length; i++) {
      // Episodes are drawn at full size: small companions (zones.js) don't host them.
      if (attractors[i].scale < 1) continue
      if (attractors[i].kind === "planet") p = attractors[i]
      if (attractors[i].kind === "castaway") c = attractors[i]
      if (attractors[i].kind === "station") s = attractors[i]
    }
    var sky = skyBody, sun = null, moon = null
    if (sky) {
      var pos = { x: sky.x * world.width, y: sky.y * world.height }
      if (sky.kind === "sun") sun = pos
      else moon = pos
    }
    var now = new Date()
    var vars = { time: Qt.formatTime(now, "HH:mm"), date: Qt.formatDate(now, "dd-MM") }
    for (var k in episodeVars) vars[k] = episodeVars[k]
    // Where "w0.5" lands (episodes.js coord): the castaway's screen, or the
    // screen nearest the middle, never the bezel between two screens.
    var mid = c ? c.x : world.width / 2
    if (!c) {
      var best = 1e9
      for (var z = 0; z < zones.length; z++)
        if (Math.abs(zones[z].x - world.width / 2) < best) { best = Math.abs(zones[z].x - world.width / 2); mid = zones[z].x }
    }
    return { W: world.width, H: world.height, mid: mid, planet: p, castaway: c, station: s, sun: sun, moon: moon,
      bob: Math.round(Math.sin(t * 0.5) * 3) * 2, vars: vars }
  }

  // What episodes may depend on: time of day, date, load, agents at work.
  function episodeNow() {
    var d = new Date()
    var minutes = Day.minutesOf(d)
    var busy = false
    for (var a in ships) if (ships[a] && ships[a].mode === "mission") busy = true
    return {
      hour: minutes / 60,
      night: minutes < Day.parseClock(cfg.sunrise, 395) || minutes >= Day.parseClock(cfg.sunset, 1240),
      month: d.getMonth() + 1,
      date: Qt.formatDate(d, "MM-dd"),
      weekday: d.getDay(),
      cpu: cpu,
      ram: ram,
      gpu: gpu,
      busy: busy,
      scene: scene,
      home: look.home,
      special: specialToday(d)
    }
  }

  // name "" picks one at random. Returns false when it cannot play here.
  // vars are what a triggering event passed on ($agentName, $agentColor...).
  function startEpisode(name, vars, fromStory) {
    if (!fromStory && story) story = null
    episodeVars = vars || ({})
    var ctx = episodeCtx()
    if (!name) name = Episodes.pick(rand, recentEpisodes, ctx, episodeNow())
    if (!name || !Episodes.available(name, ctx)) return false
    var len = Episodes.length(name)
    episode = name
    episodeStart = t
    episodeEnd = t + len
    var recent = recentEpisodes.slice(1 - Episodes.MEMORY)
    recent.push(name)
    recentEpisodes = recent
    var plays = Object.assign({}, episodePlays)
    plays[name] = (Number(plays[name]) || 0) + 1
    episodePlays = plays
    episodesFile.setText(JSON.stringify({ recent: recentEpisodes, plays: episodePlays }) + "\n")
    var ep = Episodes.get(name)
    if (ep.island && ep.island.scene && ctx.castaway) enterScene(ep.island.scene, len + 4)
    episodeState = Episodes.state(name, 0, ctx)
    return true
  }

  // Special dates: the ones in config (specialDates: { birthday: "05-14" })
  // plus Omarchy's anniversary, from when this system was installed.
  property real installedAt: 0
  Process {
    command: ["stat", "-c", "%W", "/etc/machine-id"]
    running: true
    stdout: StdioCollector { onStreamFinished: { var v = Number(String(text).trim()); if (v > 0) root.installedAt = v * 1000 } }
  }

  function specialToday(d) {
    var md = Qt.formatDate(d, "MM-dd"), out = []
    var list = cfg.specialDates || {}
    for (var name in list) if (String(list[name]) === md) out.push(name)
    if (installedAt > 0) {
      var since = new Date(installedAt)
      if (Qt.formatDate(since, "MM-dd") === md && d.getFullYear() > since.getFullYear()) out.push("omarchy")
    }
    return out
  }

  // Something happened (see Episodes.EVENTS): play the episode that answers
  // it, or queue it behind the one playing. Each event has a cooldown so a
  // busy afternoon does not turn into nonstop confetti. force skips it.
  property var episodeVars: ({})
  property var pendingEvent: null
  property var eventLast: ({})

  function fireEvent(name, vars, force) {
    if (!cfg.enabled || !cfg.episodes || (!cfg.eventEpisodes && !force)) return ""
    var last = eventLast[name]
    var cooldown = Episodes.COOLDOWNS[name] || 60
    if (!force && last !== undefined && t - last < cooldown) return ""
    var id = Episodes.forEvent(rand, name, episodeCtx(), episodeNow(), recentEpisodes)
    if (!id) return ""
    var stamps = eventLast
    stamps[name] = t
    eventLast = stamps
    if (episode) {
      if (Episodes.NO_QUEUE.indexOf(name) >= 0) return ""
      pendingEvent = { id: id, vars: vars || ({}), at: t }
    } else startEpisode(id, vars)
    return id
  }

  // A click on the dog, the cat or the astronaut: one of its episodes, now.
  // Clicks during another episode do nothing (the tooltip says so).
  function clickCharacter(who) {
    if (storyChoose(who)) return "story"
    if (episode || !cfg.episodes) return ""
    countForStories(who)
    var name = { dog: "clickDog", cat: "clickCat", astronaut: "clickAstronaut" }[who]
    return name ? fireEvent(name, ({}), true) : ""
  }

  // ------------------------------------------------------------ stories

  // Stories (stories.js) chain episodes into chapters that wait for you: a
  // click on what glows, dragging the dog away from a black hole, choosing
  // who helps. `story` is the one running: { id, stage, wait, waiting,
  // waitStart, pos, held }. What unlocks them, and the endings found, are
  // kept in ~/.config/cosmos/stories.json.
  property var story: null
  property var storyProgress: Stories.progress(null)
  // The ending just found, shown for a moment: { story, ending, found, total, at }.
  property var storyBanner: null
  readonly property bool storyMashing: { frame; return storyAction() === "mash" }

  FileView {
    id: storiesFile
    path: root.configDir + "/stories.json"
    printErrors: false
    onLoaded: { try { root.storyProgress = Stories.progress(JSON.parse(text())) } catch (e) {} }
  }
  function saveStories() { storiesFile.setText(JSON.stringify(storyProgress, null, 2) + "\n") }

  // Where a story can play now: its zone has to be the big place on some screen.
  function storyZones() {
    if (!cfg.enabled || !cfg.episodes || cfg.stories === false) return ({})
    var c = episodeCtx()
    return { island: !!c.castaway, station: !!c.station, planet: !!c.planet }
  }

  // A story unlocked by clicks, waiting for its turn.
  function storyReady() {
    return !story ? Stories.nextReady(storyProgress, Date.now(), storyZones()) : ""
  }

  // When the next episode is due: a story unlocked by clicks, or now and
  // then one that comes by chance.
  function storyForTurn() {
    return storyReady() || Stories.byChance(storyProgress, Date.now(), storyZones(), rand(), rand())
  }

  function countForStories(who) {
    storyProgress = Stories.bump(storyProgress, who)
    saveStories()
  }

  // force: from the IPC command, ignoring what unlocks it.
  function startStory(id, force) {
    var s = Stories.get(id)
    if (!s || !storyZones()[s.zone || "island"]) return false
    if (!force && !Stories.ready(s, storyProgress, Date.now())) return false
    story = { id: id, stage: "", wait: null, waiting: false, waitStart: 0, pos: null, held: false, presses: 0, kick: -9 }
    if (!playStage(s.start)) { story = null; return false }
    storyProgress = Stories.begin(storyProgress, id, Date.now())
    saveStories()
    return true
  }

  function playStage(name) {
    var s = Stories.get(story.id), st = Stories.stage(s, name)
    if (!st) return false
    var keep = story
    heldRock = heldRock && heldRock.story ? null : heldRock
    if (!startEpisode(st.episode, ({}), true)) return false
    story = { id: keep.id, stage: name, wait: st.wait || null, waiting: false, waitStart: 0, pos: null, held: false,
              presses: 0, kick: -9 }
    // A chapter that waits plays until you act (or its time runs out).
    if (st.wait) episodeEnd = t + 1e9
    return true
  }

  function resolveStory(outcome) {
    if (!story) return
    var next = Stories.after(Stories.get(story.id), story.stage, outcome)
    if (!next || !playStage(next)) { story = null; episode = ""; episodeState = null }
  }

  function endStory(ending) {
    var id = story ? story.id : ""
    story = null
    if (!id || !ending) return
    var s = Stories.get(id)
    var had = (storyProgress.endings[id] || []).indexOf(ending) >= 0
    storyProgress = Stories.finish(storyProgress, id, ending)
    saveStories()
    storyBanner = { story: id, ending: ending, fresh: !had, found: (storyProgress.endings[id] || []).length,
                    total: s.endings.length, at: t }
  }

  // The episode time to draw: while waiting, the chapter's loop.
  function episodeTime() {
    return story && story.waiting ? Stories.loopTime(story.wait, t - story.waitStart) : t - episodeStart
  }

  function actorPos(st, id) {
    if (!st) return null
    for (var i = 0; i < st.actors.length; i++) if (st.actors[i].id === id) return st.actors[i]
    return null
  }

  // While you drag (or the hole pulls), the dragged actor and what it
  // carries are drawn where the story says, not where the episode put them.
  function storyFrame(st) {
    if (st && story && story.waiting && story.wait.mash) return mashFrame(st)
    if (!st || !story || !story.waiting || !story.pos || !story.wait.drag) return st
    var a = actorPos(st, story.wait.drag)
    if (!a) return st
    var dx = story.pos.x - a.x, dy = story.pos.y - a.y
    var carry = [story.wait.drag].concat(story.wait.carry || [])
    for (var i = 0; i < st.actors.length; i++)
      if (carry.indexOf(st.actors[i].id) >= 0) { st.actors[i].x += dx; st.actors[i].y += dy }
    return st
  }

  // Pressing again and again: the target jumps a little with each press,
  // and `move` carries an actor along as the presses add up.
  function mashFrame(st) {
    var m = story.wait.mash, k = Math.max(0, 1 - (t - story.kick) / 0.18)
    var u = Math.min(1, story.presses / m.count)
    for (var i = 0; i < st.actors.length; i++) {
      var a = st.actors[i]
      if (a.id === m.target) a.scale *= 1 + 0.18 * k
      if (m.move && (a.id === m.move.actor || (m.move.carry || []).indexOf(a.id) >= 0)) {
        a.x += (m.move.x || 0) * u
        a.y += (m.move.y || 0) * u
      }
    }
    return st
  }

  function storyMash() {
    if (storyAction() !== "mash") return false
    story.presses++
    story.kick = t
    if (story.presses >= story.wait.mash.count) resolveStory("ok")
    return true
  }

  // Where a drag wait wants things dropped: an actor, or a spot around the
  // chapter's anchor.
  function dropZone(w) {
    var z = w.drop
    if (z.on) {
      var a = actorPos(episodeState, z.on)
      return a ? { x: a.x + (z.x || 0), y: a.y + (z.y || 0), r: z.r || 120 } : null
    }
    var c = Episodes.anchor(Episodes.get(episode), episodeCtx())
    return { x: c.x + (z.x || 0), y: c.y + (z.y || 0), r: z.r || 120 }
  }

  function stepStory(dt) {
    if (!episode) return
    // Everyone stays up for the story (no nap in the middle of it).
    if (scene !== "idle") enterScene("idle", 20)
    else sceneEnd = Math.max(sceneEnd, t + 5)
    var w = story.wait
    if (!w) return
    if (!story.waiting) {
      if (t - episodeStart < w.at) return
      story.waiting = true
      story.waitStart = t
      if (w.drag) {
        var a = actorPos(Episodes.state(episode, w.at, episodeCtx()), w.drag)
        story.pos = a ? { x: a.x, y: a.y } : null
      }
      return
    }
    var since = t - story.waitStart
    if (w.drag && w.pull && story.pos && !story.held) {
      var to = actorPos(episodeState, w.pull.to)
      if (to) {
        var p = Stories.pull(story.pos, to, w, since, dt)
        story.pos = { x: p.x, y: p.y }
        if (p.caught) { resolveStory("timeout"); return }
      }
    }
    if (!story.held && since >= w.within) resolveStory("timeout")
  }

  function storyAction() { return story && story.waiting ? Stories.action(story.wait) : "" }

  function storyClick(id) {
    var act = storyAction()
    if (act === "click" && story.wait.click === id) resolveStory("ok")
    else if (act === "mash" && story.wait.mash.target === id) storyMash()
    else if (act === "choose" && story.wait.choose.indexOf(id) >= 0) resolveStory(id)
  }

  // A character clicked while the story asks who helps.
  function storyChoose(who) {
    if (storyAction() !== "choose" || story.wait.choose.indexOf(who) < 0) return false
    resolveStory(who)
    return true
  }

  function storyGrab(wx, wy) {
    if (storyAction() !== "drag" || !story.pos) return false
    story.held = true
    heldRock = { id: "story", story: true, dx: story.pos.x - wx, dy: story.pos.y - wy, samples: [] }
    return true
  }

  function storyDrag(wx, wy) {
    if (!story || !story.held) return
    story.pos = { x: wx + heldRock.dx, y: wy + heldRock.dy }
  }

  function storyRelease() {
    heldRock = null
    if (!story || !story.held) return
    story.held = false
    var z = dropZone(story.wait)
    if (z && Stories.dropped(story.pos, { drop: { r: z.r } }, z)) resolveStory("ok")
  }

  // Where an island character stands (as HitLayer boxes them).
  function characterSpot(who) {
    var home = episodeCtx().castaway
    if (!home) return null
    var ground = home.y - 40 + Math.round(Math.sin(t * 0.5) * 3) * 2
    var dx = who === "dog" ? -78 : who === "cat" ? 66 : -18
    var dy = who === "astronaut" ? (scene === "sleep" ? -10 : -28) : -17
    return { x: home.x + dx, y: ground + dy + Looks.ground(look.home, 192 + dx).dy }
  }

  // What the waiting chapter shows: rings on what to click or drag, the
  // drop zone, and the hint with the time left. World coordinates.
  function storyCue() {
    if (!story || !story.waiting || !episodeState) return null
    var w = story.wait, out = { hint: w.hint, left: story.held ? 1 : Math.max(0, 1 - (t - story.waitStart) / w.within),
      action: Stories.action(w), targets: [], drop: null }
    if (w.mash) {
      var m = actorPos(episodeState, w.mash.target)
      if (m) out.targets.push({ kind: "click", id: w.mash.target, x: m.x, y: m.y, r: 60 * (m.scale || 1) })
      out.progress = Math.min(1, story.presses / w.mash.count)
    }
    if (w.click) {
      var c = actorPos(episodeState, w.click)
      if (c) out.targets.push({ kind: "click", id: w.click, x: c.x, y: c.y, r: 70 * (c.scale || 1) })
    }
    if (w.drag && story.pos) {
      out.targets.push({ kind: "drag", id: w.drag, x: story.pos.x, y: story.pos.y, r: 46, held: story.held })
      out.drop = dropZone(w)
    }
    // A choice is an island character (its own click box) or an actor of
    // the chapter (clicked like any story target).
    if (w.choose) w.choose.forEach(function(who) {
      if (Stories.CHARACTERS.indexOf(who) >= 0) {
        var p = characterSpot(who)
        if (p) out.targets.push({ kind: "choose", id: who, x: p.x, y: p.y, r: 38 })
      } else {
        var a = actorPos(episodeState, who)
        if (a) out.targets.push({ kind: "click", id: who, x: a.x, y: a.y, r: 46 })
      }
    })
    return out
  }

  // Demo values for `omarchy-shell lnavarrocarter.cosmos event <name>`.
  function demoEvent(name) {
    return fireEvent(name, { agent: "claude", agentName: Fleet.LABELS.claude || "Claude",
      agentColor: agentColors.claude || "#ffd65a" }, true)
  }

  // You stepped away / came back (idle inhibitors such as video keep it quiet).
  property real idleSince: 0
  IdleMonitor {
    enabled: root.cfg.enabled && root.cfg.episodes && root.cfg.eventEpisodes
    timeout: Math.max(30, Number(root.cfg.idleSeconds) || 120)
    respectInhibitors: true
    onIsIdleChanged: {
      if (isIdle) { root.idleSince = Date.now(); root.fireEvent("idle") }
      else if (root.idleSince > 0 && Date.now() - root.idleSince > 60000) root.fireEvent("back")
    }
  }

  // ------------------------------------------------------------ throwing rocks

  // Drag a drifting rock with the mouse and let go to throw it: while held it
  // follows the pointer (physics skips it); on release it keeps the pointer's
  // recent velocity, so inertia and gravity take it from there.
  property var heldRock: null

  function rockById(id) {
    for (var i = 0; i < bodies.length; i++) if (bodies[i].id === id) return bodies[i]
    return null
  }

  function grabRock(id, wx, wy) {
    if (id === "story") return storyGrab(wx, wy)
    var b = rockById(id)
    if (!b || b.kind !== "rock" || !cfg.throwRocks) return false
    if (b.baseMax === undefined) b.baseMax = b.maxSpeed
    b.held = true
    b.vx = 0; b.vy = 0
    heldRock = { id: id, samples: [{ x: wx, y: wy, at: Date.now() }], dx: b.x - wx, dy: b.y - wy }
    return true
  }

  function dragRock(wx, wy) {
    if (!heldRock) return
    if (heldRock.story) { storyDrag(wx, wy); return }
    var b = rockById(heldRock.id)
    if (!b) return
    b.x = Physics.wrap(wx + heldRock.dx, world.width)
    b.y = Math.max(-100, Math.min(world.height + 100, wy + heldRock.dy))
    var list = heldRock.samples.concat([{ x: wx, y: wy, at: Date.now() }])
    heldRock.samples = list.slice(-6)
  }

  function throwRock() {
    if (!heldRock) return
    if (heldRock.story) { storyRelease(); return }
    var b = rockById(heldRock.id), list = heldRock.samples
    heldRock = null
    if (!b) return
    b.held = false
    var a = list[0], z = list[list.length - 1], dt = Math.max(0.016, (z.at - a.at) / 1000)
    var vx = Physics.wrapDelta(z.x - a.x, world.width) / dt, vy = (z.y - a.y) / dt
    var sp = Math.sqrt(vx * vx + vy * vy), max = 900
    if (sp > max) { vx *= max / sp; vy *= max / sp }
    b.vx = vx; b.vy = vy
    b.va = (Math.random() - 0.5) * 200
    // Thrown rocks may fly faster than drifting ones, then slow back down.
    b.maxSpeed = Math.max(b.baseMax, Math.min(max, sp))
  }

  // Whether an episode has taken the dog, cat or astronaut off the island.
  function islandHidden(who) {
    return !!episodeState && !!episodeState.hide && !!episodeState.hide[who]
  }

  // ------------------------------------------------------------ weather

  // system_probe.py: CPU stirs storms on the planet, RAM thickens the
  // asteroid field, GPU spins and lights the station. With projectMoons it
  // also asks Workbench (local.workbench), if installed, for project names.
  property real cpuTarget: 0
  property real ramTarget: 0.3
  property real gpuTarget: 0
  property real cpu: 0
  property real ram: 0.3
  property real gpu: 0
  property real wheelAngle: 0
  property bool cpuHot: false
  property int weatherReadings: 0
  property real rockClock: 0
  property var weather: null
  // The computer's traits on the planet (machine.js), from the same reading.
  property var machine: Machine.traits({})
  readonly property int planetClouds: cfg.planetMachine && cfg.weather ? machine.ram.clouds : -1
  property string capsKey: ""
  // Redraw the planet when its caps move a step (or the setting flips).
  function syncCaps() {
    var key = cfg.planetMachine && machine.disk ? machine.disk.caps + (machine.disk.full ? "!" : "") : ""
    if (key === capsKey) return
    capsKey = key
    if (sprites.planet) {
      var sp = Object.assign({}, sprites)
      sp.planet = newPlanet(planetLight, quietPlanet())
      sprites = sp
    }
  }

  function pct(v) { v = Number(v); return isFinite(v) ? Math.max(0, Math.min(100, v)) / 100 : 0 }

  function applyWeather(text) {
    var d
    try { d = JSON.parse(String(text || "")) } catch (e) { return }
    if (!d || typeof d !== "object") return
    if (!cfg.weather) d = { projects: d.projects }
    cpuTarget = pct(d.cpu)
    // The first readings come while the shell itself is starting: skip them.
    weatherReadings++
    if (cpuTarget > 0.85 && !cpuHot && weatherReadings > 3) { cpuHot = true; fireEvent("cpuSpike") }
    else if (cpuTarget < 0.6) cpuHot = false
    ramTarget = pct(d.ram)
    var g = Array.isArray(d.gpus) && d.gpus.length ? d.gpus[0] : null
    gpuTarget = g ? pct(g.usage) : 0
    weather = { cpu: Math.round(cpuTarget * 100), ram: Math.round(ramTarget * 100), gpu: g ? Math.round(gpuTarget * 100) : -1 }
    machine = Machine.traits(d)
    syncCaps()
    var names = []
    if (Array.isArray(d.projects))
      for (var i = 0; i < d.projects.length && i < 12; i++)
        if (d.projects[i] && typeof d.projects[i].name === "string")
          names.push({ name: d.projects[i].name, id: typeof d.projects[i].id === "string" ? d.projects[i].id : "" })
    if (JSON.stringify(names) !== JSON.stringify(projectNames)) { projectNames = names; syncMoons() }
  }

  // More memory pressure, more rocks: between half and twice cfg.rocks.
  function syncRocks() {
    var want = Math.round(cfg.rocks * (0.5 + 1.5 * ram))
    var n = 0
    for (var i = 0; i < bodies.length; i++) {
      var b = bodies[i]
      if (b.kind !== "rock") continue
      var on = n++ < want
      if (on && !b.active) {
        // Drift in from above or below, off screen.
        b.y = rand() < 0.5 ? -50 : world.height + 50
        b.x = rand() * world.width
        b.vy = (b.y < 0 ? 1 : -1) * (10 + rand() * 20)
      }
      b.active = on
    }
  }

  Process {
    id: weatherProc
    command: ["python3", root.pluginPath("system_probe.py")].concat(root.cfg.projectMoons ? ["--projects"] : [])
    stdout: StdioCollector { onStreamFinished: root.applyWeather(text) }
  }

  Timer {
    interval: Math.max(5, Number(root.cfg.weatherSeconds) || 15) * 1000
    running: root.cfg.enabled && (root.cfg.weather || root.cfg.projectMoons) && root.layoutVersion > 0
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!weatherProc.running) weatherProc.running = true
  }

  // Where the memory scene looks for projects ("~" is the home folder).
  readonly property string projectsRoot: {
    var r = String(cfg.projectsRoot || "").trim()
    return r.charAt(0) === "~" ? Quickshell.env("HOME") + r.slice(1) : r
  }
  property var memoryData: Memory.snapshot(null)
  property var memoryFlights: []
  property var memorySeen: Object.create(null)
  property bool memoryReady: false

  // The scene comes from memory_probe.py: projects (cities and orbits), the
  // planet's population, the fleet's crew and trips of shared Markdown.
  // A change to the registry (a recall or publish) runs it at once.
  Process {
    id: memoryProc
    command: ["python3", root.pluginPath("memory_probe.py")]
      .concat(root.cfg.hub ? [] : ["--no-hub"])
      .concat(root.projectsRoot ? ["--projects-root", root.projectsRoot] : [])
    stdout: StdioCollector {
      onStreamFinished: root.applyMemory(text)
    }
  }

  Timer {
    id: memoryTimer
    interval: Math.max(5, Number(root.cfg.memorySeconds) || 15) * 1000
    running: root.cfg.enabled && root.cfg.memoryScene && root.layoutVersion > 0
    repeat: true
    triggeredOnStart: true
    onTriggered: root.runMemoryProbe()
    onRunningChanged: if (!running) root.clearMemory()
  }

  function runMemoryProbe() {
    if (cfg.memoryScene && !memoryProc.running) memoryProc.running = true
  }

  FileView {
    path: root.cfg.memoryScene ? root.configDir + "/memory.json" : ""
    watchChanges: root.cfg.memoryScene
    printErrors: false
    onFileChanged: { reload(); root.runMemoryProbe() }
  }

  function clearMemory() {
    memoryData = Memory.snapshot(null)
    memoryFlights = []
    memorySeen = Object.create(null)
    memoryReady = false
    syncMoons()  // back to the usual moons
  }

  function applyMemory(text) {
    if (!cfg.memoryScene) return
    var incoming
    try { incoming = Memory.snapshot(JSON.parse(text)) } catch (e) { return }
    var active = memoryFlights.filter(function(flight) { return t - flight.at < 6 })
    incoming.transfers.forEach(function(transfer) {
      if (memorySeen[transfer.id]) return
      memorySeen[transfer.id] = true
      if (memoryReady) active.push({ event: transfer, at: t })
    })
    memoryFlights = active.slice(-32)
    memoryData = incoming
    memoryReady = true
    relight(new Date())  // cities arriving or leaving turn the planet's own lights off or on
    syncMoons()  // returns early when the orbits did not change
  }

  // ------------------------------------------------------------ fleet

  // The agents as ships. A read-only probe reports Hub tasks and today's
  // token use; ships launch, orbit, wait and come home from that.
  property var fleetData: null
  property var fleetCtx: null
  // Who has a hangar (fleet.js roster): the core four plus omarchy.agents' others.
  property var fleetRoster: Fleet.roster(null)
  property var ships: ({})
  property var scoutList: []
  property real lastSeenPrompt: -1
  property int fleetVersion: 0

  function applyFleet(text) {
    var data
    try { data = JSON.parse(String(text || "")) } catch (e) { return }
    if (!data || typeof data !== "object" || !data.agents || !data.hub) return
    if (!Array.isArray(data.hub.tasks)) data.hub.tasks = []
    if (!Array.isArray(data.events)) data.events = []
    // Sessions on this computer fly as missions too (cfg.sessionMissions).
    if (!Array.isArray(data.sessions) || !cfg.sessionMissions) data.sessions = []
    if (!Array.isArray(data.projects) || !cfg.sessionMissions) data.projects = []
    fleetData = data
    refreshRoster()
    if (!fleetCtx) { fleetCtx = Fleet.layout(world, attractors, fleetRoster, zones); fleetCtx.moons = moonMap }
    // Moons for the Hub's workspaces and the projects your sessions work in.
    var ws = (Array.isArray(data.hub.workspaces) ? data.hub.workspaces : []).slice()
    for (var pj = 0; pj < data.projects.length; pj++)
      if (typeof data.projects[pj] === "string" && ws.indexOf(data.projects[pj]) < 0) ws.push(data.projects[pj])
    if (JSON.stringify(ws) !== JSON.stringify(workspaceNames)) { workspaceNames = ws; syncMoons() }
    var before = ships
    ships = Fleet.update(ships, data, fleetCtx, t, Number(cfg.interactiveSeconds) || 120)
    var evs = Episodes.fleetEvents(before, ships, Fleet.labels(fleetCtx), agentColors)
    for (var e = 0; e < evs.length; e++) fireEvent(evs[e].name, evs[e].vars)
    // Prompts already made before the scene started are not replayed.
    if (lastSeenPrompt < 0) lastSeenPrompt = Number(data.time) || 0
    var r = Fleet.scouts(scoutList, data.events, lastSeenPrompt, t, fleetRoster.agents)
    if (r.lastSeen > lastSeenPrompt && fleetVersion > 0) fireEvent("prompt")
    scoutList = r.list
    lastSeenPrompt = r.lastSeen
    fleetVersion++
  }

  Process {
    id: fleetProc
    command: ["python3", root.pluginPath("fleet_probe.py")].concat(root.cfg.hub ? [] : ["--no-hub"])
      .concat(root.cfg.fleetAll ? ["--all-agents"] : [])
      .concat(root.cfg.ollamaJournal ? ["--ollama", String(root.cfg.ollamaJournal)] : [])
    stdout: StdioCollector {
      onStreamFinished: root.applyFleet(text)
    }
  }

  Timer {
    interval: Math.max(5, Number(root.cfg.fleetSeconds) || 10) * 1000
    running: root.cfg.enabled && root.cfg.fleet && root.layoutVersion > 0
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!fleetProc.running) fleetProc.running = true
  }

  // ------------------------------------------------------------ clicks

  // Optional companions: Coordination (the agent Hub) and Workbench
  // (projects). Clicks open them only when they are installed.
  property bool hasCoordination: false
  property bool hasWorkbench: false
  readonly property string pluginsDir: Quickshell.env("HOME") + "/.config/omarchy/plugins/"
  Process {
    command: ["test", "-f", root.pluginsDir + "local.coordination/manifest.json"]
    running: true
    onExited: function(code) { root.hasCoordination = code === 0 }
  }
  Process {
    command: ["test", "-f", root.pluginsDir + "local.workbench/manifest.json"]
    running: true
    onExited: function(code) { root.hasWorkbench = code === 0 }
  }
  function canOpen(target) {
    return (target === "local.coordination" && hasCoordination) || (target === "local.workbench" && hasWorkbench)
  }

  // Only these panels can be opened from the scene (or an episode started).
  function openPanel(target) {
    if (target === "episode") { if (!episode && cfg.episodes) startEpisode(""); return }
    if (target.indexOf("story:") === 0) { storyClick(target.slice(6)); return }
    if (target === "click:dog" || target === "click:cat" || target === "click:astronaut") { clickCharacter(target.slice(6)); return }
    if (!canOpen(target)) return
    Quickshell.execDetached(["omarchy-shell", "-q", target, "open"])
  }

  // ------------------------------------------------------------ day cycle

  // Sun by day, moon by night across the panorama; a rocket every hour.
  property var skyBody: null
  property int clockVersion: 0
  // The hour's light on the planet (daycycle.js planetLight); null keeps the fixed light.
  property var planetLight: null
  property string lightKey: ""
  property string moonDay: ""
  property real rocketStart: -1000
  property string rocketLabel: ""

  function updateClock() {
    var now = new Date()
    var minutes = Day.minutesOf(now)
    skyBody = Day.skyBody(minutes, Day.parseClock(cfg.sunrise, 395), Day.parseClock(cfg.sunset, 1240))
    relight(now)
    var day = now.toDateString()
    if (day !== moonDay && sprites.planet) {
      moonDay = day
      var sp = sprites
      sp.moonNow = Sprites.moonPhase(20, Day.moonPhase(now))
      sprites = sp
    }
    clockVersion++
  }

  // With cities on it (the memory scene with projects), the planet draws no
  // city lights of its own: the lights at night are the projects'.
  function quietPlanet() {
    return !!cfg.memoryScene && !!memoryData && memoryData.projects.length > 0
  }

  // Day and night on the planet: light it from where the sun (or the moon) is
  // now. The planet and the project moons are redrawn only when the light has
  // moved enough (planetLight's key).
  function relight(now) {
    var p = null
    for (var i = 0; i < attractors.length; i++)
      if (attractors[i].kind === "planet" && (!p || (attractors[i].scale || 1) > (p.scale || 1))) p = attractors[i]
    var light = cfg.dayCycle && p && skyBody
      ? Day.planetLight(skyBody, p.x, p.y, world.width, world.height, Day.moonPhase(now)) : null
    var quiet = quietPlanet()
    var key = (light ? light.key : "") + (quiet ? ":quiet" : "")
    if (key === lightKey) return
    lightKey = key
    planetLight = light
    if (sprites.planet) {
      var sp = Object.assign({}, sprites)
      sp.planet = newPlanet(light, quiet)
      sprites = sp
    }
    moonKeys = ""
    syncMoons()
  }

  function launchRocket(label) {
    rocketLabel = label || Qt.formatTime(new Date(), "HH:mm")
    rocketStart = t
    fireEvent("hour", { time: rocketLabel })
  }

  Timer {
    interval: 20000
    repeat: true
    running: root.cfg.enabled && root.cfg.dayCycle && root.layoutVersion > 0
    triggeredOnStart: true
    onTriggered: root.updateClock()
  }

  // Fires on the hour: re-armed each time for the next o'clock.
  Timer {
    id: hourTimer
    repeat: false
    running: root.cfg.enabled && root.cfg.hourlyRocket && root.layoutVersion > 0
    onRunningChanged: if (running) interval = Day.msToNextHour(new Date()) + 300
    onTriggered: {
      root.launchRocket(Day.hourLabel(new Date()))
      interval = Day.msToNextHour(new Date()) + 300
      restart()
    }
  }

  // ------------------------------------------------------------ pausing

  function screenCovered(screen) {
    if (!cfg.pauseOnFullscreen || !screen) return false
    var m = Hyprland.monitorFor(screen)
    var ws = m ? m.activeWorkspace : null
    return !!(ws && ws.hasFullscreen)
  }

  readonly property bool everyScreenCovered: {
    var ss = usedScreens
    if (!ss || ss.length === 0) return false
    for (var i = 0; i < ss.length; i++) if (!screenCovered(ss[i])) return false
    return true
  }

  FrameAnimation {
    running: root.cfg.enabled && (!root.everyScreenCovered || screensaver.active) && root.layoutVersion > 0
    onTriggered: root.advance(frameTime)
  }

  Connections {
    target: Quickshell
    function onScreensChanged() { root.rebuild() }
  }

  // ------------------------------------------------------------ screensaver

  // Cosmos Studio, the settings window (Studio.qml).
  Studio { id: studio; sim: root }
  function toggleStudio() { studio.toggle() }
  function openStudio(tab) { if (tab) studio.tab = tab; studio.open() }
  function describePlanet(text) { studio.describePlanet(text) }

  Screensaver {
    id: screensaver
    sim: root
    onActiveChanged: if (active && root.cfg.marathon && !root.episode) root.nextEpisode = Math.min(root.nextEpisode, root.t + 3)
  }

  // ------------------------------------------------------------ surfaces

  Variants {
    model: root.usedScreens

    PanelWindow {
      id: panel
      required property var modelData

      screen: modelData
      visible: root.cfg.enabled && root.layoutVersion > 0 && !root.screenCovered(modelData)
      color: "#05060f"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      // Above Omarchy's own background layer, below every window, and
      // transparent to the pointer so desktop clicks still reach Omarchy.
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.namespace: "cosmos"
      // The keyboard stays with your windows, except while a story waits
      // for you to press SPACE again and again (a click on it takes it).
      WlrLayershell.keyboardFocus: root.storyMashing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
      // Click-through except over the ships, hangars, billboard, moons, island, cities and story cues.
      mask: Region {
        Region { item: sky.hitItem(0) }
        Region { item: sky.hitItem(1) }
        Region { item: sky.hitItem(2) }
        Region { item: sky.hitItem(3) }
        Region { item: sky.hitItem(4) }
        Region { item: sky.hitItem(5) }
        Region { item: sky.hitItem(6) }
        Region { item: sky.hitItem(7) }
        Region { item: sky.hitItem(8) }
        Region { item: sky.hitItem(9) }
        Region { item: sky.hitItem(10) }
        Region { item: sky.hitItem(11) }
        Region { item: sky.hitItem(12) }
        Region { item: sky.hitItem(13) }
        Region { item: sky.hitItem(14) }
        Region { item: sky.hitItem(15) }
        Region { item: sky.hitItem(16) }
        Region { item: sky.hitItem(17) }
        Region { item: sky.hitItem(18) }
        Region { item: sky.hitItem(19) }
        Region { item: sky.hitItem(20) }
        Region { item: sky.hitItem(21) }
        Region { item: sky.hitItem(22) }
        Region { item: sky.hitItem(23) }
        Region { item: sky.hitItem(24) }
        Region { item: sky.hitItem(25) }
        Region { item: sky.hitItem(26) }
        Region { item: sky.hitItem(27) }
        Region { item: sky.hitItem(28) }
        Region { item: sky.hitItem(29) }
        Region { item: sky.hitItem(30) }
        Region { item: sky.hitItem(31) }
        Region { item: sky.hitItem(32) }
        Region { item: sky.hitItem(33) }
        Region { item: sky.hitItem(34) }
        Region { item: sky.hitItem(35) }
        Region { item: sky.hitItem(36) }
        Region { item: sky.hitItem(37) }
        Region { item: sky.hitItem(38) }
        Region { item: sky.hitItem(39) }
        Region { item: sky.hitItem(40) }
        Region { item: sky.hitItem(41) }
        Region { item: sky.hitItem(42) }
        Region { item: sky.hitItem(43) }
        Region { item: sky.hitItem(44) }
        Region { item: sky.hitItem(45) }
        Region { item: sky.hitItem(46) }
        Region { item: sky.hitItem(47) }
        Region { item: sky.hitItem(48) }
        Region { item: sky.hitItem(49) }
        Region { item: sky.hitItem(50) }
        Region { item: sky.hitItem(51) }
        Region { item: sky.hitItem(52) }
        Region { item: sky.hitItem(53) }
        Region { item: sky.hitItem(54) }
      }

      readonly property var hyprMonitor: Hyprland.monitorFor(modelData)

      SkyView {
        id: sky
        anchors.fill: parent
        focus: true
        workspaceId: panel.hyprMonitor && panel.hyprMonitor.activeWorkspace ? panel.hyprMonitor.activeWorkspace.id : -1
        sim: root
        screenName: panel.modelData.name
      }
    }
  }
}
