.pragma library
// The Workbench's shared memory as a scene, from memory_probe.py:
// - the real Cosmos planet is the memory; each project has a city on it that
//   grows with its GB (extent) and shared documents (lit buildings), and the
//   whole population changes the planet (planetLevel);
// - projects orbit as moons or satellites, closer the more important, seeded
//   from their folder and tinted by their main language (moonLook);
// - capsules carry a new document from a project's moon to its city; rockets
//   carry a recalled one from its city to the moon of the project that read it.

function records(value) {
  return Array.isArray(value) ? value.filter(function(row) {
    return row && typeof row.id === "string" && row.id.length > 0
  }) : []
}

var STATUSES = ["active", "paused", "idea", "archived"]

function num(value, max) {
  var n = Number(value)
  return isFinite(n) && n > 0 ? Math.min(n, max) : 0
}

function project(row) {
  return {
    id: row.id,
    name: typeof row.name === "string" && row.name ? row.name : row.id,
    status: STATUSES.indexOf(row.status) >= 0 ? row.status : "active",
    aliases: Array.isArray(row.aliases) ? row.aliases.filter(function(a) { return typeof a === "string" }) : [],
    language: typeof row.language === "string" ? row.language : "data",
    gb: num(row.gb, 1e6),
    docs: Math.floor(num(row.docs, 1e5)),
    working: row.working === true,
    form: row.form === "moon" ? "moon" : "satellite",
    importance: num(row.importance, 1e6)
  }
}

function snapshot(value) {
  value = value || {}
  var projects = records(value.projects).slice(0, 64).map(project)
  var known = Object.create(null)
  projects.forEach(function(p) { known[p.id] = true })
  var memories = records(value.memories).filter(function(m) { return known[m.project] })
  var byId = Object.create(null)
  memories.forEach(function(memory) { byId[memory.id] = memory })
  var planet = value.planet && typeof value.planet === "object" ? value.planet : {}
  var crew = Object.create(null)
  if (value.crew && typeof value.crew === "object") {
    Object.keys(value.crew).forEach(function(agent) {
      var rows = value.crew[agent]
      if (Array.isArray(rows)) crew[agent] = rows.filter(function(r) { return r && typeof r.model === "string" }).slice(0, 4)
    })
  }
  return {
    planet: { docs: Math.floor(num(planet.docs, 1e6)), gb: num(planet.gb, 1e7), cities: Math.floor(num(planet.cities, 1e4)) },
    projects: projects,
    crew: crew,
    memories: memories,
    transfers: records(value.transfers).filter(function(row) {
      return known[row.project] &&
        (row.kind === "read" || row.kind === "write") &&
        !!byId[row.memory] &&
        (row.kind !== "write" || byId[row.memory].project === row.project)
    }).slice(-128)
  }
}

function hash(value) {
  var n = 0
  for (var i = 0; i < value.length; i++) n = (n * 31 + value.charCodeAt(i)) >>> 0
  return n
}

function point(index, count, x, y, rx, ry, offset) {
  var a = index * 2 * Math.PI / Math.max(count, 1) + offset
  return { x: x + rx * Math.cos(a), y: y + ry * Math.sin(a) }
}

function flight(from, to, progress, bend) {
  var u = Math.max(0, Math.min(1, progress))
  return { x: from.x + (to.x - from.x) * u,
           y: from.y + (to.y - from.y) * u - Math.sin(Math.PI * u) * bend }
}

// ------------------------------------------------------------ identity

// A Hub workspace alias names the project folder with that name, or the only
// folder ending in "-alias" (hub -> workbench-hub). Same rule as memory_probe.py.
function projectForAlias(alias, projects) {
  if (typeof alias !== "string" || !alias) return null
  var exact = projects.filter(function(p) { return p.id === alias })
  if (exact.length) return exact[0]
  var tail = projects.filter(function(p) {
    return typeof p.id === "string" && p.id.slice(-(alias.length + 1)) === "-" + alias
  })
  return tail.length === 1 ? tail[0] : null
}

// Moons without the memory scene: Hub workspaces first (missions fly to
// them), shown as their project when the alias names one, then the other
// projects. Each moon keeps every key it answers to (name, folder, aliases).
function moonPlan(projects, workspaces, max) {
  var out = [], byName = Object.create(null), used = Object.create(null)
  function add(name, kind, keys) {
    if (!name) return
    var entry = byName[name]
    if (!entry) {
      if (out.length >= max) return
      entry = byName[name] = { name: name, kind: kind, keys: [] }
      out.push(entry)
    }
    keys.forEach(function(key) { if (key && entry.keys.indexOf(key) < 0) entry.keys.push(key) })
  }
  workspaces.forEach(function(alias) {
    var project = projectForAlias(alias, projects)
    if (project) { used[project.id] = true; add(project.name, "project", [project.id, alias]) }
    else add(alias, "workspace", [alias])
  })
  projects.forEach(function(project) {
    if (!used[project.id]) add(project.name, "project", project.id ? [project.id] : [])
  })
  return out
}

// The real moon of a project (by folder, display name or Hub alias), if any.
function moonFor(project, moons) {
  if (!project || !moons) return null
  var keys = [project.id, project.name].concat(Array.isArray(project.aliases) ? project.aliases : [])
  for (var i = 0; i < keys.length; i++) if (keys[i] && moons[keys[i]]) return moons[keys[i]]
  return null
}

// --------------------------------------------------------------- orbit

var LANGUAGE_TINTS = {
  go: "#7fd8ff", rust: "#ff9a5c", python: "#3cc9a8", typescript: "#6fa8ff", javascript: "#f0e070",
  qml: "#7dffb0", csharp: "#b48cff", c: "#a9b8c9", cpp: "#8fb3ff", java: "#ffb07a", kotlin: "#c792ff",
  php: "#9aa3ff", ruby: "#ff6b6b", swift: "#ff8f5a", shell: "#b9e88f", lua: "#8f9bff", web: "#ff8fc7",
  blender: "#ffb35c", docs: "#d9dce8", data: "#b9c3d9"
}

function mix(a, b, t) {
  function ch(hex, i) { return parseInt(hex.slice(1 + i * 2, 3 + i * 2), 16) }
  var out = "#"
  for (var i = 0; i < 3; i++) {
    var v = Math.round(ch(a, i) * (1 - t) + ch(b, i) * t)
    out += (v < 16 ? "0" : "") + v.toString(16)
  }
  return out
}

var LANGUAGE_NAMES = {
  go: "Go", rust: "Rust", python: "Python", typescript: "TypeScript", javascript: "JavaScript", qml: "QML",
  csharp: "C#", c: "C", cpp: "C++", java: "Java", kotlin: "Kotlin", php: "PHP", ruby: "Ruby", swift: "Swift",
  shell: "Shell", lua: "Lua", web: "Web", blender: "Blender", docs: "Docs", data: "Data"
}

function languageName(language) {
  return LANGUAGE_NAMES[language] || String(language || "data")
}

// Size on disk for people: "38 MB", "1.4 GB", "72 GB" (decimal is the
// locale's separator).
function sizeText(gb, decimal) {
  var mb = (gb || 0) * 1024
  var text
  if (mb < 1) text = "< 1 MB"
  else if (mb < 1000) text = Math.round(mb) + " MB"
  else if (gb < 10) text = gb.toFixed(1) + " GB"
  else text = Math.round(gb) + " GB"
  return decimal && decimal !== "." ? text.replace(".", decimal) : text
}

// A project's colour: its main language, faded by its configuration.
function tint(language, status) {
  var base = LANGUAGE_TINTS[language] || LANGUAGE_TINTS.data
  if (status === "paused") return mix(base, "#6b7085", 0.45)
  if (status === "archived") return mix(base, "#4b5170", 0.7)
  if (status === "idea") return mix(base, "#ffffff", 0.35)
  return base
}

// How a project orbits: a moon (100 MB or more) or a satellite, seeded from
// its folder, sized by its weight and shrunk when paused or archived.
function moonLook(p) {
  var mb = (p.gb || 0) * 1024
  var R = Math.max(4, Math.min(9, 4 + Math.round(Math.log(1 + mb) / Math.LN10)))
  if (p.status === "archived") R = Math.max(4, R - 2)
  else if (p.status === "paused") R = Math.max(4, R - 1)
  return { form: p.form === "moon" ? "moon" : "satellite", R: R, tint: tint(p.language, p.status),
           seed: hash(p.id || "") % 1000 }
}

// Moons with the memory scene: the most important projects first, so they
// orbit closest; then Hub aliases that name no project, so missions still
// have somewhere to go.
function memoryMoonPlan(projects, workspaces, max) {
  var sorted = projects.slice().sort(function(a, b) {
    return (b.importance || 0) - (a.importance || 0) || (a.id < b.id ? -1 : 1)
  })
  var out = []
  for (var i = 0; i < sorted.length && out.length < max; i++) {
    var p = sorted[i]
    out.push({ name: p.name, kind: "project", keys: [p.id, p.name].concat(p.aliases || []), look: moonLook(p) })
  }
  workspaces.forEach(function(alias) {
    if (out.length < max && !projectForAlias(alias, projects)) out.push({ name: alias, kind: "workspace", keys: [alias] })
  })
  return out
}

// -------------------------------------------------------------- cities

// Projects that have a city: some documents or at least 10 MB on disk, in
// folder order so each keeps its place as others grow.
function cities(projects) {
  return projects.filter(function(p) { return p.docs > 0 || p.gb >= 0.01 })
    .slice().sort(function(a, b) { return a.id < b.id ? -1 : 1 })
}

// The map: every project has its own spot on the planet's disc (radius R),
// worked out from its folder name alone, so a city stays where it is while
// other projects come and go. Only when two would overlap does the later one
// (in folder order) take its next spot. Returns { x, y } per city, in the
// order of `list` (cities()).
function cityMap(list, R) {
  var placed = [], out = []
  for (var i = 0; i < list.length; i++) {
    var c = list[i], e = cityExtent(c.gb), h = hash(String(c.id))
    var best = null, bestGap = -Infinity
    for (var k = 0; k < 48; k++) {
      var u = unit(h, k * 2), v = unit(h, k * 2 + 1)
      var a = u * Math.PI * 2
      // Area-even over the disc, kept inside it with room for the city.
      var r = Math.max(0, R * 0.74 - e) * Math.sqrt(0.04 + 0.96 * v)
      var spot = { x: r * Math.cos(a), y: r * Math.sin(a) }
      var gap = Infinity
      for (var j = 0; j < placed.length; j++) {
        var q = placed[j]
        gap = Math.min(gap, Math.hypot(spot.x - q.x, spot.y - q.y) - e - q.e - 30)
      }
      if (gap >= 0) { best = spot; break }
      if (gap > bestGap) { bestGap = gap; best = spot }
    }
    placed.push({ x: best.x, y: best.y, e: e })
    out.push({ x: best.x, y: best.y })
  }
  return out
}

// 0..1 from a folder hash and a draw number: the same every time.
function unit(h, k) {
  var x = Math.sin((h % 100003) * 12.9898 + k * 78.233 + (h >>> 17) * 0.137) * 43758.5453
  return x - Math.floor(x)
}

// A sunflower spiral over the planet's disc (radius R): evenly spread, never
// off the planet.
function citySlot(index, count, R) {
  var r = R * 0.72 * Math.sqrt((index + 0.5) / Math.max(count, 1))
  var a = index * 2.399963
  return { x: r * Math.cos(a), y: r * Math.sin(a) }
}

// A city's radius in pixels: logarithmic in GB, so 40 GB does not swallow
// a project of a few megabytes.
function cityExtent(gb) {
  return 8 + 5 * Math.log(1 + (gb || 0) * 100) / Math.LN10
}

// How alive a city is, 0..1: shared documents and someone working there light
// it up at night; a paused or archived project keeps only a few lights.
function cityLife(p) {
  if (!p) return 0
  var life = 0.2 + Math.min(0.5, (p.docs || 0) / 12) + (p.working ? 0.3 : 0)
  if (p.status === "paused") life *= 0.45
  else if (p.status === "archived") life *= 0.15
  return Math.max(0, Math.min(1, life))
}

// Where each city's name goes so names never overlap: below the city, else
// above, right or left. items: {x, y, extent, w, h, rank} (rank: lower goes
// first and gets the best spot). Returns {dx, dy} per item, the label's top
// left relative to its city.
function labelSpots(items) {
  // The cities themselves are in the way too: a name never covers another city.
  var placed = items.map(function(it, i) {
    var e = it.extent || 0
    return { x: it.x - e - 2, y: it.y - e * 0.7 - 2, w: 2 * e + 4, h: e * 1.4 + 4, owner: i }
  })
  var out = new Array(items.length)
  var order = items.map(function(_, i) { return i }).sort(function(a, b) {
    return (items[a].rank || 0) - (items[b].rank || 0) || a - b
  })
  function free(r, self) {
    for (var i = 0; i < placed.length; i++) {
      var q = placed[i]
      if (q.owner === self) continue
      if (r.x < q.x + q.w + 2 && q.x < r.x + r.w + 2 && r.y < q.y + q.h && q.y < r.y + r.h) return false
    }
    return true
  }
  order.forEach(function(i) {
    var it = items[i], e = it.extent || 0, w = it.w || 0, h = it.h || 12
    var tries = [
      { dx: -w / 2, dy: e * 0.7 + 4 },
      { dx: -w / 2, dy: -e * 0.7 - 16 - h },
      { dx: e + 5, dy: -h / 2 },
      { dx: -e - 5 - w, dy: -h / 2 },
      { dx: -w / 2, dy: e * 0.7 + 6 + h }
    ]
    var pick = tries[0]
    for (var k = 0; k < tries.length; k++) {
      var r = { x: it.x + tries[k].dx, y: it.y + tries[k].dy, w: w, h: h }
      if (free(r, i)) { pick = tries[k]; break }
    }
    placed.push({ x: it.x + pick.dx, y: it.y + pick.dy, w: w, h: h })
    out[i] = { dx: Math.round(pick.dx), dy: Math.round(pick.dy) }
  })
  return out
}

// How far the planet has changed, 0..5: more documents and more data, more
// lights and a brighter halo.
function planetLevel(planet) {
  if (!planet) return 0
  var docs = Math.log(1 + (planet.docs || 0) / 4) / Math.LN2
  var data = (planet.gb || 0) >= 10 ? 1 : 0
  return Math.max(0, Math.min(5, Math.floor(docs) + data))
}

if (typeof module !== "undefined") module.exports = {
  snapshot: snapshot, flight: flight, point: point, hash: hash, projectForAlias: projectForAlias,
  moonPlan: moonPlan, moonFor: moonFor, tint: tint, moonLook: moonLook, memoryMoonPlan: memoryMoonPlan,
  cities: cities, cityMap: cityMap, citySlot: citySlot, cityExtent: cityExtent, planetLevel: planetLevel,
  cityLife: cityLife, labelSpots: labelSpots, sizeText: sizeText, languageName: languageName
}
