.pragma library

// The planet's own life: where a spot of its surface shows on the disc as
// it turns, and the rare big moment each kind of planet has.
//
// Surface coordinates: lon in radians (the same longitude sprites.js
// planetFrame() turns by `spin`), lat from -1 (top) to 1 (bottom) as in
// the sprite. The disc is drawn with radius R on screen.

// The big moment of each style (planetEvent in Cosmos.qml).
var EVENTS = {
  bands: "superstorm", storm: "superstorm", ocean: "hurricane", lava: "eruption",
  ice: "geyser", rocky: "meteors", crystal: "resonance", tech: "overload"
}
// How long each one lasts, in seconds.
var DURATION = {
  superstorm: 16, hurricane: 40, eruption: 22, geyser: 18, meteors: 14, resonance: 12, overload: 14
}

function eventFor(style) { return EVENTS[style] || EVENTS.bands }
function eventLength(kind) { return DURATION[kind] || 16 }

// Where a surface spot shows: x, y from the disc centre and `front`, from 1
// (facing us) to 0 (on the limb); negative means behind the planet.
function project(lon, lat, spin, R) {
  var rel = lon - spin
  // Wrap to -PI..PI so a spot comes back round after a full turn.
  rel = rel - Math.PI * 2 * Math.floor((rel + Math.PI) / (Math.PI * 2))
  var c = Math.sqrt(Math.max(0, 1 - lat * lat))
  return { x: R * c * Math.sin(rel), y: R * lat, front: Math.cos(rel) * c }
}

// The same spot as a point on the sphere seen from the front: what light
// it gets from the unit vector L (daycycle.js planetLight().dir); 1 without.
function lit(p, R, L) {
  if (!L) return 1
  var nx = p.x / R, ny = p.y / R, nz = Math.sqrt(Math.max(0, 1 - nx * nx - ny * ny))
  return Math.max(0, nx * L[0] + ny * L[1] + nz * L[2])
}

// A repeatable 0..1 from a number.
function hash(n) {
  var x = Math.sin(n * 127.1 + 311.7) * 43758.5453
  return x - Math.floor(x)
}

// `count` fixed spots on the surface for a planet seed: vents, beacons,
// sparkles. Kept off the poles and spread round the whole globe.
function spots(seed, count, band) {
  band = band || 0.75
  var out = []
  for (var i = 0; i < count; i++)
    out.push({ lon: (hash(seed * 13 + i * 7.3) * 2 - 1) * Math.PI, lat: (hash(seed * 29 + i * 3.1) * 2 - 1) * band, i: i })
  return out
}

// A planet event that started `age` seconds ago: 0..1 through it, with an
// envelope that rises fast and fades out over the last third.
function envelope(age, length) {
  if (age < 0 || age > length) return 0
  var u = age / length
  return Math.min(1, u * 8) * (u > 0.66 ? (1 - u) / 0.34 : 1)
}

if (typeof module !== "undefined")
  module.exports = { EVENTS: EVENTS, DURATION: DURATION, eventFor: eventFor, eventLength: eventLength,
    project: project, lit: lit, hash: hash, spots: spots, envelope: envelope }
