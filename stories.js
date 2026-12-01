.pragma library

// Stories: episodes chained into chapters that wait for you. A story unlocks
// after some things happened (you clicked the dog a few times...), then shows
// a cue that waits for a click; each chapter is an ordinary episode
// (episodes/stories.js) that may end in a wait: the episode loops a stretch
// while it waits for a click, a drag or a choice, and what you do (or not
// doing anything before `within` runs out) picks the next chapter. The last
// chapter names the ending, and the endings you found are kept.
//
// Cosmos.qml runs them; this file is pure data and rules, so it can be tested.
//
// A stage:
//   { episode: "bhGrow",
//     wait: { at: 7, loop: [7, 9], within: 16,      // seconds into the episode
//             click: "hole"                         // click an episode actor
//           | drag: "dog", pull: { to: "hole", speed: [8, 40] }, drop: { x: 0, y: -20, r: 160 },
//             carry: ["help"]                       // actors that move with the dragged one
//           | choose: ["cat", "book"],              // click an island character or an episode actor
//           | mash: { target: "crank", count: 14,   // press SPACE (or click the target) again and again
//                     move: { actor: "rocket", x: 0, y: -60 } },  // an actor moves with the progress
//             hint: "story.blackHole.drag" },
//     next: { ok: "saved", timeout: "sucked", cat: "...", astronaut: "..." } }
//   { episode: "bhYarn", end: "yarn" }              // "" ends with no ending (missed)
//
// A story plays in one zone (`zone`: island, station or planet), which has
// to be the big place on some screen. It unlocks with clicks on the island's
// characters (`unlock.clicks`) or by chance (`unlock.chance`): when an
// episode would play, a story whose cooldown is over may show its cue
// instead, so things in the background come alive now and then.

// When the next episode is due, how likely a chance story takes its turn.
var CHANCE = 0.3

var STORIES = [
  {
    id: "blackHole",
    title: "El perro y el agujero negro",
    zone: "island",
    // Clicks on the dog since the story last ran.
    unlock: { clicks: { dog: 3 } },
    cooldown: 1800,
    start: "cue",
    endings: ["yarn", "jar", "drift", "spit"],
    stages: {
      cue: { episode: "bhCue",
        wait: { at: 2.5, loop: [2.5, 5], within: 180, click: "hole", hint: "story.blackHole.cue" },
        next: { ok: "grow", timeout: "fizzle" } },
      fizzle: { episode: "bhFizzle", end: "" },
      grow: { episode: "bhGrow",
        wait: { at: 7, loop: [7, 9], within: 16, drag: "dog", pull: { to: "hole", speed: [8, 40] },
                drop: { x: 0, y: -30, r: 170 }, carry: ["help"], hint: "story.blackHole.drag" },
        next: { ok: "saved", timeout: "sucked" } },
      sucked: { episode: "bhSucked", end: "spit" },
      saved: { episode: "bhSaved",
        wait: { at: 5, loop: [5, 7], within: 15, choose: ["cat", "astronaut"], hint: "story.blackHole.choose" },
        next: { cat: "yarn", astronaut: "jar", timeout: "drift" } },
      yarn: { episode: "bhYarn", end: "yarn" },
      jar: { episode: "bhJar", end: "jar" },
      drift: { episode: "bhDrift", end: "drift" }
    }
  },
  {
    id: "evilCat",
    title: "El gato malvado",
    zone: "island",
    unlock: { clicks: { cat: 3 } },
    cooldown: 1800,
    start: "cue",
    endings: ["book", "lick", "nap", "duck"],
    stages: {
      cue: { episode: "ecCue",
        wait: { at: 2, loop: [2, 5], within: 180, click: "book", hint: "story.evilCat.cue" },
        next: { ok: "spell", timeout: "fizzle" } },
      fizzle: { episode: "ecFizzle", end: "" },
      spell: { episode: "ecSpell",
        wait: { at: 8, loop: [8, 10], within: 12, drag: "yarn", drop: { x: 100, y: -110, r: 75 },
                hint: "story.evilCat.drag" },
        next: { ok: "distract", timeout: "vanish" } },
      vanish: { episode: "ecVanish", end: "duck" },
      distract: { episode: "ecDistract",
        wait: { at: 6, loop: [6, 8], within: 15, choose: ["book", "dog"], hint: "story.evilCat.choose" },
        next: { book: "closed", dog: "lick", timeout: "nap" } },
      closed: { episode: "ecClosed", end: "book" },
      lick: { episode: "ecLick", end: "lick" },
      nap: { episode: "ecNap", end: "nap" }
    }
  }
]

STORIES.push(
  {
    id: "adrift",
    title: "Astronauta a la deriva",
    zone: "station",
    unlock: { chance: true },
    cooldown: 3600,
    start: "cue",
    endings: ["rescued", "ufo"],
    stages: {
      cue: { episode: "sdCue", wait: { at: 2, loop: [2, 5], within: 150, click: "sos", hint: "story.adrift.cue" },
        next: { ok: "drift", timeout: "fizzle" } },
      fizzle: { episode: "sdFizzle", end: "" },
      drift: { episode: "sdDrift",
        wait: { at: 5, loop: [5, 8], within: 15, drag: "astro", carry: ["help"], pull: { to: "void", speed: [10, 42] },
                drop: { x: -250, y: -40, r: 110 }, hint: "story.adrift.drag" },
        next: { ok: "saved", timeout: "ufo" } },
      saved: { episode: "sdSaved", end: "rescued" },
      ufo: { episode: "sdUfo", end: "ufo" }
    }
  },
  {
    id: "blackout",
    title: "Apagón en la estación",
    zone: "station",
    unlock: { chance: true },
    cooldown: 3600,
    start: "cue",
    endings: ["lights", "fireflies"],
    stages: {
      cue: { episode: "boCue", wait: { at: 2, loop: [2, 5], within: 150, click: "bolt", hint: "story.blackout.cue" },
        next: { ok: "crank", timeout: "fizzle" } },
      fizzle: { episode: "boFizzle", end: "" },
      crank: { episode: "boCrank",
        wait: { at: 4, loop: [4, 7], within: 10, mash: { target: "crank", count: 16 }, hint: "story.blackout.mash" },
        next: { ok: "lights", timeout: "fireflies" } },
      lights: { episode: "boLights", end: "lights" },
      fireflies: { episode: "boFireflies", end: "fireflies" }
    }
  },
  {
    id: "satellite",
    title: "Satélite en picada",
    zone: "planet",
    unlock: { chance: true },
    cooldown: 3600,
    start: "cue",
    endings: ["fixed", "splash"],
    stages: {
      cue: { episode: "psCue", wait: { at: 2, loop: [2, 5], within: 150, click: "sat", hint: "story.satellite.cue" },
        next: { ok: "fall", timeout: "fizzle" } },
      fizzle: { episode: "psFizzle", end: "" },
      fall: { episode: "psFall",
        wait: { at: 3, loop: [3, 6], within: 12, drag: "sat", carry: ["uhoh"], pull: { to: "surface", speed: [8, 36] },
                drop: { x: 420, y: -380, r: 90 }, hint: "story.satellite.drag" },
        next: { ok: "fixed", timeout: "splash" } },
      fixed: { episode: "psFixed", end: "fixed" },
      splash: { episode: "psSplash", end: "splash" }
    }
  },
  {
    id: "launch",
    title: "Despegue",
    zone: "planet",
    unlock: { chance: true },
    cooldown: 3600,
    start: "cue",
    endings: ["flag", "surf", "loop", "flop"],
    stages: {
      cue: { episode: "plCue", wait: { at: 2, loop: [2, 5], within: 150, click: "rocket", hint: "story.launch.cue" },
        next: { ok: "fuel", timeout: "fizzle" } },
      fizzle: { episode: "plFizzle", end: "" },
      fuel: { episode: "plFuel",
        wait: { at: 3, loop: [3, 6], within: 10, mash: { target: "rocket", count: 18, move: { actor: "rocket", y: -50 } },
                hint: "story.launch.mash" },
        next: { ok: "fly", timeout: "flop" } },
      flop: { episode: "plFlop", end: "flop" },
      fly: { episode: "plFly",
        wait: { at: 4, loop: [4, 6], within: 12, choose: ["moonlet", "ringspot"], hint: "story.launch.choose" },
        next: { moonlet: "moon", ringspot: "ring", timeout: "loop" } },
      moon: { episode: "plMoon", end: "flag" },
      ring: { episode: "plRing", end: "surf" },
      loop: { episode: "plLoop", end: "loop" }
    }
  },
  {
    id: "whale",
    title: "La ballena enredada",
    zone: "planet",
    unlock: { chance: true },
    cooldown: 3600,
    start: "cue",
    endings: ["free", "hammock"],
    stages: {
      cue: { episode: "whCue", wait: { at: 2, loop: [2, 5], within: 150, click: "whale", hint: "story.whale.cue" },
        next: { ok: "stuck", timeout: "fizzle" } },
      fizzle: { episode: "whFizzle", end: "" },
      stuck: { episode: "whStuck",
        wait: { at: 3, loop: [3, 6], within: 10, mash: { target: "whale", count: 15, move: { actor: "whale", x: 30, y: -60, carry: ["uuh"] } },
                hint: "story.whale.mash" },
        next: { ok: "free", timeout: "hammock" } },
      free: { episode: "whFree", end: "free" },
      hammock: { episode: "whNap", end: "hammock" }
    }
  }
)

// The island's own characters (Castaway.qml); anything else a story names
// is an actor of its episode.
var CHARACTERS = ["dog", "cat", "astronaut"]

var _byId = null
function get(id) {
  if (!_byId) {
    _byId = ({})
    for (var i = 0; i < STORIES.length; i++) _byId[STORIES[i].id] = STORIES[i]
  }
  return typeof id === "string" && _byId.hasOwnProperty(id) ? _byId[id] : null
}

function ids() { return STORIES.map(function(s) { return s.id }) }

function stage(story, name) {
  return story && story.stages && story.stages.hasOwnProperty(name) ? story.stages[name] : null
}

// ------------------------------------------------------------ progress
// { counts: { dog: 2 }, last: { blackHole: <ms> }, endings: { blackHole: ["yarn"] } }

function progress(raw) {
  var p = raw && typeof raw === "object" ? raw : {}
  return { counts: Object.assign({}, p.counts || {}), last: Object.assign({}, p.last || {}),
           endings: Object.assign({}, p.endings || {}) }
}

// Something counted happened (a click on the dog: "dog").
function bump(p, key) {
  var out = progress(p)
  out.counts[key] = (Number(out.counts[key]) || 0) + 1
  return out
}

// Whether a story's conditions are met: every count reached, and not too
// soon after it last ran (nowMs, in milliseconds).
function ready(story, p, nowMs) {
  if (!story) return false
  p = progress(p)
  var last = Number(p.last[story.id]) || 0
  if (last && nowMs - last < (Number(story.cooldown) || 0) * 1000) return false
  var need = (story.unlock && story.unlock.clicks) || {}
  for (var k in need) if ((Number(p.counts[k]) || 0) < need[k]) return false
  return true
}

// The first story unlocked by clicks whose conditions are met, or "".
// zones: { island: true, ... } where a story can play now.
function nextReady(p, nowMs, zones) {
  for (var i = 0; i < STORIES.length; i++) {
    var s = STORIES[i]
    if (!s.unlock || !s.unlock.clicks || (zones && !zones[s.zone || "island"])) continue
    if (ready(s, p, nowMs)) return s.id
  }
  return ""
}

// A chance story for this turn, or "": with probability CHANCE, one of
// those ready (cooldown over) in a zone that shows, picked by `roll` 0..1.
function byChance(p, nowMs, zones, roll, pickRoll) {
  if (roll >= CHANCE) return ""
  var list = STORIES.filter(function(s) {
    return s.unlock && s.unlock.chance && (!zones || zones[s.zone || "island"]) && ready(s, p, nowMs)
  })
  return list.length ? list[Math.min(list.length - 1, Math.floor((pickRoll || 0) * list.length))].id : ""
}

// A story started: its counts start over and the cooldown runs from now.
function begin(p, id, nowMs) {
  var out = progress(p), story = get(id)
  var need = (story && story.unlock && story.unlock.clicks) || {}
  for (var k in need) out.counts[k] = 0
  out.last[id] = nowMs
  return out
}

// An ending reached ("" is none: the story was missed).
function finish(p, id, ending) {
  var out = progress(p)
  if (!ending) return out
  var list = (out.endings[id] || []).slice()
  if (list.indexOf(ending) < 0) list.push(ending)
  out.endings[id] = list
  return out
}

// "found/total" for each story, for the IPC listing.
function summary(p) {
  p = progress(p)
  return STORIES.map(function(s) {
    return s.id + " " + (p.endings[s.id] || []).length + "/" + s.endings.length
  }).join("\n")
}

// ------------------------------------------------------------ waiting

// The episode time to draw while waiting `since` seconds: the loop, again
// and again.
function loopTime(wait, since) {
  var a = wait.loop ? wait.loop[0] : wait.at, b = wait.loop ? wait.loop[1] : wait.at
  if (b <= a) return a
  return a + (Math.max(0, since) % (b - a))
}

// What a wait asks for: "click", "drag" or "choose".
function action(wait) {
  return !wait ? "" : wait.drag ? "drag" : wait.choose ? "choose" : wait.mash ? "mash" : wait.click ? "click" : ""
}

// The pull of a drag wait: `pos` slides toward `to` faster and faster,
// from speed[0] to speed[1] px/s over `within` seconds. Returns the new
// position and whether it got there.
function pull(pos, to, wait, since, dt) {
  var sp = (wait.pull && wait.pull.speed) || [10, 40]
  var u = Math.min(1, Math.max(0, since / Math.max(1, wait.within || 10)))
  var v = sp[0] + (sp[1] - sp[0]) * u
  var dx = to.x - pos.x, dy = to.y - pos.y, d = Math.sqrt(dx * dx + dy * dy)
  var step = v * dt
  if (d <= Math.max(18, step)) return { x: to.x, y: to.y, caught: true }
  return { x: pos.x + dx / d * step, y: pos.y + dy / d * step, caught: false }
}

// Whether a drop at `pos` lands in the wait's drop zone (relative to `anchor`).
function dropped(pos, wait, anchor) {
  var z = wait.drop
  if (!z || !anchor) return false
  var dx = pos.x - (anchor.x + (z.x || 0)), dy = pos.y - (anchor.y + (z.y || 0))
  return dx * dx + dy * dy <= (z.r || 120) * (z.r || 120)
}

// The next stage after an outcome ("ok", "timeout", or a chosen character).
function after(story, stageName, outcome) {
  var st = stage(story, stageName)
  return st && st.next && st.next.hasOwnProperty(outcome) ? st.next[outcome] : ""
}

// Problems in the stories, checked against the episodes (tests).
function problems(Episodes) {
  var out = []
  STORIES.forEach(function(s) {
    if (!stage(s, s.start)) out.push(s.id + ": no start stage " + s.start)
    if (["island", "station", "planet"].indexOf(s.zone) < 0) out.push(s.id + ": zone " + s.zone)
    if (!s.unlock || !(s.unlock.clicks || s.unlock.chance)) out.push(s.id + ": never unlocks")
    var ends = []
    for (var name in s.stages) {
      var st = s.stages[name], ep = Episodes.get(st.episode)
      var where = s.id + "." + name
      if (!ep) { out.push(where + ": no episode " + st.episode); continue }
      if (!ep.manual) out.push(where + ": episode " + st.episode + " should be manual")
      if (ep.zone !== s.zone) out.push(where + ": episode " + st.episode + " is not in zone " + s.zone)
      if (st.end !== undefined) {
        if (st.wait || st.next) out.push(where + ": an end stage neither waits nor goes on")
        if (st.end && s.endings.indexOf(st.end) < 0) out.push(where + ": ending " + st.end + " not listed")
        if (st.end) ends.push(st.end)
        continue
      }
      var w = st.wait
      if (!w || !action(w)) { out.push(where + ": waits for nothing"); continue }
      var len = Number(ep.length) || 0
      if (!(w.at >= 0 && w.at <= len)) out.push(where + ": wait.at outside the episode")
      if (w.loop && !(w.loop[0] >= 0 && w.loop[1] <= len && w.loop[0] < w.loop[1])) out.push(where + ": bad loop")
      if (!(w.within > 0)) out.push(where + ": no within")
      if (!w.hint) out.push(where + ": no hint")
      var ids = (ep.actors || []).map(function(a) { return a.id })
      if (w.click && ids.indexOf(w.click) < 0) out.push(where + ": click target " + w.click + " not in " + st.episode)
      if (w.drag && ids.indexOf(w.drag) < 0) out.push(where + ": drag target " + w.drag + " not in " + st.episode)
      if (w.pull && ids.indexOf(w.pull.to) < 0) out.push(where + ": pull target " + w.pull.to + " not in " + st.episode)
      if (w.drag && !w.drop) out.push(where + ": drag without a drop zone")
      if (w.drop && w.drop.on && ids.indexOf(w.drop.on) < 0) out.push(where + ": drop on " + w.drop.on + " not in " + st.episode)
      if (w.mash) {
        if (ids.indexOf(w.mash.target) < 0) out.push(where + ": mash target " + w.mash.target + " not in " + st.episode)
        if (!(w.mash.count > 0)) out.push(where + ": mash without a count")
        if (w.mash.move && ids.indexOf(w.mash.move.actor) < 0) out.push(where + ": mash moves " + w.mash.move.actor + " not in " + st.episode)
      }
      if ((s.zone || "island") !== "island" && w.choose && w.choose.some(function(c) { return CHARACTERS.indexOf(c) >= 0 }))
        out.push(where + ": island characters can only be chosen on the island")
      ;(w.choose || []).forEach(function(c) {
        if (CHARACTERS.indexOf(c) < 0 && ids.indexOf(c) < 0) out.push(where + ": choice " + c + " not in " + st.episode)
        var hide = ep.island && ep.island.hide && ep.island.hide[c]
        if (hide && w.at >= hide[0] && w.at < hide[1]) out.push(where + ": choice " + c + " is hidden while waiting")
      })
      var outs = w.choose ? w.choose.concat(["timeout"]) : ["ok", "timeout"]
      outs.forEach(function(o) {
        var nx = st.next && st.next[o]
        if (!nx || !stage(s, nx)) out.push(where + ": next." + o + " missing")
      })
    }
    s.endings.forEach(function(e) { if (ends.indexOf(e) < 0) out.push(s.id + ": ending " + e + " unreachable") })
  })
  return out
}

if (typeof module !== "undefined")
  module.exports = { STORIES: STORIES, CHARACTERS: CHARACTERS, CHANCE: CHANCE, byChance: byChance, get: get, ids: ids, stage: stage, progress: progress, bump: bump, ready: ready,
    nextReady: nextReady, begin: begin, finish: finish, summary: summary, loopTime: loopTime, action: action,
    pull: pull, dropped: dropped, after: after, problems: problems }
