const test = require("node:test")
const assert = require("node:assert")
const path = require("node:path")
const { load, root } = require("./load.js")
const Fx = load(path.join(root, "planetfx.js"))
const S = load(path.join(root, "sprites.js"))
const L = load(path.join(root, "looks.js"))

test("every planet style has a big moment with a length", () => {
  for (const style of L.STYLES) {
    const kind = Fx.eventFor(style)
    assert.ok(kind, style)
    assert.ok(Fx.eventLength(kind) >= 10, kind)
  }
  assert.strictEqual(Fx.eventFor("plaid"), "superstorm")
})

test("a surface spot turns with the planet and comes back round", () => {
  const a = Fx.project(0, 0, 0, 240)
  assert.ok(Math.abs(a.x) < 1e-9 && a.front === 1, "the centre faces us")
  const b = Fx.project(0.5, 0, 0.5, 240)
  assert.ok(Math.abs(b.x) < 1e-9, "turning by its longitude brings it to the centre")
  assert.ok(Fx.project(Math.PI, 0, 0, 240).front < 0, "the far side is hidden")
  const c = Fx.project(0.3, 0.2, Math.PI * 2, 240), d = Fx.project(0.3, 0.2, 0, 240)
  assert.ok(Math.abs(c.x - d.x) < 1e-6 && Math.abs(c.y - d.y) < 1e-6, "a full turn")
  assert.ok(Fx.project(0, 0.9, 0, 240).front < Fx.project(0, 0, 0, 240).front, "towards the pole is nearer the limb")
})

test("the event envelope rises, holds and fades", () => {
  assert.strictEqual(Fx.envelope(-1, 10), 0)
  assert.strictEqual(Fx.envelope(11, 10), 0)
  assert.strictEqual(Fx.envelope(5, 10), 1)
  assert.ok(Fx.envelope(9, 10) < 0.5)
})

test("spots stay off the poles and are repeatable", () => {
  const a = Fx.spots(7, 10, 0.7), b = Fx.spots(7, 10, 0.7)
  assert.deepStrictEqual(a, b)
  for (const s of a) assert.ok(Math.abs(s.lat) <= 0.7 && Math.abs(s.lon) <= Math.PI)
})

test("the planet turns: a frame per spin, the rings stay put", () => {
  for (const preset of ["ringed", "ocean", "forge"]) {
    const rig = S.planetRig(80, L.planet({ preset }), null, false)
    const a = S.planetFrame(rig, 0), b = S.planetFrame(rig, 0.3), c = S.planetFrame(rig, 0)
    assert.deepStrictEqual(a.data, c.data, preset + ": back to the same face")
    let moved = 0, ring = 0
    for (let i = 0; i < a.data.length; i += 4) {
      if (a.data[i + 3] === 255 && a.data[i] !== b.data[i]) moved++
      if (a.data[i + 3] === 230 && (a.data[i] !== b.data[i] || b.data[i + 3] !== 230)) ring++
    }
    assert.ok(moved > 500, preset + ": the surface moved")
    assert.strictEqual(ring, 0, preset + ": rings do not turn")
  }
})

test("planet() at spin 0 is the classic face from a rig", () => {
  const spec = L.planet({ preset: "lava" })
  assert.deepStrictEqual(S.planet(80, 0, spec).data, S.planetFrame(S.planetRig(80, spec), 0).data)
})

test("every feature draws on every style, and the character changes the picture", () => {
  const plain = S.planet(40, 0, L.planet({ preset: "desert" }))
  for (const style of L.STYLES || ["bands", "storm", "ice", "lava", "ocean", "rocky", "crystal", "tech"]) {
    const spec = L.planet({ style, colors: ["#223344", "#8899aa", "#ccddee", "#ffeecc", "#ff8844", "#ffffff"],
      features: ["craters", "rift", "volcanoes"], terrain: 2, swirl: 0.7, haze: 1, rings: true, ringTilt: 0.6,
      ringOpen: 0.55, ringWidth: 1.6 })
    const f = S.planet(40, 0, spec)
    assert.ok(f.w > 0 && f.h > 0 && f.data.length === f.w * f.h * 4, style)
    const g = S.planet(40, 0, Object.assign({}, spec, { features: ["cities", "storms"] }), null, false, 1.3)
    assert.ok(g.data.length > 0)
  }
  const desert = L.planet({ preset: "desert" })
  const marked = S.planet(40, 0, Object.assign({}, desert, { features: ["craters", "rift"] }))
  assert.notDeepStrictEqual(marked.data, plain.data)
  const hazy = S.planet(40, 0, Object.assign({}, desert, { haze: 1 }))
  assert.ok(hazy.w > plain.w, "a thick atmosphere needs room around the disc")
})
