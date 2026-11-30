const test = require("node:test")
const assert = require("node:assert")
const path = require("node:path")
const { load, root } = require("./load.js")
const T = load(path.join(root, "travel.js"))

const three = [
  { kind: "planet", x: 960, y: 560, scale: 1, radius: 250 },
  { kind: "castaway", x: 2880, y: 670, scale: 1, radius: 175 },
  { kind: "station", x: 4800, y: 430, scale: 1, radius: 200 }
]
const one = [
  { kind: "castaway", x: 960, y: 670, scale: 1, radius: 175 },
  { kind: "planet", x: 300, y: 320, scale: 0.45, radius: 112 },
  { kind: "station", x: 1610, y: 320, scale: 0.45, radius: 90 }
]

test("a route leaves one place, arcs up and lands at the other", () => {
  const r = T.route(three[2], three[0])
  const a = T.at(r, 0), m = T.at(r, 0.5), b = T.at(r, 1)
  assert.ok(a.x > 4000 && b.x < 1300, "from the station to the planet")
  assert.ok(m.y < Math.min(a.y, b.y), "arcs up")
  assert.ok(m.heading < 0, "heads left")
  assert.ok(a.scale < m.scale && b.scale < m.scale, "small at takeoff and landing")
})

test("towards a companion the ship shrinks", () => {
  const r = T.route(one[0], one[1])
  assert.ok(T.at(r, 0.9).scale < T.at(r, 0.1).scale)
  assert.ok(r.length >= 7 && r.length <= 26)
})

test("runs fly on schedule and only between places that exist", () => {
  let seen = new Set()
  for (let t = 0; t < 600; t += 1) for (const f of T.flying(t, three)) {
    seen.add(f.run.id)
    assert.ok(f.u >= 0 && f.u < 1)
  }
  assert.deepStrictEqual([...seen].sort(), T.RUNS.map(r => r.id).sort())
  const noStation = three.filter(p => p.kind !== "station")
  for (let t = 0; t < 600; t += 5) for (const f of T.flying(t, noStation)) assert.ok(f.run.from !== "station" && f.run.to !== "station")
})

test("a one-off trip flies once", () => {
  const extra = [{ id: "rescue", from: "station", to: "planet", at: 100, art: "shuttle" }]
  const at = t => T.flying(t, three, extra).filter(f => f.run.id === "rescue").length
  assert.strictEqual(at(99), 0)
  assert.strictEqual(at(105), 1)
  assert.strictEqual(at(200), 0)
})
