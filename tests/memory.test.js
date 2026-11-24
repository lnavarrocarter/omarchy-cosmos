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
  assert.ok(Memory.cityExtent(40) < 4 * Memory.cityExtent(0.01))  // logarithmic: 4000x the data, about 3x the size
})

test("the planet changes with its population", () => {
  assert.equal(Memory.planetLevel({ docs: 0, gb: 0 }), 0)
  assert.ok(Memory.planetLevel({ docs: 34, gb: 65 }) > Memory.planetLevel({ docs: 4, gb: 1 }))
  assert.equal(Memory.planetLevel({ docs: 100000, gb: 100000 }), 5)
})
