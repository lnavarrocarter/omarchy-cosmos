// Run with: node --test tests/
const test = require("node:test")
const assert = require("node:assert")
const fs = require("node:fs")
const path = require("node:path")

const src = fs.readFileSync(path.join(__dirname, "..", "fleet.js"), "utf8").replace(/^\.pragma library\s*/, "")
const mod = { exports: {} }
new Function("module", src)(mod)
const F = mod.exports

const world = { width: 6480, height: 1080 }
const attractors = [
  { kind: "planet", x: 960, y: 560 },
  { kind: "castaway", x: 3240, y: 670 },
  { kind: "station", x: 5520, y: 432 },
]
const ctx = F.layout(world, attractors)
const wd = (d) => { d = ((d % world.width) + world.width) % world.width; return d > world.width / 2 ? d - world.width : d }
const fleet = (tasks, agents = {}, time = 1000) => ({ time, agents, hub: { tasks } })

test("pads sit at the station, one per agent", () => {
  assert.deepStrictEqual(Object.keys(ctx.pads), F.AGENTS)
  // Centred on the station by what they draw (tank on the left, pad on the right).
  for (const a of F.AGENTS) assert.ok(Math.abs(ctx.pads[a].x - 5520) <= 700)
})

test("a running Hub task sends that engine's ship on a mission", () => {
  let ships = F.update({}, fleet([]), ctx, 0, 120)
  assert.strictEqual(ships.claude.mode, "docked")
  ships = F.update(ships, fleet([{ id: "t1", status: "running", engine: "claude" }]), ctx, 10, 120)
  assert.strictEqual(ships.claude.mode, "mission")
  assert.strictEqual(ships.codex.mode, "docked")
  // It starts where it was docked, then reaches the planet's orbit.
  const start = F.position(ships.claude, ctx, 10, 0)
  assert.ok(Math.abs(start.x - ctx.pads.claude.x) < 1)
  const orbit = F.position(ships.claude, ctx, 10 + F.TRANSIT + 30, 0)
  assert.ok(Math.hypot(wd(orbit.x - 960), (orbit.y - 560) / 0.6) < 340)
})

test("finishing returns home with cargo, failure with smoke", () => {
  let ships = F.update({}, fleet([{ id: "t1", status: "running", engine: "codex" }]), ctx, 0, 120)
  ships = F.update(ships, fleet([{ id: "t1", status: "completed", engine: "codex" }]), ctx, 40, 120)
  assert.strictEqual(ships.codex.mode, "inbound")
  assert.ok(F.position(ships.codex, ctx, 45, 1).cargo)
  ships = F.update(ships, fleet([]), ctx, 40 + F.INBOUND + 1, 120)
  assert.strictEqual(ships.codex.mode, "docked")

  let s2 = F.update({}, fleet([{ id: "t2", status: "running", engine: "copilot" }]), ctx, 0, 120)
  s2 = F.update(s2, fleet([{ id: "t2", status: "failed", engine: "copilot" }]), ctx, 20, 120)
  assert.ok(F.position(s2.copilot, ctx, 22, 2).smoke)
})

test("transitions start from the ship's current position (no jumps)", () => {
  let ships = F.update({}, fleet([{ id: "t1", status: "running", engine: "local" }]), ctx, 0, 120)
  const before = F.position(ships.local, ctx, 30, 3)
  ships = F.update(ships, fleet([{ id: "t1", status: "completed", engine: "local" }]), ctx, 30, 120)
  const after = F.position(ships.local, ctx, 30, 3)
  assert.ok(Math.hypot(before.x - after.x, before.y - after.y) < 1)
})

test("needs_input hovers with a beacon; queued warms up on the pad", () => {
  const ships = F.update({}, fleet([
    { id: "a", status: "needs_input", engine: "claude" },
    { id: "b", status: "queued", engine: "codex" },
  ]), ctx, 0, 120)
  assert.strictEqual(ships.claude.mode, "waiting")
  assert.ok(F.position(ships.claude, ctx, 30, 0).beacon)
  assert.strictEqual(ships.codex.mode, "warmup")
})

test("recent CLI activity means patrol, otherwise docked", () => {
  const ships = F.update({}, fleet([], { claude: { last_activity: 990 }, codex: { last_activity: 100 } }, 1000), ctx, 0, 120)
  assert.strictEqual(ships.claude.mode, "patrol")
  assert.strictEqual(ships.codex.mode, "docked")
})

test("scouts launch once per new prompt and expire", () => {
  let r = F.scouts([], [{ agent: "claude", at: 50, tokens: 10 }, { agent: "codex", at: 60 }], 55, 0)
  assert.strictEqual(r.list.length, 1)
  assert.strictEqual(r.lastSeen, 60)
  r = F.scouts(r.list, [{ agent: "codex", at: 60 }], r.lastSeen, 1)
  assert.strictEqual(r.list.length, 1)
  assert.ok(F.scoutPosition(r.list[0], ctx, 5))
  r = F.scouts(r.list, [], r.lastSeen, 30)
  assert.strictEqual(r.list.length, 0)
})

test("fuel drains with tokens; local runs on solar", () => {
  assert.strictEqual(F.fuel("claude", 0, { claude: 100 }), 1)
  assert.strictEqual(F.fuel("claude", 25, { claude: 100 }), 0.75)
  assert.strictEqual(F.fuel("claude", 500, { claude: 100 }), 0)
  assert.strictEqual(F.fuel("local", 1e9, { local: 1 }), 1)
  assert.strictEqual(F.shortNumber(3416013), "3.4M")
})

test("a mission orbits the moon of its workspace, following it", () => {
  const moon = { x: 1400, y: 300 }
  const c = Object.assign({}, ctx, { moons: { hub: moon } })
  const ships = F.update({}, fleet([{ id: "m", status: "running", engine: "codex", workspace: "hub" }]), c, 0, 120)
  assert.strictEqual(ships.codex.workspace, "hub")
  let p = F.position(ships.codex, c, F.TRANSIT + 20, 1)
  assert.ok(Math.hypot(wd(p.x - moon.x), (p.y - moon.y) / 0.8) < 90)
  moon.x = 1500
  p = F.position(ships.codex, c, F.TRANSIT + 21, 1)
  assert.ok(Math.hypot(wd(p.x - moon.x), (p.y - moon.y) / 0.8) < 90)
  // Unknown workspace falls back to the planet.
  const s2 = F.update({}, fleet([{ id: "n", status: "running", engine: "claude", workspace: "nope" }]), c, 0, 120)
  p = F.position(s2.claude, c, F.TRANSIT + 20, 0)
  assert.ok(Math.hypot(wd(p.x - 960), (p.y - 560) / 0.6) < 340)
})

test("a quick task still reaches orbit before heading home", () => {
  let ships = F.update({}, fleet([{ id: "q", status: "running", engine: "local" }]), ctx, 0, 120)
  ships = F.update(ships, fleet([{ id: "q", status: "completed", engine: "local" }]), ctx, 5, 120)
  assert.strictEqual(ships.local.mode, "mission")
  ships = F.update(ships, fleet([{ id: "q", status: "completed", engine: "local" }]), ctx, F.MIN_MISSION + 1, 120)
  assert.strictEqual(ships.local.mode, "inbound")
  assert.strictEqual(ships.local.result, "completed")
})

test("a task that finished between probes flies a sortie once", () => {
  const done = { id: "s", status: "failed", engine: "codex", recent: true, workspace: "hub" }
  let ships = F.update({}, fleet([done]), ctx, 0, 120)
  assert.strictEqual(ships.codex.mode, "mission")
  assert.strictEqual(ships.codex.workspace, "hub")
  ships = F.update(ships, fleet([Object.assign({}, done, { recent: false })]), ctx, 10, 120)
  assert.strictEqual(ships.codex.mode, "mission")
  ships = F.update(ships, fleet([Object.assign({}, done, { recent: false })]), ctx, 20, 120)
  assert.strictEqual(ships.codex.mode, "inbound")
  assert.ok(F.position(ships.codex, ctx, 22, 1).smoke)
  ships = F.update(ships, fleet([]), ctx, 20 + F.INBOUND + 1, 120)
  assert.strictEqual(ships.codex.mode, "docked")
  // Finished tasks without the recent flag are history: no sortie.
  const s2 = F.update({}, fleet([{ id: "old", status: "completed", engine: "claude" }]), ctx, 0, 120)
  assert.strictEqual(s2.claude.mode, "docked")
})

test("an open CLI turn keeps the ship on patrol through long tool calls", () => {
  const ships = F.update({}, fleet([], { codex: { last_activity: 100, busy: true }, local: { busy: false } }, 1000), ctx, 0, 120)
  assert.strictEqual(ships.codex.mode, "patrol")
  assert.strictEqual(ships.local.mode, "docked")
})

test("plan limits size the fuel when the agent reports them", () => {
  assert.strictEqual(F.fuel("codex", { tokens_today: 2.5e6, limit_used: 51 }, { codex: 3e6 }), 0.49)
  assert.ok(Math.abs(F.fuel("codex", { tokens_today: 1.5e6 }, { codex: 3e6 }) - 0.5) < 1e-9)
  assert.strictEqual(F.fuel("local", { tokens_today: 5000, limit_used: 99 }, {}), 1)
})

const rosterOf = (ids, ready = []) => ({ roster: ids.map((id) => ({ id, name: id[0].toUpperCase() + id.slice(1), ready: ready.includes(id) })) })

test("core pads keep their spacing without omarchy.agents", () => {
  const xs = F.AGENTS.map((a) => ctx.pads[a].x)
  for (let i = 1; i < xs.length; i++) assert.ok(Math.abs(xs[i] - xs[i - 1] - 440) < 1e-6)
  assert.ok(Math.abs((xs[0] - 112 + xs[3] + 78) / 2 - 5520) < 1e-6)
  assert.strictEqual(ctx.hangar, null)
  assert.strictEqual(ctx.padScale, 1)
})

// Screens as Cosmos.qml's zones: { x centre, w, h, y0 }, left to right.
function screensOf(widths, gap = 0) {
  let x = 0
  return widths.map((w) => { const z = { x: x + w / 2, w, h: 1080, y0: 0 }; x += w + gap; return z })
}
// Every hangar's drawn extent (tank to pad, or the shared hangar) on the base's screen.
function extents(c) {
  const out = c.padAgents.map((a) => [c.pads[a].x - 112 * c.padScale, c.pads[a].x + 78 * c.padScale])
  if (c.hangar) {
    const half = (c.hangar.cols * 39 + 48) / 2 * c.padScale
    out.push([c.hangar.x - half, c.hangar.x + half])
  }
  return out
}
function assertOnScreen(c, z) {
  const ex = extents(c)
  for (const [a, b] of ex) assert.ok(a >= z.x - z.w / 2 && b <= z.x + z.w / 2, `${a}..${b} off ${z.x - z.w / 2}..${z.x + z.w / 2}`)
  for (let i = 1; i < ex.length; i++) assert.ok(ex[i][0] >= ex[i - 1][1] - 1e-6, "hangars overlap")
}

for (const [label, widths, stationAt] of [
  ["three screens", [1920, 2560, 1920], 2],
  ["two screens", [1920, 1920], 1],
  ["one screen", [1920], 0],
  ["one narrow screen", [1280], 0],
]) {
  for (const n of [0, 3, 12]) {
    test(`${label}: the row with ${n} more agents stays on the base's screen`, () => {
      const zs = screensOf(widths)
      const z = zs[stationAt]
      const w = { width: zs.reduce((a, q) => a + q.w, 0), height: 1080 }
      const ids = Array.from({ length: n }, (_, i) => "ag" + i)
      const c = F.layout(w, [{ kind: "station", x: z.x, y: 432 }], F.roster(rosterOf(ids)), zs)
      assert.strictEqual(c.padAgents.length + (c.hangar ? 1 : 0), n > 3 ? 5 : 4 + n)
      assertOnScreen(c, z)
      assert.ok(c.billboard.x > z.x - z.w / 2 && c.billboard.x < z.x + z.w / 2)
    })
  }
}

test("a base near a screen edge still keeps the row on its screen", () => {
  const zs = screensOf([1920, 1920])
  const c = F.layout({ width: 3840, height: 1080 }, [{ kind: "castaway", x: 1920 + 200, y: 600 }],
    F.roster(rosterOf(["a1", "a2", "a3", "a4"])), zs)
  assertOnScreen(c, zs[1])
  // Not under the station: the billboard sits between two hangars, low.
  assert.ok(Math.abs(c.billboard.y - 1080 * 0.8) < 1e-6)
})

test("up to seven agents each get a pad of their own", () => {
  const crew = F.roster(rosterOf(["agy", "cursor", "kimi"]))
  assert.deepStrictEqual(crew.solo, ["agy", "cursor", "kimi"])
  assert.deepStrictEqual(crew.shared, [])
  const c = F.layout(world, attractors, crew)
  assert.strictEqual(c.padAgents.length, 7)
  assert.strictEqual(c.hangar, null)
  const xs = c.padAgents.map((a) => c.pads[a].x)
  for (let i = 1; i < xs.length; i++) assert.ok(xs[i] > xs[i - 1])
  // Centred on the station would run past the world's right edge: it slides in.
  assert.ok(xs[6] + 78 <= 6480 - 24 + 1e-6)
  assert.ok(xs[0] - 112 >= 0)
})

test("past seven, the others share one hangar and fly out of it", () => {
  const ids = ["agy", "cursor", "deepseek", "grok", "kimi"]
  const crew = F.roster(rosterOf(ids, ["kimi"]))
  assert.deepStrictEqual(crew.solo, [])
  assert.deepStrictEqual(crew.shared, ids)
  assert.strictEqual(crew.ready.kimi, true)
  const c = F.layout(world, attractors, crew)
  assert.deepStrictEqual(c.padAgents, F.AGENTS)
  assert.ok(c.hangar && c.hangar.x > c.pads.local.x)
  for (const a of ids) assert.ok(c.pads[a].shared && c.pads[a].x === c.hangar.x)
  // A rise in its prompts makes the ship patrol out of the hangar.
  let ships = F.update({}, fleet([], { grok: { last_activity: 995 } }, 1000), c, 0, 120)
  assert.strictEqual(ships.grok.mode, "patrol")
  assert.strictEqual(ships.agy.mode, "docked")
  const r = F.scouts([], [{ agent: "grok", at: 999 }], 0, 0, crew.agents)
  assert.strictEqual(r.list.length, 1)
})

test("roster drops core ids, bad ids and duplicates", () => {
  const crew = F.roster({ roster: [{ id: "claude" }, { id: "../x" }, { id: "agy", name: "Gemini" }, { id: "agy" }, null] })
  assert.deepStrictEqual(crew.agents, [...F.AGENTS, "agy"])
  assert.strictEqual(F.label("agy", { roster: crew }), "GEMINI")
  assert.strictEqual(F.label("claude", null), "CLAUDE")
})

test("other agents get steady colours, kinds and badges", () => {
  assert.match(F.colorFor("grok"), /^#[0-9a-f]{6}$/)
  assert.strictEqual(F.colorFor("grok"), F.colorFor("grok"))
  assert.strictEqual(F.colorFor("claude"), "#ff9447")
  assert.strictEqual(F.shipKind("claude"), "hauler")
  assert.ok(["needle", "saucer", "pod", "wing", "fighter", "hauler"].includes(F.shipKind("grok")))
  assert.strictEqual(F.initials("Grok Bot"), "GB")
  assert.strictEqual(F.initials("Gemini"), "GE")
  assert.strictEqual(F.initials("Z.ai"), "ZA")
})

test("a crowded narrow screen draws its hangars smaller", () => {
  const zs = screensOf([1280])
  const c = F.layout({ width: 1280, height: 1080 }, [{ kind: "station", x: 640, y: 400 }],
    F.roster(rosterOf(["a1", "a2", "a3"])), zs)
  assert.ok(c.padScale < 1)
  assertOnScreen(c, zs[0])
})

test("a local session flies a mission to its project's moon, without the Hub", () => {
  const noHub = (sessions) => ({ time: 1000, hub: { online: false, status: "missing", tasks: [] }, sessions,
    agents: { claude: {}, codex: {}, copilot: {}, local: {} } })
  const c = Object.assign({}, ctx, { moons: { "aldea-juego": { x: 900, y: 300 } } })
  let ships = F.update({}, noHub([]), c, 0, 120)
  assert.strictEqual(ships.claude.mode, "docked")
  ships = F.update(ships, noHub([{ id: "session-a", engine: "claude", status: "running", workspace: "aldea-juego",
    source: "session" }]), c, 5, 120)
  assert.strictEqual(ships.claude.mode, "mission")
  assert.strictEqual(ships.claude.workspace, "aldea-juego")
  assert.strictEqual(ships.codex.mode, "docked")
  // Done: back home once it has reached the moon.
  ships = F.update(ships, noHub([{ id: "session-a", engine: "claude", status: "completed", recent: true,
    workspace: "aldea-juego" }]), c, 5 + F.MIN_MISSION + 1, 120)
  assert.strictEqual(ships.claude.mode, "inbound")
  // A Hub task for the same agent comes first.
  const both = noHub([{ id: "session-b", engine: "codex", status: "running", workspace: "x" }])
  both.hub = { online: true, tasks: [{ id: "t9", engine: "codex", status: "running", workspace: "hub" }] }
  ships = F.update(ships, both, c, 60, 120)
  assert.strictEqual(ships.codex.taskId, "t9")
})
