.pragma library

// The computer in the planet: what system_probe.py reads, turned into the
// planet's own traits. The planet's design (style, colours, rings) is yours
// and travels when you share it; these traits come from whichever computer
// shows it, so the same planet lives differently on each one.
//
// - Disk: the fuller your home disk, the further the polar caps reach
//   ("frozen" data); nearly full, their edge cracks and glows.
// - RAM: memory in use is cloud in the sky: more of it, more clouds.
// - CPU: a busy processor spins the planet faster and brings its big
//   moments (storms, eruptions, geysers) sooner; the aurora already glows
//   with it.

var FULL = 0.9      // from here the disk counts as nearly full
var CAP_STEP = 0.05 // caps move in steps, so the planet is redrawn rarely

function unit(v) {
  v = Number(v)
  return isFinite(v) ? Math.max(0, Math.min(1, v > 1 ? v / 100 : v)) : 0
}

// How far the polar caps reach from each pole, in the planet's latitude
// (0 none .. 1 the equator), for the disk's used share 0..1: a thin cap on
// an empty disk, growing faster as it fills.
function caps(used) {
  used = unit(used)
  var reach = 0.06 + 0.64 * Math.pow(used, 1.5)
  return Math.round(reach / CAP_STEP) * CAP_STEP
}

// Clouds in the sky for the RAM in use 0..1: none when almost idle, up to 10.
function clouds(ram) {
  ram = unit(ram)
  return ram < 0.05 ? 0 : Math.max(1, Math.round(ram * 10))
}

// How much faster the planet turns, 1 (idle) to 3 (flat out).
function spin(cpu) { return 1 + 2 * unit(cpu) }

// The wait between big moments, as a share of the usual: 1 idle, 0.35 busy.
function eventWait(cpu) { return 1 - 0.65 * unit(cpu) }

function level(v) {
  v = unit(v)
  return v >= 0.75 ? "high" : v >= 0.35 ? "mid" : "low"
}

// "952 GB", "1.8 TB": a disk's size the way shops print it.
function size(bytes) {
  bytes = Number(bytes)
  if (!isFinite(bytes) || bytes <= 0) return ""
  var gb = bytes / 1e9
  if (gb >= 1000) return (Math.round(gb / 100) / 10) + " TB"
  return Math.round(gb) + " GB"
}

// Everything the planet takes from the computer, from system_probe.py's
// reading ({ cpu, ram, disk: { used, total } }, percentages). Missing parts
// stay neutral: no reading, no caps.
function traits(reading) {
  reading = reading || {}
  var disk = reading.disk && typeof reading.disk === "object" ? reading.disk : null
  var used = disk ? unit(disk.used) : -1
  return {
    disk: disk ? { used: Math.round(used * 100), size: size(disk.total), caps: caps(used), full: used >= FULL,
                   level: level(used) } : null,
    ram: { used: Math.round(unit(reading.ram) * 100), clouds: clouds(reading.ram), level: level(reading.ram) },
    cpu: { used: Math.round(unit(reading.cpu) * 100), spin: spin(reading.cpu), eventWait: eventWait(reading.cpu),
           level: level(reading.cpu) }
  }
}

// The planet spec the sprite is drawn from: the design plus the disk's caps.
// Only what changes the drawing goes in, so the planet is redrawn only when
// the caps move a step.
function planetSpec(design, t) {
  var out = Object.assign({}, design || {})
  if (t && t.disk) { out.caps = t.disk.caps; out.capsFull = t.disk.full }
  return out
}

if (typeof module !== "undefined") {
  module.exports = { FULL: FULL, caps: caps, clouds: clouds, spin: spin, eventWait: eventWait, level: level, size: size,
    traits: traits, planetSpec: planetSpec }
}
