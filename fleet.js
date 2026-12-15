.pragma library

// Agent fleet: one ship per agent, based at the station's hangars.
//
// Modes, driven by the fleet probe:
//   docked   idle on its hangar pad
//   warmup   a Hub task is queued: engines idle, pad light blinking
//   mission  a Hub task runs: fly to the planet and orbit while it works
//   waiting  a Hub task needs input: hover by the castaway with a beacon
//   inbound  the task ended: fly home with cargo (done) or smoke (failed)
//   patrol   the agent's CLI is in use (recent activity or a turn still
//            open): loop between station and castaway
// A mission lasts at least MIN_MISSION seconds, and a Hub task that started
// and finished between two probes still flies a short sortie, so quick
// tasks (local ones take a few seconds) are never invisible.
// Every prompt also launches a scout that streaks across all screens.

// The core four always have a hangar of their own. The other agents the
// omarchy.agents plugin knows (fleet_probe.py's roster) get one too while
// there are at most MAX_PADS hangars in all; past that they share one big
// hangar with a badge each, and their ships fly out of it when they work.
var AGENTS = ["claude", "codex", "copilot", "local"]
var COLORS = { claude: "#ff9447", codex: "#4fd1c5", copilot: "#a78bfa", local: "#ffd65a" }
var LABELS = { claude: "CLAUDE", codex: "CODEX", copilot: "COPILOT", local: "QWEN" }
var KINDS = { claude: "hauler", codex: "fighter", copilot: "fighter", local: "solar" }
var EXTRA_KINDS = ["needle", "saucer", "pod", "wing", "fighter", "hauler"]
var MAX_PADS = 7
var MAX_EXTRAS = 40
var PAD_GAP = 440
var ID = /^[a-z0-9][a-z0-9_-]{0,31}$/

function hashOf(text) {
  var n = 0
  for (var i = 0; i < text.length; i++) n = (n * 31 + text.charCodeAt(i)) >>> 0
  return n
}

function hexByte(v) {
  var h = Math.max(0, Math.min(255, Math.round(v))).toString(16)
  return h.length < 2 ? "0" + h : h
}

// A steady colour per agent id (hue from its name), for agents without one.
function colorFor(agent) {
  if (COLORS[agent]) return COLORS[agent]
  var h = (hashOf(agent) % 360) / 60, s = 0.7, l = 0.62
  var c = (1 - Math.abs(2 * l - 1)) * s, x = c * (1 - Math.abs(h % 2 - 1)), m = l - c / 2
  var rgb = h < 1 ? [c, x, 0] : h < 2 ? [x, c, 0] : h < 3 ? [0, c, x] : h < 4 ? [0, x, c] : h < 5 ? [x, 0, c] : [c, 0, x]
  return "#" + hexByte((rgb[0] + m) * 255) + hexByte((rgb[1] + m) * 255) + hexByte((rgb[2] + m) * 255)
}

// kinds: look.shipKinds (looks.js), the shapes the user chose.
function shipKind(agent, kinds) {
  return (kinds && kinds[agent]) || KINDS[agent] || EXTRA_KINDS[hashOf(agent) % EXTRA_KINDS.length]
}

// Two letters for a badge: "Grok Bot" -> "GB", "Gemini" -> "GE".
function initials(name) {
  var words = String(name || "").replace(/[^A-Za-z0-9 ]/g, " ").trim().split(/ +/)
  var out = words.length > 1 ? words[0][0] + words[1][0] : (words[0] || "?").substr(0, 2)
  return out.toUpperCase()
}

// Who has a hangar, from the probe's roster (fleet_probe.py lists only the
// agents that are signed in or were used today, unless asked for all):
// { agents, solo, shared, names, ready, key }. opts: { hidden: [ids] the
// user hid in the Studio, maxPads: hangars of their own before sharing }.
function roster(fleet, opts) {
  opts = opts || {}
  var hidden = Array.isArray(opts.hidden) ? opts.hidden : []
  var maxPads = Math.max(4, Math.min(10, Math.round(Number(opts.maxPads) || MAX_PADS)))
  var core = AGENTS.filter(function(a) { return hidden.indexOf(a) < 0 })
  var list = fleet && Array.isArray(fleet.roster) ? fleet.roster : []
  var extras = [], names = {}, ready = {}
  for (var i = 0; i < list.length && extras.length < MAX_EXTRAS; i++) {
    var r = list[i]
    if (!r || typeof r.id !== "string" || !ID.test(r.id) || AGENTS.indexOf(r.id) >= 0 || names[r.id]
        || hidden.indexOf(r.id) >= 0) continue
    extras.push(r.id)
    names[r.id] = typeof r.name === "string" && r.name ? r.name.substr(0, 24) : r.id
    ready[r.id] = r.ready === true
  }
  var together = core.length + extras.length > maxPads
  return { agents: core.concat(extras), core: core, solo: together ? [] : extras, shared: together ? extras : [],
           names: names, ready: ready, key: core.join(",") + "/" + extras.join(",") + (together ? "|shared" : "") }
}

function label(agent, ctx) {
  if (LABELS[agent]) return LABELS[agent]
  var name = ctx && ctx.roster && ctx.roster.names[agent]
  return (name || agent).toUpperCase()
}

function labels(ctx) {
  var out = {}
  var list = ctx && ctx.roster ? ctx.roster.agents : AGENTS
  for (var i = 0; i < list.length; i++) out[list[i]] = label(list[i], ctx)
  return out
}
var TRANSIT = 14
var INBOUND = 14
var HOVER_IN = 10
var MIN_MISSION = TRANSIT + 4
var SCOUT_LIFE = 18
var SCOUT_SPEED = 380

function find(attractors, kind) {
  for (var i = 0; i < attractors.length; i++) if (attractors[i].kind === kind) return attractors[i]
  return null
}

// How far a hangar reaches left and right of its pad's centre: the fuel tank
// on the left, the pad on the right; the shared hangar grows with its badges.
var PAD_LEFT = 112
var PAD_RIGHT = 78
var BADGE = 39
var BADGE_COLS = 7
var ROW_MARGIN = 24
var MIN_GAP = 12

function sharedCols(n) { return Math.max(1, Math.min(BADGE_COLS, n)) }
function sharedHalf(n) { return (sharedCols(n) * BADGE + 48) / 2 }

// The screen that holds point x: zones from Cosmos.qml ({ x centre, w, h,
// y0 }), or the whole world when there are none.
function screenAt(world, zones, x) {
  var list = Array.isArray(zones) ? zones : []
  for (var i = 0; i < list.length; i++) {
    var z = list[i]
    if (x >= z.x - z.w / 2 && x < z.x + z.w / 2) return { x0: z.x - z.w / 2, w: z.w, h: z.h || world.height, y0: z.y0 || 0 }
  }
  return { x0: 0, w: world.width, h: world.height, y0: 0 }
}

function layout(world, attractors, crew, zones) {
  var planet = find(attractors, "planet")
  var castaway = find(attractors, "castaway")
  var station = find(attractors, "station")
  // Hangars sit under a full-size place; a small companion (zones.js) is too
  // far off to the side of its screen to hold them.
  function full(a) { return a && !(a.scale < 1) ? a : null }
  var base = full(station) || full(castaway) || full(planet) || { x: world.width / 2, y: world.height / 2 }
  crew = crew || roster(null)
  var padAgents = (crew.core || AGENTS).concat(crew.solo)
  // One row on the base's own screen: centred on the base, PAD_GAP between
  // pad centres when there is room, closer when not, and smaller still
  // (scale) when even MIN_GAP does not fit. The shared hangar closes the row.
  var items = padAgents.map(function(a) { return { agent: a, left: PAD_LEFT, right: PAD_RIGHT } })
  if (crew.shared.length) items.push({ agent: "", left: sharedHalf(crew.shared.length), right: sharedHalf(crew.shared.length) })
  var scr = screenAt(world, zones, base.x)
  var room = Math.max(200, scr.w - 2 * ROW_MARGIN)
  var widths = 0
  for (var i = 0; i < items.length; i++) widths += items[i].left + items[i].right
  var gaps = items.length - 1
  var gap = gaps > 0 ? Math.min(PAD_GAP - PAD_LEFT - PAD_RIGHT, (room - widths) / gaps) : 0
  var scale = 1
  if (gap < MIN_GAP) {
    gap = MIN_GAP
    scale = Math.max(0.4, room / (widths + gaps * MIN_GAP))
  }
  var rowW = (widths + gaps * gap) * scale
  var lo = scr.x0 + ROW_MARGIN, hi = scr.x0 + scr.w - ROW_MARGIN
  var left = Math.max(lo, Math.min(hi - rowW, base.x - rowW / 2))
  var y = scr.y0 + scr.h * 0.83
  var pads = {}, hangar = null, x = left
  for (var j = 0; j < items.length; j++) {
    var it = items[j]
    var cx = x + it.left * scale
    if (it.agent) pads[it.agent] = { x: cx, y: y }
    else hangar = { x: cx, y: y, cols: sharedCols(crew.shared.length) }
    x = cx + (it.right + gap) * scale
  }
  if (hangar) for (var s = 0; s < crew.shared.length; s++) pads[crew.shared[s]] = { x: hangar.x, y: y - 20, shared: true }
  // The billboard: under the station, or else down between the two hangars
  // nearest the middle of the row.
  var board = { x: base.x, y: scr.y0 + scr.h * 0.66 }
  if (base !== station) {
    var xs = padAgents.map(function(a) { return pads[a].x }).concat(hangar ? [hangar.x] : [])
    var mid = Math.floor(xs.length / 2)
    board = { x: xs.length > 1 ? (xs[mid - 1] + xs[mid]) / 2 : xs.length ? xs[0] + 200 : base.x, y: scr.y0 + scr.h * 0.8 }
  }
  return { W: world.width, H: world.height, planet: planet, castaway: castaway, station: station, base: base, pads: pads,
           roster: crew, padAgents: padAgents, hangar: hangar, padScale: scale, billboard: board }
}

function wrapDelta(d, size) {
  if (!(size > 0)) return d
  d = d % size
  if (d > size / 2) d -= size
  if (d < -size / 2) d += size
  return d
}

function ease(u) {
  u = Math.max(0, Math.min(1, u))
  return u * u * (3 - 2 * u)
}

function bezier(p0, p1, p2, u) {
  var a = (1 - u) * (1 - u), b = 2 * (1 - u) * u, c = u * u
  return { x: a * p0.x + b * p1.x + c * p2.x, y: a * p0.y + b * p1.y + c * p2.y }
}

function sign(v, fallback) {
  return v > 0.001 ? 1 : v < -0.001 ? -1 : fallback
}

function padRest(ctx, agent, t, index) {
  var pad = ctx.pads[agent]
  return { x: pad.x, y: pad.y - 30 + Math.sin(t * 1.3 + index) * 3 }
}

// Where a ship is at sim time t. dir is -1 facing left, 1 facing right.
function position(ship, ctx, t, index) {
  var agent = ship.agent
  var rest = padRest(ctx, agent, t, index)
  var from = ship.from || rest
  var e = t - (ship.since || 0)
  var target, p, u, mid

  if (ship.mode === "mission") {
    // Orbit the moon of the task's workspace when there is one.
    var moon = ship.workspace && ctx.moons ? ctx.moons[ship.workspace] : null
    var body = moon || ctx.planet || ctx.castaway || ctx.base
    target = { x: from.x + wrapDelta(body.x - from.x, ctx.W), y: body.y }
    var R = moon ? 64 + index * 16 : ((ctx.planet ? 330 : 230) + index * 45) * (body.scale || 1)
    var flat = moon ? 0.8 : 0.6
    var a0 = Math.atan2(from.y - target.y, from.x - target.x)
    var entry = { x: target.x + Math.cos(a0) * R, y: target.y + Math.sin(a0) * R * flat }
    if (e < TRANSIT) {
      u = ease(e / TRANSIT)
      mid = { x: (from.x + entry.x) / 2, y: ctx.H * 0.12 + index * 30 }
      p = bezier(from, mid, entry, u)
      return { x: p.x, y: p.y, dir: sign(entry.x - from.x, -1), flame: 1 }
    }
    var w = (moon ? 0.6 : 0.22) * (index % 2 ? -1 : 1)
    var a = a0 + w * (e - TRANSIT)
    return { x: target.x + Math.cos(a) * R, y: target.y + Math.sin(a) * R * flat,
             dir: sign(-Math.sin(a) * w, -1), flame: 0.4 }
  }

  if (ship.mode === "waiting") {
    target = ctx.castaway || ctx.base
    var k = target.scale || 1
    var hover = { x: target.x + (-240 + index * 160) * k, y: target.y - 290 * k }
    if (e < HOVER_IN) {
      u = ease(e / HOVER_IN)
      mid = { x: (from.x + hover.x) / 2, y: Math.min(from.y, hover.y) - 120 }
      p = bezier(from, mid, hover, u)
      return { x: p.x, y: p.y, dir: sign(hover.x - from.x, -1), flame: 1, beacon: true }
    }
    return { x: hover.x, y: hover.y + Math.sin(t * 1.7 + index) * 6, dir: -1, flame: 0.2, beacon: true }
  }

  if (ship.mode === "inbound") {
    if (e < INBOUND) {
      u = ease(e / INBOUND)
      mid = { x: (from.x + rest.x) / 2, y: ctx.H * 0.2 }
      p = bezier(from, mid, rest, u)
      return { x: p.x, y: p.y, dir: sign(rest.x - from.x, 1), flame: 1,
               cargo: ship.result === "completed", smoke: ship.result === "failed" }
    }
    return { x: rest.x, y: rest.y, dir: -1, flame: 0, cargo: ship.result === "completed" }
  }

  if (ship.mode === "patrol") {
    var other = ctx.castaway && ctx.castaway !== ctx.base ? ctx.castaway : ctx.planet
    var cx = other ? (ctx.base.x + other.x) / 2 : ctx.base.x
    var A = other ? Math.abs(ctx.base.x - other.x) * 0.55 : 500
    var ph = index * 1.7
    var loop = { x: cx + A * Math.sin(0.1 * e + ph), y: ctx.H * 0.28 + 120 * Math.sin(0.2 * e + ph * 2) + index * 36 }
    var k = ease(e / 5)
    return { x: from.x + (loop.x - from.x) * k, y: from.y + (loop.y - from.y) * k,
             dir: sign(Math.cos(0.1 * e + ph), -1), flame: 0.8 }
  }

  return { x: rest.x, y: rest.y, dir: -1, flame: ship.mode === "warmup" ? 0.5 : 0 }
}

function taskFor(agent, tasks) {
  var order = ["running", "needs_input", "queued"]
  for (var o = 0; o < order.length; o++)
    for (var i = 0; i < tasks.length; i++)
      if (tasks[i].engine === agent && tasks[i].status === order[o]) return tasks[i]
  return null
}

// A task that finished since the last probe without being seen running.
function sortieFor(agent, tasks, flown) {
  for (var i = 0; i < tasks.length; i++)
    if (tasks[i].engine === agent && tasks[i].recent && tasks[i].id !== flown) return tasks[i]
  return null
}

function statusOf(id, tasks) {
  for (var i = 0; i < tasks.length; i++) if (tasks[i].id === id) return tasks[i].status
  return null
}

function finalResult(status) {
  return status === "completed" || status === "failed" || status === "cancelled" ? status : null
}

// Next mode for one ship from the latest probe data.
function decide(prev, info, tasks, now, t, interactiveWindow) {
  var active = taskFor(prev.agent, tasks)
  if (active) {
    var mode = active.status === "running" ? "mission" : active.status === "needs_input" ? "waiting" : "warmup"
    return { mode: mode, taskId: active.id, result: null, workspace: active.workspace || "" }
  }
  if (prev.mode === "mission" || prev.mode === "waiting") {
    var result = finalResult(statusOf(prev.taskId, tasks)) || prev.result || "completed"
    // Reach the orbit before turning back, however quick the task was.
    if (prev.mode === "mission" && t - prev.since < MIN_MISSION)
      return { mode: "mission", taskId: prev.taskId, result: result }
    return { mode: "inbound", taskId: prev.taskId, result: result }
  }
  if (prev.mode === "inbound" && t - prev.since < INBOUND)
    return { mode: "inbound", taskId: prev.taskId, result: prev.result }
  var sortie = sortieFor(prev.agent, tasks, prev.taskId)
  if (sortie)
    return { mode: "mission", taskId: sortie.id, result: finalResult(sortie.status), workspace: sortie.workspace || "" }
  var last = info && info.last_activity
  if ((info && info.busy) || (last && now - last < interactiveWindow)) return { mode: "patrol", taskId: null, result: null }
  return { mode: "docked", taskId: null, result: prev.mode === "inbound" ? prev.result : null }
}

function update(ships, fleet, ctx, t, interactiveWindow) {
  // Hub tasks first, then this computer's own sessions (fleet_probe.py):
  // a working turn of Claude Code, Codex or Copilot flies as a mission too.
  var tasks = ((fleet && fleet.hub && fleet.hub.tasks) || []).concat((fleet && fleet.sessions) || [])
  var agents = (fleet && fleet.agents) || {}
  var now = (fleet && fleet.time) || 0
  var next = {}
  var list = ctx && ctx.roster ? ctx.roster.agents : AGENTS
  for (var i = 0; i < list.length; i++) {
    var agent = list[i]
    var prev = ships[agent] || { agent: agent, mode: "docked", since: t, taskId: null, result: null, from: null }
    var d = decide(prev, agents[agent], tasks, now, t, interactiveWindow)
    if (d.mode !== prev.mode || (d.taskId && d.taskId !== prev.taskId)) {
      // Orbits, hover spots and patrol lanes repeat every MAX_PADS ships.
      var here = position(prev, ctx, t, i % MAX_PADS)
      next[agent] = { agent: agent, mode: d.mode, since: t, taskId: d.taskId, result: d.result,
                      workspace: d.workspace || prev.workspace || "", from: { x: here.x, y: here.y } }
    } else {
      next[agent] = prev
      prev.result = d.result || prev.result
    }
  }
  return next
}

// New scouts for prompts newer than lastSeen.
function scouts(existing, events, lastSeen, t, known) {
  known = known || AGENTS
  var list = []
  for (var i = 0; i < existing.length; i++) if (t - existing[i].start < SCOUT_LIFE) list.push(existing[i])
  var newest = lastSeen
  var stagger = 0
  for (var j = 0; j < (events || []).length; j++) {
    var ev = events[j]
    if (!(ev.at > lastSeen) || known.indexOf(ev.agent) < 0) continue
    newest = Math.max(newest, ev.at)
    list.push({ agent: ev.agent, start: t + stagger, tokens: ev.tokens || 0, seed: (ev.at * 1000) % 997 / 997 })
    stagger += 0.8
  }
  while (list.length > 10) list.shift()
  return { list: list, lastSeen: newest }
}

function scoutPosition(scout, ctx, t) {
  var e = t - scout.start
  if (e < 0 || e > SCOUT_LIFE) return null
  var pad = ctx.pads[scout.agent]
  var cruise = ctx.H * (0.1 + scout.seed * 0.55)
  var y = pad.y - 40 + (cruise - pad.y + 40) * ease(e / 3) + Math.sin(e * 1.8 + scout.seed * 9) * 18
  return { x: pad.x - SCOUT_SPEED * e, y: y, opacity: Math.min(1, e * 3, (SCOUT_LIFE - e) / 2) }
}

// Fuel left, 0..1. stats is the probe's agent entry (or a token count).
// An agent with known plan limits (from omarchy.agents, or Codex's own logs)
// uses the most used window; otherwise today's tokens drain the daily
// budget. Qwen is solar.
function fuel(agent, stats, budgets) {
  if (agent === "local") return 1
  var s = typeof stats === "number" ? { tokens_today: stats } : (stats || {})
  if (typeof s.limit_used === "number" && s.limit_used >= 0)
    return Math.max(0, Math.min(1, 1 - s.limit_used / 100))
  var budget = budgets && budgets[agent]
  if (!(budget > 0)) return 1
  return Math.max(0, Math.min(1, 1 - (s.tokens_today || 0) / budget))
}

// Whether the fuel is known: a plan limit, a budget, or the sun.
function fuelKnown(agent, stats, budgets) {
  var s = stats || {}
  return agent === "local" || typeof s.limit_used === "number" || !!(budgets && budgets[agent] > 0)
}

// How beaten a ship looks, 0..3 (sprites.js ship wear): new with a full
// tank, used, worn, wrecked near empty. Unknown fuel looks used, never new.
function wear(agent, stats, budgets) {
  if (!fuelKnown(agent, stats, budgets)) return 1
  var f = fuel(agent, stats, budgets)
  return f >= 0.85 ? 0 : f >= 0.5 ? 1 : f >= 0.2 ? 2 : 3
}

function shortNumber(n) {
  if (n >= 1e9) return (n / 1e9).toFixed(1) + "B"
  if (n >= 1e6) return (n / 1e6).toFixed(1) + "M"
  if (n >= 1e3) return (n / 1e3).toFixed(1) + "k"
  return String(Math.round(n))
}

if (typeof module !== "undefined") {
  module.exports = { AGENTS: AGENTS, screenAt: screenAt, COLORS: COLORS, MAX_PADS: MAX_PADS, roster: roster, colorFor: colorFor,
    shipKind: shipKind, initials: initials, wear: wear, fuelKnown: fuelKnown, label: label, labels: labels, layout: layout, position: position, decide: decide, update: update,
    scouts: scouts, scoutPosition: scoutPosition, fuel: fuel, shortNumber: shortNumber, TRANSIT: TRANSIT, INBOUND: INBOUND,
    MIN_MISSION: MIN_MISSION }
}
