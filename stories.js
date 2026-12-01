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
//             hint: "story.blackHole.drag" },
//     next: { ok: "saved", timeout: "sucked", cat: "...", astronaut: "..." } }
//   { episode: "bhYarn", end: "yarn" }              // "" ends with no ending (missed)

var STORIES = [
  {
    id: "blackHole",
    title: "El perro y el agujero negro",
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

// The first story whose conditions are met, or "".
function nextReady(p, nowMs) {
  for (var i = 0; i < STORIES.length; i++) if (ready(STORIES[i], p, nowMs)) return STORIES[i].id
  return ""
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
  return !wait ? "" : wait.drag ? "drag" : wait.choose ? "choose" : wait.click ? "click" : ""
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
    var ends = []
    for (var name in s.stages) {
      var st = s.stages[name], ep = Episodes.get(st.episode)
      var where = s.id + "." + name
      if (!ep) { out.push(where + ": no episode " + st.episode); continue }
      if (!ep.manual) out.push(where + ": episode " + st.episode + " should be manual")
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
  module.exports = { STORIES: STORIES, CHARACTERS: CHARACTERS, get: get, ids: ids, stage: stage, progress: progress, bump: bump, ready: ready,
    nextReady: nextReady, begin: begin, finish: finish, summary: summary, loopTime: loopTime, action: action,
    pull: pull, dropped: dropped, after: after, problems: problems }
