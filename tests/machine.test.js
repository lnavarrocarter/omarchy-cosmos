const test = require("node:test")
const assert = require("node:assert")
const { load, root } = require("./load.js")

const M = load(root + "/machine.js")

test("caps grow as the disk fills, in steps", () => {
  assert.ok(M.caps(0) > 0 && M.caps(0) <= 0.1)
  const half = M.caps(43), full = M.caps(95)
  assert.ok(M.caps(0) < half && half < full, `${M.caps(0)} ${half} ${full}`)
  assert.ok(full <= 0.7)
  assert.strictEqual(Math.round(half / 0.05) * 0.05, half)
  assert.strictEqual(M.caps(0.43), half, "a share or a percentage")
  assert.strictEqual(M.caps("garbage"), M.caps(0))
})

test("RAM is clouds, CPU is spin and sooner big moments", () => {
  assert.strictEqual(M.clouds(2), 0)
  assert.strictEqual(M.clouds(35), 4)
  assert.strictEqual(M.clouds(100), 10)
  assert.strictEqual(M.spin(0), 1)
  assert.strictEqual(M.spin(100), 3)
  assert.strictEqual(M.eventWait(0), 1)
  assert.ok(Math.abs(M.eventWait(100) - 0.35) < 1e-9)
})

test("disk sizes read like a shop's", () => {
  assert.strictEqual(M.size(1022042832896), "1 TB")
  assert.strictEqual(M.size(512e9), "512 GB")
  assert.strictEqual(M.size(1.8e12), "1.8 TB")
  assert.strictEqual(M.size(0), "")
})

test("traits from a reading, neutral without a disk", () => {
  const t = M.traits({ cpu: 12.9, ram: 35.1, disk: { used: 92, total: 512e9 } })
  assert.strictEqual(t.disk.full, true)
  assert.strictEqual(t.disk.used, 92)
  assert.strictEqual(t.disk.size, "512 GB")
  assert.strictEqual(t.disk.level, "high")
  assert.strictEqual(t.ram.clouds, 4)
  assert.strictEqual(t.cpu.level, "low")
  assert.strictEqual(M.traits({ cpu: 1 }).disk, null)
})

test("the drawn spec is the design plus the caps, the design untouched", () => {
  const design = { style: "ocean", colors: ["#000000"] }
  const spec = M.planetSpec(design, M.traits({ disk: { used: 50, total: 1e12 } }))
  assert.strictEqual(spec.style, "ocean")
  assert.strictEqual(spec.caps, M.caps(50))
  assert.strictEqual(spec.capsFull, false)
  assert.ok(!("caps" in design))
  assert.deepStrictEqual(M.planetSpec(design, M.traits({})), design)
})
