const { test } = require("node:test")
const assert = require("node:assert/strict")
const path = require("node:path")
const { load, root } = require("./load")
const Memory = load(path.join(root, "memory.js"))

const PROBE = {
  planet: { docs: 34, gb: 65.5, cities: 16 },
  projects: [
    { id: "workbench-hub", name: "Workbench Hub", aliases: ["hub"], language: "python", gb: 0, docs: 11,
      form: "satellite", importance: 45.9 },
    { id: "kua-dev", name: "KUA · desarrollo", language: "javascript", gb: 12.2, docs: 8, form: "moon", importance: 38 },
    { id: "microdrama", name: "Microdrama", status: "paused", language: "python", gb: 40, docs: 1, form: "moon",
      importance: 25 },
    { id: "empty", name: "Vacío", gb: 0, docs: 0, importance: 1 }
  ],
  crew: { codex: [{ model: "gpt-6.2-sol", tokens: 10 }], bad: "x" },
  memories: [{ id: "m1", project: "workbench-hub", document: "workbench-hub/agentes/[codex]fase-1.md" },
             { id: "m2", project: "unknown" }],
  transfers: [
    { id: "w", kind: "write", memory: "m1", project: "workbench-hub" },
    { id: "r", kind: "read", memory: "m1", project: "kua-dev" },
    { id: "bad", kind: "write", memory: "m1", project: "kua-dev" },
    { id: "lost", kind: "read", memory: "m2", project: "kua-dev" }
  ]
}

test("the snapshot keeps projects, crew and valid trips only", () => {
  const data = Memory.snapshot(PROBE)
  assert.equal(data.projects.length, 4)
  assert.equal(data.projects[2].status, "paused")
  assert.equal(data.projects[3].form, "satellite")
  assert.deepEqual(Object.keys(data.crew), ["codex"])
  assert.deepEqual(data.memories.map((m) => m.id), ["m1"])
  assert.deepEqual(data.transfers.map((t) => t.id), ["w", "r"])
  assert.deepEqual(Memory.snapshot(null).projects, [])
})

test("a flight lands at its destination and stays there for the arrival effect", () => {
  const from = { x: 12, y: 34 }
  const to = { x: 56, y: 78 }
  assert.deepEqual(Memory.flight(from, to, 0, 55), from)
  assert.deepEqual(Memory.flight(from, to, 1.3, 55), to)
})

test("a Hub alias resolves to its project folder", () => {
  const projects = [{ id: "asturion", name: "Asturion TUI" }, { id: "workbench-hub", name: "Workbench Hub" },
    { id: "a-theme", name: "A" }, { id: "b-theme", name: "B" }]
  assert.equal(Memory.projectForAlias("asturion", projects).name, "Asturion TUI")
  assert.equal(Memory.projectForAlias("hub", projects).id, "workbench-hub")
  assert.equal(Memory.projectForAlias("theme", projects), null)
  assert.equal(Memory.projectForAlias("", projects), null)
})

test("moons never repeat a project shown by name and by alias", () => {
  const projects = [{ id: "agent-os", name: "Agent OS" }, { id: "asturion", name: "Asturion TUI" },
    { id: "workbench-hub", name: "Workbench Hub" }]
  const plan = Memory.moonPlan(projects, ["asturion", "hub", "lab"], 8)
  assert.deepEqual(plan.map((m) => m.name), ["Asturion TUI", "Workbench Hub", "lab", "Agent OS"])
  assert.deepEqual(plan[1].keys, ["workbench-hub", "hub"])
  assert.equal(Memory.moonPlan(projects, ["asturion", "hub", "lab"], 2).length, 2)
})

test("a project finds its real moon by folder, name or alias", () => {
  const hub = { label: "hub" }, cosmos = { label: "Cosmos" }
  const moons = { hub: hub, Cosmos: cosmos, "omarchy-cosmos": cosmos }
  assert.equal(Memory.moonFor({ id: "workbench-hub", name: "Workbench Hub", aliases: ["hub"] }, moons), hub)
  assert.equal(Memory.moonFor({ id: "omarchy-cosmos", name: "Cosmos", aliases: [] }, moons), cosmos)
  assert.equal(Memory.moonFor({ id: "proxmox", name: "Proxmox homelab" }, moons), null)
})

test("projects orbit by importance, seeded and tinted by language and status", () => {
  const data = Memory.snapshot(PROBE)
  const plan = Memory.memoryMoonPlan(data.projects, ["hub", "lab"], 8)
  assert.deepEqual(plan.map((m) => m.name), ["Workbench Hub", "KUA · desarrollo", "Microdrama", "Vacío", "lab"])
  assert.deepEqual(plan[0].keys, ["workbench-hub", "Workbench Hub", "hub"])
  const hub = plan[0].look, kua = plan[1].look, drama = plan[2].look
  assert.equal(hub.form, "satellite")
  assert.equal(kua.form, "moon")
  assert.equal(hub.tint, Memory.tint("python", "active"))
  assert.notEqual(drama.tint, Memory.tint("python", "active"))  // paused fades it
  assert.ok(kua.R > hub.R)  // 12 GB is bigger than a few kilobytes
  assert.ok(drama.R <= 9 && hub.R >= 4)
  assert.equal(Memory.moonLook(data.projects[0]).seed, plan[0].look.seed)  // stable seed
  assert.equal(Memory.memoryMoonPlan(data.projects, ["lab"], 2).length, 2)
})

test("cities sit on the planet's disc and grow with data", () => {
  const data = Memory.snapshot(PROBE)
  const list = Memory.cities(data.projects)
  assert.deepEqual(list.map((p) => p.id), ["kua-dev", "microdrama", "workbench-hub"])  // folder order, no empty one
  for (let i = 0; i < 20; i++) {
    const p = Memory.citySlot(i, 20, 250)
    assert.ok(Math.hypot(p.x, p.y) <= 250 * 0.72 + 1e-9)
  }
  assert.ok(Memory.cityExtent(40) > Memory.cityExtent(1))
  const many = Array.from({ length: 20 }, (_, i) => ({ id: "proyecto-" + i, gb: (i % 5) * 3 }))
  const map = Memory.cityMap(many, 250)
  for (let i = 0; i < many.length; i++) {
    const e = Memory.cityExtent(many[i].gb)
    assert.ok(Math.hypot(map[i].x, map[i].y) + e <= 250 * 0.74 + 1e-9, "inside the disc")
    for (let j = 0; j < i; j++) {
      const gap = Math.hypot(map[i].x - map[j].x, map[i].y - map[j].y) - e - Memory.cityExtent(many[j].gb)
      assert.ok(gap > 0, "cities " + i + " and " + j + " do not overlap")
    }
  }
  assert.ok(Memory.cityExtent(40) < 4 * Memory.cityExtent(0.01))  // logarithmic: 4000x the data, about 3x the size
})

test("the planet changes with its population", () => {
  assert.equal(Memory.planetLevel({ docs: 0, gb: 0 }), 0)
  assert.ok(Memory.planetLevel({ docs: 34, gb: 65 }) > Memory.planetLevel({ docs: 4, gb: 1 }))
  assert.equal(Memory.planetLevel({ docs: 100000, gb: 100000 }), 5)
})

test("python and javascript no longer share a yellow", () => {
  assert.notEqual(Memory.tint("python", "active"), Memory.tint("javascript", "active"))
})

test("a city's life grows with documents and work, and fades when paused", () => {
  const base = { docs: 1, status: "active" }
  assert.ok(Memory.cityLife({ docs: 8, status: "active" }) > Memory.cityLife(base))
  assert.ok(Memory.cityLife({ ...base, working: true }) > Memory.cityLife(base))
  assert.ok(Memory.cityLife({ ...base, status: "paused" }) < Memory.cityLife(base))
  assert.ok(Memory.cityLife({ docs: 99, working: true, status: "active" }) <= 1)
  assert.equal(Memory.cityLife(null), 0)
})

test("labels of nearby cities never overlap", () => {
  const items = [
    { x: 0, y: 0, extent: 10, w: 90, h: 12, rank: 0 },
    { x: 20, y: 10, extent: 10, w: 90, h: 12, rank: 1 },
    { x: 10, y: 30, extent: 10, w: 90, h: 12, rank: 2 }
  ]
  const spots = Memory.labelSpots(items)
  const rects = spots.map((s, i) => ({ x: items[i].x + s.dx, y: items[i].y + s.dy, w: 90, h: 12 }))
  for (let i = 0; i < rects.length; i++)
    for (let j = i + 1; j < rects.length; j++) {
      const a = rects[i], b = rects[j]
      assert.ok(!(a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h), `labels ${i} and ${j} overlap`)
    }
  // No name covers another city.
  for (let i = 0; i < rects.length; i++)
    for (let j = 0; j < items.length; j++) {
      if (i === j) continue
      const a = rects[i], e = items[j].extent
      const c = { x: items[j].x - e, y: items[j].y - e * 0.7, w: 2 * e, h: e * 1.4 }
      assert.ok(!(a.x < c.x + c.w && c.x < a.x + a.w && a.y < c.y + c.h && c.y < a.y + a.h), `label ${i} covers city ${j}`)
    }
  // With room below, a city keeps its name there.
  assert.deepEqual(Memory.labelSpots([{ x: 0, y: 0, extent: 10, w: 90, h: 12 }])[0], { dx: -45, dy: 11 })
})

test("sizes read like people write them", () => {
  assert.equal(Memory.sizeText(0), "< 1 MB")
  assert.equal(Memory.sizeText(0.038), "39 MB")
  assert.equal(Memory.sizeText(3.213, ","), "3,2 GB")
  assert.equal(Memory.sizeText(72.15), "72 GB")
  assert.equal(Memory.languageName("cpp"), "C++")
  assert.equal(Memory.languageName("zig"), "zig")
})

test("the city map is fixed: a city keeps its spot as projects come and go", () => {
  const base = ["asturion", "kua-dev", "microdrama", "omarchy-cosmos", "workbench-hub"].map((id) => ({ id, gb: 0.5 }))
  const before = Memory.cityMap(base, 250)
  const more = base.concat([{ id: "zz-nuevo", gb: 2 }])
  const after = Memory.cityMap(more, 250)
  for (let i = 0; i < base.length; i++) assert.deepEqual(after[i], before[i], base[i].id + " did not move")
  const fewer = base.filter((p) => p.id !== "kua-dev")
  const left = Memory.cityMap(fewer, 250)
  for (const p of fewer) assert.deepEqual(left[fewer.indexOf(p)], before[base.indexOf(p)], p.id + " did not move")
})
