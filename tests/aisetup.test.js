const test = require("node:test")
const assert = require("node:assert")
const { load, root } = require("./load.js")

const A = load(root + "/aisetup.js")

const here = {
  agents: [{ id: "claude", ready: true, cli: "claude" }, { id: "codex", ready: true, cli: "codex" }, { id: "agy", ready: false, cli: "" }],
  hub: { installed: true, configured: true, online: true, agents: ["claude", "codex"], workspaces: ["notas", "hub"] },
  ollama: { online: true, models: ["qwen3:8b", "qwen3:4b"] },
  claude: { key: false, sdk: false },
}
const bare = { agents: [], hub: { installed: false }, ollama: { online: false, models: [] }, claude: { key: false, sdk: false } }

test("effective: Claude chosen without a key falls to Ollama, and says why", () => {
  const e = A.effective({ engine: "claude", claude: true }, here)
  assert.strictEqual(e.engine, "ollama")
  assert.strictEqual(e.detail, "qwen3:8b")
  assert.deepStrictEqual(e.skipped, [{ engine: "claude", why: "claudeNoKey" }])
})

test("effective: the Hub when it can run, with the named agent", () => {
  assert.deepStrictEqual(A.effective({ engine: "hub", hubAgent: "codex" }, here), { engine: "hub", detail: "codex", skipped: [] })
  const missing = A.effective({ engine: "hub", hubAgent: "copilot" }, here)
  assert.strictEqual(missing.engine, "ollama")
  assert.strictEqual(missing.skipped[0].why, "hubAgentMissing")
  assert.strictEqual(A.effective({ engine: "hub", hubWorkspace: "gone" }, here).skipped[0].why, "hubWorkspaceMissing")
})

test("effective: auto skips engines that are off without a warning", () => {
  const e = A.effective({ engine: "auto" }, here)
  assert.strictEqual(e.engine, "ollama")
  assert.deepStrictEqual(e.skipped, [])
  assert.strictEqual(A.effective({ engine: "auto", hub: true }, here).engine, "hub")
})

test("effective: with nothing installed it is the reader with no AI", () => {
  const e = A.effective({ engine: "hub", ollamaModel: "x" }, bare)
  assert.strictEqual(e.engine, "offline")
  assert.deepStrictEqual(e.skipped.map((s) => s.why), ["hubMissing", "ollamaOffline"])
  assert.strictEqual(A.effective({ engine: "ollama", ollamaModel: "llama9" }, here).skipped[0].why, "ollamaModelMissing")
})

test("available: what each card can do here", () => {
  assert.strictEqual(A.available("hub", {}, here), "")
  assert.strictEqual(A.available("claude", {}, here), "claudeNoKey")
  assert.strictEqual(A.available("hub", {}, bare), "hubMissing")
  assert.strictEqual(A.available("offline", {}, bare), "")
})

test("recommend: your agents through the Hub first, the fleet on", () => {
  const r = A.recommend(here, { ai: { engine: "claude", claude: true, hubAgent: "copilot", hubWorkspace: "gone" } })
  assert.strictEqual(r.patch.ai.engine, "hub")
  assert.strictEqual(r.patch.ai.hub, true)
  assert.strictEqual(r.patch.ai.hubAgent, "auto")
  assert.strictEqual(r.patch.ai.hubWorkspace, "")
  assert.strictEqual(r.patch.ai.claude, true, "other settings are kept")
  assert.strictEqual(r.patch.fleet, true)
  assert.strictEqual(r.patch.hub, true)
  assert.deepStrictEqual(r.notes, ["engineHub", "fleetOn", "hubTasksOn"])
})

test("recommend: then a local model, Claude's API, or no AI", () => {
  const noHub = Object.assign({}, here, { hub: { installed: false } })
  assert.strictEqual(A.recommend(noHub, {}).patch.ai.engine, "ollama")
  assert.strictEqual(A.recommend({ claude: { key: true, sdk: true } }, {}).patch.ai.engine, "claude")
  const r = A.recommend(bare, { fleet: true })
  assert.strictEqual(r.patch.ai.engine, "offline")
  assert.ok(!("fleet" in r.patch) && !("hub" in r.patch))
})
