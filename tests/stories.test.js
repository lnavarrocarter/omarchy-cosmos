const test = require("node:test")
const assert = require("node:assert/strict")
const path = require("node:path")
const { load, root } = require("./load.js")

const St = load(path.join(root, "stories.js"))
const E = load(path.join(root, "episodes.js"))

const ctx = { W: 6400, H: 1080, mid: 1080, castaway: { x: 3200, y: 600 }, planet: { x: 900, y: 540 },
  station: { x: 5400, y: 540 }, sun: null, moon: null, bob: 0, vars: {} }

test("every story is consistent with its episodes", () => {
  assert.deepEqual(St.problems(E), [])
})

test("story chapters never play at random", () => {
  for (const s of St.STORIES)
    for (const name in s.stages) {
      const id = s.stages[name].episode
      assert.equal(E.eligible(id, ctx, {}), false, id)
      assert.equal(E.forEvent(() => 0.5, "clickDog", ctx, {}, []) === id, false)
    }
})

test("every chapter draws at the start, at its wait and at its end", () => {
  for (const s of St.STORIES)
    for (const name in s.stages) {
      const st = s.stages[name], len = E.length(st.episode)
      for (const e of [0, st.wait ? st.wait.at : len / 2, len - 0.01]) {
        const out = E.state(st.episode, e, ctx)
        assert.ok(out, st.episode)
        for (const a of out.actors) assert.ok(Number.isFinite(a.x) && Number.isFinite(a.y), st.episode + " " + a.id)
      }
    }
})

test("the waiting actors are drawn while the chapter waits", () => {
  for (const s of St.STORIES)
    for (const name in s.stages) {
      const st = s.stages[name], w = st.wait
      if (!w) continue
      const ids = E.state(st.episode, St.loopTime(w, 0.3), ctx).actors.map((a) => a.id)
      const actors = (w.choose || []).filter((c) => !St.CHARACTERS.includes(c))
      for (const want of [w.click, w.drag, w.pull && w.pull.to, ...actors].filter(Boolean))
        assert.ok(ids.includes(want), s.id + "." + name + " " + want)
    }
})

test("the evil cat unlocks with the cat's clicks, not the dog's", () => {
  let p = St.bump(St.bump(St.bump(St.progress(null), "dog"), "dog"), "dog")
  assert.equal(St.ready(St.get("evilCat"), p, 0), false)
  p = St.bump(St.bump(St.bump(p, "cat"), "cat"), "cat")
  assert.equal(St.ready(St.get("evilCat"), p, 0), true)
  // Starting the cat's story leaves the dog's count alone.
  assert.equal(St.begin(p, "evilCat", 0).counts.dog, 3)
})

test("the evil cat: the book or the dog breaks the spell, or it falls asleep", () => {
  const s = St.get("evilCat")
  assert.equal(St.after(s, "spell", "ok"), "distract")
  assert.equal(St.after(s, "spell", "timeout"), "vanish")
  assert.equal(St.after(s, "distract", "book"), "closed")
  assert.equal(St.after(s, "distract", "dog"), "lick")
  assert.equal(St.after(s, "distract", "timeout"), "nap")
})

test("the evil cat wears its outfit over the island's cat", () => {
  const at = (id, e) => E.state(id, e, ctx).actors.map((a) => a.id)
  const ids = at("ecSpell", 8)
  assert.ok(ids.indexOf("cape") < ids.indexOf("cat") && ids.indexOf("cat") < ids.indexOf("eyes"))
  assert.equal(E.state("ecSpell", 8, ctx).hide.cat, true)
  // Back to normal once the spell is broken.
  assert.ok(!at("ecClosed", 5).includes("cape"))
  assert.ok(!at("ecLick", 6).includes("hat"))
})

test("unlocks after three clicks on the dog, then cools down", () => {
  const s = St.get("blackHole")
  let p = St.progress(null)
  assert.equal(St.ready(s, p, 0), false)
  p = St.bump(St.bump(St.bump(p, "dog"), "dog"), "dog")
  assert.equal(St.nextReady(p, 1000), "blackHole")
  p = St.begin(p, "blackHole", 1000)
  assert.equal(p.counts.dog, 0)
  p = St.bump(St.bump(St.bump(p, "dog"), "dog"), "dog")
  assert.equal(St.ready(s, p, 1000 + 60 * 1000), false, "still cooling down")
  assert.equal(St.ready(s, p, 1000 + s.cooldown * 1000 + 1), true)
})

test("endings are kept once each", () => {
  let p = St.finish(St.progress(null), "blackHole", "yarn")
  p = St.finish(p, "blackHole", "yarn")
  p = St.finish(p, "blackHole", "")
  assert.deepEqual(p.endings.blackHole, ["yarn"])
  assert.match(St.summary(p), /blackHole 1\/4/)
})

test("the loop repeats its stretch", () => {
  const w = { at: 7, loop: [7, 9] }
  assert.equal(St.loopTime(w, 0), 7)
  assert.equal(St.loopTime(w, 1.5), 8.5)
  assert.equal(St.loopTime(w, 2.5), 7.5)
})

test("the pull speeds up and catches", () => {
  const w = St.get("blackHole").stages.grow.wait
  let pos = { x: 0, y: 0 }, t = 0, caught = false
  const to = { x: 170, y: -120 }
  while (!caught && t < 60) {
    const r = St.pull(pos, to, w, t, 0.1)
    pos = r; caught = r.caught; t += 0.1
  }
  assert.ok(caught)
  // Long enough to notice it and act, short enough to be a threat.
  assert.ok(t > 5 && t < w.within, "caught after " + t.toFixed(1) + "s")
})

test("a drop counts only inside the zone", () => {
  const w = St.get("blackHole").stages.grow.wait
  const isle = { x: 1000, y: 500 }
  assert.equal(St.dropped({ x: 1000, y: 470 }, w, isle), true)
  assert.equal(St.dropped({ x: 1300, y: 200 }, w, isle), false)
})

test("outcomes lead where the story says", () => {
  const s = St.get("blackHole")
  assert.equal(St.after(s, "cue", "ok"), "grow")
  assert.equal(St.after(s, "grow", "timeout"), "sucked")
  assert.equal(St.after(s, "saved", "cat"), "yarn")
  assert.equal(St.after(s, "saved", "dog"), "")
  assert.equal(St.action(s.stages.grow.wait), "drag")
  assert.equal(St.action(s.stages.saved.wait), "choose")
})
