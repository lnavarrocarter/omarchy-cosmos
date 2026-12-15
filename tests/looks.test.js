const test = require("node:test")
const assert = require("node:assert")
const { load, root } = require("./load.js")

const L = load(root + "/looks.js")
const S = load(root + "/sprites.js")

test("normalize: defaults, bad values fall back, colours lower-cased", () => {
  const d = L.normalize(undefined)
  assert.deepStrictEqual(d.astronaut, L.DEFAULT.astronaut)
  assert.strictEqual(d.home, "island")
  assert.strictEqual(d.planet.preset, "ringed")
  const n = L.normalize({ astronaut: { suit: "#FFAA00", visor: "red", accent: 3 }, home: "volcano",
    ships: { claude: "#123456", codex: "nope" }, planet: { preset: "lava" } })
  assert.strictEqual(n.astronaut.suit, "#ffaa00")
  assert.strictEqual(n.astronaut.visor, L.DEFAULT.astronaut.visor)
  assert.strictEqual(n.home, "island")
  assert.strictEqual(n.ships.claude, "#123456")
  assert.strictEqual(n.ships.codex, "")
  assert.strictEqual(n.planet.style, "lava")
})

test("planet: custom specs are bounded and keep a preset's gaps filled", () => {
  const p = L.planet({ style: "ocean", colors: ["#000000", "bad", "#ffffff"], rings: "yes", name: "x".repeat(99), seed: -77.6 })
  assert.strictEqual(p.preset, "custom")
  assert.strictEqual(p.style, "ocean")
  assert.deepStrictEqual(p.colors, ["#000000", "#ffffff"])
  assert.strictEqual(p.rings, false, "non-boolean rings take the preset's")
  assert.strictEqual(p.name.length, 40)
  assert.strictEqual(p.seed, 78)
  assert.strictEqual(L.planet({ style: "plaid" }).style, "bands")
  assert.ok(L.planet({ colors: ["#111111"] }).colors.length >= 2, "one colour is not enough")
})

test("every planet preset and style renders, rings or not", () => {
  for (const name of Object.keys(L.PLANETS)) {
    const sp = S.planet(80, 0, L.planet({ preset: name }))
    let lit = 0
    for (let i = 3; i < sp.data.length; i += 4) if (sp.data[i]) lit++
    assert.ok(lit > 15000, name + " draws a sphere")
    assert.ok(sp.w >= 166, name)
  }
  for (const style of L.STYLES) assert.ok(S.planet(40, 0, L.planet({ style, seed: 5 })).w > 0, style)
})

test("homes: every style has ground art, landmarks and level ground where it is flat", () => {
  for (const h of L.HOMES) {
    const lay = L.HOME_LAYOUT[h]
    assert.ok(S.home(h, 4).w >= 96, h + " is at least as wide as the island")
    assert.ok(S.decor(lay.left) && S.decor(lay.right), h + " landmarks")
    if (!lay.curve) assert.deepStrictEqual(L.ground(h, 30), { dy: 0, rot: 0 })
  }
  const mid = L.ground("planetoid", 192), side = L.ground("planetoid", 114)
  assert.strictEqual(mid.dy, 0)
  assert.ok(side.dy > 0 && side.dy < 24, "the dog stands a little lower on the curve")
  assert.ok(side.rot < 0, "and leans left")
})

test("palettes recolour the right letters", () => {
  const p = L.palettes({ cat: { fur: "#010203" } })
  assert.strictEqual(p.cat.C, "#010203")
  assert.strictEqual(p.astronaut.W, L.DEFAULT.astronaut.suit)
  assert.ok(/^#[0-9a-f]{6}$/.test(p.astronaut.G))
})

test("ships: colours and shapes for any agent id, checked", () => {
  const n = L.normalize({ ships: { grok: "#ABCDEF", "../x": "#123456", kimi: "red" },
    shipKinds: { claude: "saucer", grok: "wing", codex: "submarine", "Bad Id": "pod" } })
  assert.strictEqual(n.ships.grok, "#abcdef")
  assert.ok(!("../x" in n.ships) && !("kimi" in n.ships))
  assert.strictEqual(n.ships.claude, "")
  assert.deepStrictEqual(n.shipKinds, { claude: "saucer", grok: "wing" })
  assert.deepStrictEqual(L.normalize({}).shipKinds, {})
  for (const k of L.SHIP_KINDS) assert.ok(S.ship(k, "#ff0000").w > 0)
})

test("a planet travels as a code and comes back the same", () => {
  const p = L.planet({ name: "Ocäsia ✨", style: "ocean", colors: ["#083b50", "#19b8b0", "#cb603c"], rings: false, seed: 887 })
  const code = L.planetCode(p)
  assert.ok(code.startsWith("cosmos-planet:1:"))
  assert.ok(/^[A-Za-z0-9:_-]+$/.test(code), "safe to paste anywhere")
  const back = L.planetFromCode("  " + code.slice(0, 30) + "\n" + code.slice(30) + " ")
  assert.deepStrictEqual(L.design(back), L.design(p))
  assert.strictEqual(back.preset, "custom")
  assert.strictEqual(back.name, "Ocäsia ✨")
})

test("anything else is not a planet code", () => {
  assert.strictEqual(L.planetFromCode("hello"), null)
  assert.strictEqual(L.planetFromCode("cosmos-planet:1:!!!"), null)
  assert.strictEqual(L.planetFromCode("cosmos-planet:1:" + "A".repeat(3000)), null)
  const bad = "cosmos-planet:1:" + Buffer.from(JSON.stringify({ style: "evil" })).toString("base64url")
  assert.strictEqual(L.planetFromCode(bad), null)
  // Junk values are cleaned like any planet.
  const junk = "cosmos-planet:1:" + Buffer.from(JSON.stringify({ style: "lava", colors: ["red", "<x>"], seed: 1e9, x: 1 })).toString("base64url")
  const p = L.planetFromCode(junk)
  assert.strictEqual(p.style, "lava")
  assert.ok(p.colors.every((c) => /^#[0-9a-f]{6}$/i.test(c)))
  assert.ok(!("x" in p))
  assert.ok(p.seed < 1000)
})

test("the gallery keeps designs, newest first, no repeats, at most 12", () => {
  let g = []
  for (let i = 0; i < 15; i++) g = L.galleryAdd(g, { style: "ice", seed: i })
  assert.strictEqual(g.length, L.MAX_GALLERY)
  assert.strictEqual(g[0].seed, 14)
  g = L.galleryAdd(g, { style: "ice", seed: 14 })
  assert.strictEqual(g.filter((p) => p.seed === 14).length, 1)
  assert.strictEqual(L.galleryRemove(g, 0)[0].seed, 13)
  assert.deepStrictEqual(L.gallery([null, { style: "nope" }, "x"]), [])
})

test("a planet's character is checked, and left out it looks as before", () => {
  const plain = L.planet({ preset: "ocean" })
  assert.strictEqual(plain.terrain, 1)
  assert.strictEqual(plain.swirl, 0)
  assert.strictEqual(plain.haze, 0)
  assert.strictEqual(plain.ringTilt, -0.2)
  assert.deepStrictEqual(plain.features, [])
  assert.strictEqual(plain.mood, "lively")
  const wild = L.planet({ style: "lava", colors: ["#000000", "#ff0000"], terrain: 9, swirl: -1, haze: "0.5",
    ringTilt: null, features: ["rift", "rift", "evil", "craters", "aurora", "cities"], mood: "angry",
    lore: '<b>Un "mundo"</b>\nque arde' + "x".repeat(300) })
  assert.strictEqual(wild.terrain, 2.5)
  assert.strictEqual(wild.swirl, 0)
  assert.strictEqual(wild.haze, 0.5)
  assert.strictEqual(wild.ringTilt, -0.2)
  assert.deepStrictEqual(wild.features, ["rift", "craters", "aurora"])
  assert.strictEqual(wild.mood, "lively")
  assert.ok(!/[<>"\n]/.test(wild.lore) && wild.lore.length <= 140 && wild.lore.startsWith("bUn mundo/b que arde"))
  assert.strictEqual(L.pace("calm") < 1 && L.pace("wild") > 1, true)
})

test("the character travels in a planet's code", () => {
  const p = L.planet({ style: "bands", colors: ["#6c4bd1", "#a98bff"], swirl: 0.9, features: ["storms"], mood: "wild",
    lore: "Un gigante que nunca duerme." })
  const back = L.planetFromCode(L.planetCode(p))
  assert.deepStrictEqual(L.design(back), L.design(p))
  assert.strictEqual(back.lore, "Un gigante que nunca duerme.")
})
