.pragma library

// Ships that travel between the places (planet, castaway's home, station),
// across monitors or, on one screen, between the main place and its
// companions. Pure geometry and timing; Couriers.qml draws them.

// The regular runs: from, to, how often (s), when in the cycle, and the art.
// One-way: each ship flies in, lands, and the next run is another ship.
var RUNS = [
  { id: "supply", from: "station", to: "planet", period: 75, offset: 6, art: "shuttle" },
  { id: "drop", from: "station", to: "castaway", period: 110, offset: 52, art: "shuttle" },
  { id: "launch", from: "planet", to: "station", period: 95, offset: 30, art: "rocket" },
  { id: "visit", from: "castaway", to: "planet", period: 140, offset: 88, art: "shuttle" }
]

// Seconds a run takes: longer the further it goes, within limits.
function duration(a, b) {
  var d = Math.hypot(b.x - a.x, b.y - a.y)
  return Math.max(7, Math.min(26, d / 260))
}

// A route between two attractors ({ x, y, scale, radius }): it leaves from
// the edge of one and arrives at the edge of the other, arcing up.
function route(a, b) {
  var dx = b.x - a.x, dy = b.y - a.y
  var d = Math.max(1, Math.hypot(dx, dy))
  var ux = dx / d, uy = dy / d
  var ra = (a.radius || 150) * 0.9, rb = (b.radius || 150) * 0.9
  var sx = a.x + ux * ra, sy = a.y + uy * ra - ra * 0.3
  var ex = b.x - ux * rb, ey = b.y - uy * rb - rb * 0.3
  var lift = Math.min(420, 80 + d * 0.18)
  return { sx: sx, sy: sy, ex: ex, ey: ey, cx: (sx + ex) / 2, cy: Math.min(sy, ey) - lift,
           sa: a.scale || 1, sb: b.scale || 1, length: duration(a, b) }
}

function smooth(u) { return u * u * (3 - 2 * u) }

// Where a ship is `u` (0..1) of the way along: x, y, scale and heading
// (dx of travel, to face the right way).
function at(r, u) {
  u = Math.max(0, Math.min(1, u))
  var v = smooth(u)
  var i = 1 - v
  var x = i * i * r.sx + 2 * i * v * r.cx + v * v * r.ex
  var y = i * i * r.sy + 2 * i * v * r.cy + v * v * r.ey
  var hx = 2 * i * (r.cx - r.sx) + 2 * v * (r.ex - r.cx)
  // Grow from a takeoff, shrink into a landing; companions are smaller.
  var size = r.sa + (r.sb - r.sa) * v
  var dock = Math.min(1, u * 6, (1 - u) * 6)
  return { x: x, y: y, scale: size * (0.45 + 0.55 * dock), heading: hx }
}

// Which runs are flying at time t over these places: [{ run, route, u }].
// `extra` adds one-off trips: [{ id, from, to, at, art }].
function flying(t, places, extra) {
  var byKind = ({})
  for (var i = 0; i < places.length; i++) {
    var p = places[i]
    // The biggest of a kind is the one ships go to.
    if (!byKind[p.kind] || (p.scale || 1) > (byKind[p.kind].scale || 1)) byKind[p.kind] = p
  }
  var out = []
  for (var k = 0; k < RUNS.length; k++) {
    var run = RUNS[k], a = byKind[run.from], b = byKind[run.to]
    if (!a || !b) continue
    var r = route(a, b)
    var into = (t + run.offset) % run.period
    if (into < r.length) out.push({ run: run, route: r, u: into / r.length, n: Math.floor((t + run.offset) / run.period) })
  }
  for (var e = 0; e < (extra || []).length; e++) {
    var x = extra[e], fa = byKind[x.from], fb = byKind[x.to]
    if (!fa || !fb) continue
    var rx = route(fa, fb)
    var age = t - x.at
    if (age >= 0 && age < rx.length) out.push({ run: x, route: rx, u: age / rx.length, n: 0 })
  }
  return out
}

if (typeof module !== "undefined")
  module.exports = { RUNS: RUNS, duration: duration, route: route, at: at, flying: flying }
