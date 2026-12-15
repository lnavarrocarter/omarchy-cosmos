.pragma library

// How Cosmos looks: character colours, the planet and the castaway's home.
// config.json `look` is merged over DEFAULT and every value is checked here,
// so a typo, or a planet made up by a model, can never break the scene.

var HEX = /^#[0-9a-fA-F]{6}$/

var DEFAULT = {
  astronaut: { suit: "#eef0f7", visor: "#58c8ff", accent: "#ff9447" },
  cat: { fur: "#f2a541", stripes: "#b86d1f" },
  dog: { fur: "#e9cf93", spots: "#8a5a35", collar: "#e2524a" },
  shuttle: { hull: "#eef0f7", stripe: "#e2524a" },
  ships: { claude: "", codex: "", copilot: "", local: "" },
  planet: { preset: "ringed" },
  home: "island",
  station: "classic"
}

// The station models (stationlife.js has their docks and spacewalk spots).
var STATIONS = ["classic", "torus", "spire", "citadel"]

// Ship shapes (sprites.js SHIPS) an agent can be given in look.shipKinds.
var SHIP_KINDS = ["fighter", "hauler", "solar", "needle", "saucer", "pod", "wing"]
var AGENT_ID = /^[a-z0-9][a-z0-9_-]{0,31}$/
var MAX_AGENT_LOOKS = 48

// Planet styles the generator knows. "bands" is a gas giant; the others are
// solid worlds drawn from 2D noise.
var STYLES = ["bands", "storm", "ice", "lava", "ocean", "rocky", "crystal", "tech"]

// A planet's character, beyond its style and colours (all optional; left
// out, the planet looks as it always did):
// - terrain 0.5-2.5: the size of its features, from huge continents and wide
//   bands (low) to archipelagos and fine stripes (high);
// - swirl 0-1: how turbulent the surface is, calm to boiling;
// - haze 0-1: a thick atmosphere glowing around it, in the rim colour;
// - ringTilt -0.7-0.7, ringOpen 0.12-0.6, ringWidth 0.5-1.6: how the rings
//   lean, how open we see them and how wide they are;
// - features, up to 3: marks of its own;
// - mood: how it moves (calm, lively, wild);
// - lore: one line about it, in the user's words.
var FEATURES = ["craters", "volcanoes", "rift", "cities", "storms", "aurora", "moonlet"]
var MOODS = ["calm", "lively", "wild"]
var MAX_LORE = 140

var PLANETS = {
  ringed: { name: "Ringed giant", style: "bands", rings: true,
    colors: ["#d98e5a", "#f1d3a1", "#b5653f", "#e8b980", "#8c4a3a", "#f0c48c"],
    ringColors: ["#cdbb9a", "#a8956f", "#e4d6b6"], rim: "#ffb27a" },
  storm: { name: "Storm giant", style: "storm", rings: false,
    colors: ["#c99a6b", "#ead2b0", "#a8673f", "#dcb48a", "#b37a52"], spot: "#c2453a", rim: "#ffcf9e" },
  amethyst: { name: "Amethyst giant", style: "bands", rings: true,
    colors: ["#6c4bd1", "#a98bff", "#4a2f9a", "#c9b6ff", "#7f5ae6"],
    ringColors: ["#9fe3ff", "#6fb4d6", "#d6f4ff"], rim: "#c9a6ff" },
  ice: { name: "Ice world", style: "ice", rings: true,
    colors: ["#e8f8ff", "#b7e4f7", "#7fb8dd", "#ffffff"], ringColors: ["#cfefff", "#9ccbe6"], rim: "#bfefff" },
  lava: { name: "Lava world", style: "lava", rings: false,
    colors: ["#2b1d24", "#4a2a2a", "#ff6b2b", "#ffd65a"], rim: "#ff7a3a" },
  ocean: { name: "Ocean world", style: "ocean", rings: false,
    colors: ["#1f5fa8", "#2f86c9", "#3fae6a", "#e9cf93", "#ffffff"], rim: "#9fe3ff" },
  desert: { name: "Desert world", style: "rocky", rings: false,
    colors: ["#c8643c", "#e08a52", "#9a4430", "#f0b07a"], rim: "#ffb27a" },
  toxic: { name: "Toxic giant", style: "bands", rings: true,
    colors: ["#3fae6a", "#9be37a", "#2a7a4a", "#d6f58a", "#5fc46e"],
    ringColors: ["#e9f5a0", "#a7c96a"], rim: "#c6ff9e" },
  crystal: { name: "Crystal world", style: "crystal", rings: true,
    colors: ["#2a3a6a", "#58c8ff", "#9b6bff", "#d6f4ff"], ringColors: ["#ff6ad5", "#9b6bff"], rim: "#7df9ff" },
  // A machine world. colors: plate, seam, ocean, shallows, fissure, city
  // lights; ringColors: rails, deck, running lights. Comes with its own
  // orbit (orbital.js): stations, motherships, scrap, an elevator, turrets.
  forge: { name: "Broken Forge", style: "tech", rings: true,
    colors: ["#5a6478", "#2e3446", "#1a6f8a", "#36b5c9", "#ff9447", "#7df9ff"],
    ringColors: ["#9aa3ba", "#5f6784", "#58c8ff"], rim: "#9fd8ff" }
}

// Where the astronaut, the cat and the dog live. Every home keeps the same
// spots (dog, astronaut, fire, cat, jar) so episodes still fit; `left` and
// `right` are the landmarks in the palm's and the tent's places. `curve` is
// the radius (in art pixels) of a round home the characters stand around;
// `radius`/`solidDy` the circle drifting rocks bounce off (default: the dome).
var HOMES = ["island", "planetoid", "castle", "ship"]
var HOME_LAYOUT = {
  island: { left: "palm", right: "tent", dome: true, curve: 0, sways: true },
  planetoid: { left: "tree", right: "hut", dome: false, curve: 56, sways: true, radius: 228, solidDy: 184 },
  castle: { left: "tower", right: "keep", dome: true, curve: 0, sways: false },
  ship: { left: "antenna", right: "cockpit", dome: true, curve: 0, sways: false }
}

// Where the ground is at x (pixels from the home's left edge, 384 wide):
// how far it drops below the flat line, and how much it leans (degrees).
function ground(home, x) {
  var L = HOME_LAYOUT[home] || HOME_LAYOUT.island
  if (!L.curve) return { dy: 0, rot: 0 }
  var c = Math.max(-L.curve * 0.95, Math.min(L.curve * 0.95, (x - 192) / 4))
  return { dy: (L.curve - Math.sqrt(L.curve * L.curve - c * c)) * 4, rot: Math.asin(c / L.curve) * 180 / Math.PI }
}

function isHex(v) { return typeof v === "string" && HEX.test(v) }

function colorOr(v, fallback) { return isHex(v) ? v.toLowerCase() : fallback }

function colorList(v, fallback, min, max) {
  if (!Array.isArray(v)) return fallback.slice()
  var out = []
  for (var i = 0; i < v.length && out.length < max; i++) if (isHex(v[i])) out.push(v[i].toLowerCase())
  return out.length >= min ? out : fallback.slice()
}

function group(user, def) {
  var out = {}
  for (var k in def) out[k] = def[k] === "" ? (isHex(user && user[k]) ? user[k].toLowerCase() : "") : colorOr(user && user[k], def[k])
  return out
}

// Ship colours: the core four always (blank = their own colour), plus any
// other agent id (omarchy.agents) with a valid colour.
function shipColors(user) {
  var out = group(user, DEFAULT.ships)
  var n = 0
  for (var k in (user && typeof user === "object" ? user : {})) {
    if (k in out || !AGENT_ID.test(k) || !isHex(user[k]) || n >= MAX_AGENT_LOOKS) continue
    out[k] = user[k].toLowerCase()
    n++
  }
  return out
}

// Ship shapes chosen per agent; anything unknown is dropped (fleet.js picks).
function shipKinds(user) {
  var out = {}
  var n = 0
  for (var k in (user && typeof user === "object" ? user : {})) {
    if (!AGENT_ID.test(k) || SHIP_KINDS.indexOf(user[k]) < 0 || n >= MAX_AGENT_LOOKS) continue
    out[k] = user[k]
    n++
  }
  return out
}

// The first preset drawn in a style: what a custom planet borrows from.
function styleBase(style) {
  for (var k in PLANETS) if (PLANETS[k].style === style) return PLANETS[k]
  return null
}

// A planet spec from a preset name, a full custom spec, or both (the
// custom values override the preset's).
function planet(p) {
  p = p && typeof p === "object" ? p : {}
  var base = PLANETS[p.preset] || styleBase(p.style) || PLANETS.ringed
  var style = STYLES.indexOf(p.style) >= 0 ? p.style : base.style
  return {
    preset: PLANETS[p.preset] ? p.preset : (p.colors || p.style ? "custom" : "ringed"),
    name: typeof p.name === "string" && p.name.trim() ? p.name.trim().slice(0, 40) : base.name,
    style: style,
    colors: colorList(p.colors, base.colors, 2, 8),
    rings: typeof p.rings === "boolean" ? p.rings : !!base.rings,
    ringColors: colorList(p.ringColors, base.ringColors || ["#cdbb9a", "#a8956f", "#e4d6b6"], 1, 4),
    spot: colorOr(p.spot, base.spot || "#c2453a"),
    rim: colorOr(p.rim, base.rim || "#ffb27a"),
    seed: Math.abs(Math.round(Number(p.seed) || 0)) % 1000,
    terrain: range(p.terrain, 0.5, 2.5, base.terrain || 1),
    swirl: range(p.swirl, 0, 1, base.swirl || 0),
    haze: range(p.haze, 0, 1, base.haze || 0),
    ringTilt: range(p.ringTilt, -0.7, 0.7, base.ringTilt !== undefined ? base.ringTilt : -0.2),
    ringOpen: range(p.ringOpen, 0.12, 0.6, base.ringOpen || 0.3),
    ringWidth: range(p.ringWidth, 0.5, 1.6, base.ringWidth || 1),
    features: features(p.features),
    mood: MOODS.indexOf(p.mood) >= 0 ? p.mood : "lively",
    lore: lore(p.lore)
  }
}

// A number kept within lo..hi, rounded to hundredths; else the fallback.
function range(v, lo, hi, fallback) {
  if (typeof v !== "number" && typeof v !== "string") return fallback
  v = typeof v === "string" && v.trim() === "" ? NaN : Number(v)
  if (!isFinite(v)) return fallback
  return Math.round(Math.max(lo, Math.min(hi, v)) * 100) / 100
}

// How fast a planet of this mood lives: its clouds, its turn, its big moments.
function pace(mood) { return mood === "calm" ? 0.55 : mood === "wild" ? 1.8 : 1 }

function features(v) {
  var out = []
  for (var i = 0; Array.isArray(v) && i < v.length && out.length < 3; i++)
    if (FEATURES.indexOf(v[i]) >= 0 && out.indexOf(v[i]) < 0) out.push(v[i])
  return out
}

// One line of plain text: no markup, no control characters.
function lore(v) {
  if (typeof v !== "string") return ""
  return v.replace(/[\x00-\x1f\x7f]/g, " ").replace(/[<>&"`]/g, "").replace(/\s+/g, " ").trim().slice(0, MAX_LORE)
}

// ---------------------------------------------------------------- sharing

// A planet as a short code to paste anywhere: "cosmos-planet:1:" and its
// design (never the computer's traits, which each computer adds) as UTF-8
// JSON in URL-safe base64. Pasted back, it goes through planet() like any
// other spec, so a code can never carry more than a planet.
var CODE = "cosmos-planet:1:"
var B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
var MAX_GALLERY = 12

function utf8(text) {
  var out = []
  for (var i = 0; i < text.length; i++) {
    var c = text.codePointAt(i)
    if (c > 0xffff) i++
    if (c < 0x80) out.push(c)
    else if (c < 0x800) out.push(0xc0 | c >> 6, 0x80 | c & 63)
    else if (c < 0x10000) out.push(0xe0 | c >> 12, 0x80 | c >> 6 & 63, 0x80 | c & 63)
    else out.push(0xf0 | c >> 18, 0x80 | c >> 12 & 63, 0x80 | c >> 6 & 63, 0x80 | c & 63)
  }
  return out
}

function fromUtf8(bytes) {
  var out = ""
  for (var i = 0; i < bytes.length;) {
    var b = bytes[i++], c
    if (b < 0x80) c = b
    else if (b >= 0xf0) { c = (b & 7) << 18 | (bytes[i++] & 63) << 12 | (bytes[i++] & 63) << 6 | bytes[i++] & 63 }
    else if (b >= 0xe0) { c = (b & 15) << 12 | (bytes[i++] & 63) << 6 | bytes[i++] & 63 }
    else c = (b & 31) << 6 | bytes[i++] & 63
    out += String.fromCodePoint(c)
  }
  return out
}

function b64(bytes) {
  var out = ""
  for (var i = 0; i < bytes.length; i += 3) {
    var n = bytes[i] << 16 | (bytes[i + 1] || 0) << 8 | (bytes[i + 2] || 0)
    out += B64[n >> 18 & 63] + B64[n >> 12 & 63]
    if (i + 1 < bytes.length) out += B64[n >> 6 & 63]
    if (i + 2 < bytes.length) out += B64[n & 63]
  }
  return out
}

function unb64(text) {
  var bytes = [], bits = 0, n = 0
  for (var i = 0; i < text.length; i++) {
    var v = B64.indexOf(text[i])
    if (v < 0) return null
    n = n << 6 | v; bits += 6
    if (bits >= 8) { bits -= 8; bytes.push(n >> bits & 255) }
  }
  return bytes
}

// Just the design, in a fixed order, so the same planet gives the same code.
function design(p) {
  p = planet(p)
  return { name: p.name, style: p.style, colors: p.colors, rings: p.rings, ringColors: p.ringColors, spot: p.spot,
           rim: p.rim, seed: p.seed, terrain: p.terrain, swirl: p.swirl, haze: p.haze, ringTilt: p.ringTilt,
           ringOpen: p.ringOpen, ringWidth: p.ringWidth, features: p.features, mood: p.mood, lore: p.lore }
}

function planetCode(p) { return CODE + b64(utf8(JSON.stringify(design(p)))) }

// The planet in a pasted code (spaces and line breaks around it are fine),
// or null when it is not one.
function planetFromCode(text) {
  text = String(text || "").replace(/\s+/g, "")
  if (text.indexOf(CODE) !== 0 || text.length > 2048) return null
  var bytes = unb64(text.slice(CODE.length))
  if (!bytes) return null
  var value
  try { value = JSON.parse(fromUtf8(bytes)) } catch (e) { return null }
  if (!value || typeof value !== "object" || STYLES.indexOf(value.style) < 0) return null
  var out = planet(value)
  out.preset = "custom"
  return out
}

// Saved planets: designs only, newest first, no two the same, at most 12.
function gallery(list) {
  var out = [], seen = {}
  for (var i = 0; Array.isArray(list) && i < list.length && out.length < MAX_GALLERY; i++) {
    if (!list[i] || typeof list[i] !== "object" || STYLES.indexOf(list[i].style) < 0) continue
    var d = design(list[i]), key = JSON.stringify(d)
    if (seen[key]) continue
    seen[key] = true
    out.push(d)
  }
  return out
}

function galleryAdd(list, p) { return gallery([design(p)].concat(Array.isArray(list) ? list : [])) }

function galleryRemove(list, index) {
  var out = gallery(list)
  out.splice(index, 1)
  return out
}

function normalize(look) {
  look = look && typeof look === "object" ? look : {}
  return {
    astronaut: group(look.astronaut, DEFAULT.astronaut),
    cat: group(look.cat, DEFAULT.cat),
    dog: group(look.dog, DEFAULT.dog),
    shuttle: group(look.shuttle, DEFAULT.shuttle),
    ships: shipColors(look.ships),
    shipKinds: shipKinds(look.shipKinds),
    planet: planet(look.planet),
    home: HOMES.indexOf(look.home) >= 0 ? look.home : "island",
    station: STATIONS.indexOf(look.station) >= 0 ? look.station : "classic"
  }
}

// Darker / lighter shade of a colour, for the second tone of a sprite.
function shade(c, k) {
  var n = parseInt(c.slice(1), 16), r = n >> 16, g = (n >> 8) & 255, b = n & 255
  var t = k < 0 ? [20, 16, 40] : [255, 255, 255], a = Math.abs(k)
  function ch(v, w) { var x = Math.round(v + (w - v) * a); return (x < 16 ? "0" : "") + x.toString(16) }
  return "#" + ch(r, t[0]) + ch(g, t[1]) + ch(b, t[2])
}

// Palette letters each character's art uses (see sprites.js).
function palettes(look) {
  var L = normalize(look)
  return {
    astronaut: { W: L.astronaut.suit, G: shade(L.astronaut.suit, -0.3), V: L.astronaut.visor,
      D: shade(L.astronaut.visor, -0.55), O: L.astronaut.accent },
    cat: { C: L.cat.fur, c: L.cat.stripes },
    dog: { S: L.dog.fur, T: L.dog.spots, R: L.dog.collar },
    shuttle: { W: L.shuttle.hull, R: L.shuttle.stripe }
  }
}

if (typeof module !== "undefined")
  module.exports = { DEFAULT: DEFAULT, SHIP_KINDS: SHIP_KINDS, STYLES: STYLES, STATIONS: STATIONS, PLANETS: PLANETS, HOMES: HOMES, HOME_LAYOUT: HOME_LAYOUT, ground: ground, isHex: isHex,
    normalize: normalize, planet: planet, palettes: palettes, shade: shade, design: design, planetCode: planetCode,
    planetFromCode: planetFromCode, gallery: gallery, galleryAdd: galleryAdd, galleryRemove: galleryRemove,
    MAX_GALLERY: MAX_GALLERY, FEATURES: FEATURES, MOODS: MOODS, pace: pace }
