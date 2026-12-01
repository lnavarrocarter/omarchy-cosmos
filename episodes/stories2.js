.pragma library

// The evil cat (stories.js "evilCat"): a spell book glows on the sand, the
// cat reads it and turns evil (cape, hat, red eyes, drawn over the island's
// own cat so it keeps your colours), and charges a spell at the astronaut.
// Landmarks (island.js): dog -78, astronaut -18 (centre -26), cat +66,
// tent +116, edges ±192. The book lies at BOOK; the cat floats at PERCH.

var BOOK = { x: 162, y: -8 }
var PERCH = { x: 100, y: -110 }

var ART = {
  ec_book: { colors: { p: "#5a2a80", q: "#9b4fd0", y: "#ffd65a" },
    rows: [".pppppp.", "pqqqqqqp", "pqqyyqqp", "pqyqqyqp", "pqqyyqqp", "pWWWWWWp"] },
  ec_bookOpen: { colors: { p: "#5a2a80", q: "#9b4fd0" },
    rows: [".WWWW..WWWW.", "WqqqW..WqqWW", "WWWWWppWWWWW", "WqqWWppWqqqW", "pppppppppppp"] },
  ec_cape: { colors: { c: "#4a1238", d: "#8e2457" },
    rows: ["..ccccccc..", ".ccdddddcc.", ".cdddddddc.", "ccdddddddcc", "cdddddddddc", "cdddddddddc", "ccccccccccc"] },
  ec_hat: { colors: { h: "#2a1840", b: "#9b4fd0" },
    rows: ["....h....", "...hh....", "...hhh...", "..hhhhh..", ".bbbbbbb.", "hhhhhhhhh"] },
  ec_eyes: { colors: { r: "#ff2a2a" }, rows: ["r...r"] },
  ec_orb: { colors: { o: "#c38bff", W: "#ffffff", d: "#7a3a9e" },
    rows: [".ddd.", "doood", "doWod", "doood", ".ddd."] }
}

// The evil outfit, riding the actor `cat` while `show` lasts.
function outfit(show, fade) {
  var f = fade || [0.3, 0.3]
  return [
    { id: "cape", sprite: "ec_cape", px: 4, show: show, fade: f, path: [{ t: 0, x: 0, y: 8, on: "cat" }] },
    { id: "cat", sprite: "catSit" },   // placeholder, replaced by each episode's own cat (keeps order)
    { id: "hat", sprite: "ec_hat", px: 3, show: show, fade: f, path: [{ t: 0, x: 0, y: -26, on: "cat" }] },
    { id: "eyes", sprite: "ec_eyes", px: 4, show: show, fade: f, path: [{ t: 0, x: 0, y: -6, on: "cat" }] }
  ]
}

// The cat between its cape (behind) and its hat and eyes (in front).
function evilCat(cat, show, fade) {
  var o = outfit(show, fade)
  o[1] = cat
  return o
}

function book(extra) {
  var a = { id: "book", sprite: "ec_book", px: 3, glow: { r: 36, color: "#b05cd8", a: 0.22 },
    path: [{ t: 0, x: BOOK.x, y: BOOK.y }] }
  for (var k in extra) a[k] = extra[k]
  return a
}

var Z = { style: "rise", glyph: "z", color: "#bfe8ff", height: 40, count: 3, rate: 0.7 }
function z(at, from, to) { return { at: at, style: Z.style, glyph: Z.glyph, color: Z.color, height: Z.height,
  count: Z.count, rate: Z.rate, from: from, to: to, offset: [10, -20] } }

var EPISODES = [
  {
    id: "ecCue",
    title: "Historia · un libro brilla en la arena",
    zone: "island",
    length: 5,
    manual: true,
    island: { scene: "idle" },
    actors: [
      book({ fade: [1.5, 0], wobble: { from: 2, to: 5, y: 2, speed: 3 } }),
      { id: "curious", text: "?", color: "#ffd65a", size: 22, show: [1.2, 5], fade: [0.4, 0],
        path: [{ t: 0, x: 66, y: -50 }], wobble: { y: 3, speed: 4 } }
    ],
    particles: [
      { at: "book", style: "twinkle", count: 6, rate: 1.4, color: ["#c38bff", "#ffd65a"], size: 1.2, from: 0.5, to: 5,
        offset: [0, -10] }
    ]
  },

  {
    id: "ecFizzle",
    title: "Historia · el libro se desvanece",
    zone: "island",
    length: 3,
    manual: true,
    actors: [book({ show: [0, 2], fade: [0, 1.6] })],
    particles: [
      { at: "book", style: "rise", count: 5, rate: 1.5, color: "#c38bff", height: 50, from: 0, to: 2.2 }
    ]
  },

  {
    id: "ecSpell",
    title: "Historia · el gato lee el libro",
    zone: "island",
    length: 10,
    manual: true,
    island: { scene: "idle", hide: { cat: [0, 10] } },
    actors: [
      book({ swap: [[0, "ec_book"], [2.4, "ec_bookOpen"]] })
    ].concat(evilCat(
      { id: "cat", sprite: "catSit", gait: true,
        path: [{ t: 0, x: 66, y: -16 }, { t: 2, x: 136, y: -16, ease: "linear" }, { t: 3.6, x: 136, y: -16, flip: true },
               { t: 5.4, x: PERCH.x, y: PERCH.y, ease: "out" }],
        wobble: { from: 5.4, to: 10, y: 5, speed: 2 } },
      [3.6, 10]), [
      { id: "orb", sprite: "ec_orb", px: 4, show: [6, 10], glow: { r: 50, color: "#b05cd8", a: 0.3 },
        path: [{ t: 0, x: 26, y: 4, on: "cat", scale: 0.3 }, { t: 8, x: 26, y: 4, on: "cat", scale: 1.2 }],
        wobble: { from: 8, to: 10, rot: 20, speed: 9 } },
      { id: "laugh", text: "mwahaha", color: "#c38bff", size: 18, show: [5.2, 7.8], fade: [0.2, 0.5],
        path: [{ t: 0, x: 0, y: -48, on: "cat" }], wobble: { y: 3, speed: 8 } },
      { id: "yarn", sprite: "yarn", px: 3, show: [6, 10], fade: [1, 0],
        path: [{ t: 0, x: -112, y: -8 }], wobble: { from: 7, to: 10, y: 2, speed: 5 } }
    ]),
    bursts: [{ at: "cat", t: 3.5, duration: 1.2, count: 4, size: 50, colors: ["#c38bff", "#5a2a80"] }],
    particles: [
      { at: "book", style: "rise", count: 6, rate: 2, color: ["#c38bff", "#9b4fd0"], height: 70, from: 2.4, to: 4 },
      { at: "orb", style: "twinkle", count: 6, rate: 2, color: ["#c38bff", "#ffffff"], size: 1.2, from: 6, to: 10 },
      { at: "yarn", style: "twinkle", count: 3, rate: 1, color: "#ffd65a", size: 1.2, from: 7, to: 10 }
    ]
  },

  {
    id: "ecVanish",
    title: "Historia · el astronauta se vuelve pato",
    zone: "island",
    length: 14,
    manual: true,
    island: { scene: "idle", hide: { cat: [0, 14], astronaut: [0, 14] } },
    actors: [
      book({ sprite: "ec_bookOpen", show: [0, 12], fade: [0, 1.5] })
    ].concat(evilCat(
      { id: "cat", sprite: "catSit", gait: true,
        path: [{ t: 0, x: PERCH.x, y: PERCH.y, flip: true }, { t: 6, x: PERCH.x, y: PERCH.y },
               { t: 7.4, x: 100, y: -16, ease: "inOut" }, { t: 10, x: 100, y: -16 }, { t: 12.4, x: 66, y: -16, ease: "linear" }],
        wobble: { from: 0, to: 6, y: 5, speed: 2 } },
      [0, 9.6], [0, 0.4]), [
      { id: "orb", sprite: "ec_orb", px: 4, show: [0, 1.4], glow: { r: 50, color: "#b05cd8", a: 0.3 },
        path: [{ t: 0, x: PERCH.x - 26, y: PERCH.y + 4, scale: 1.2 }, { t: 1.3, x: -18, y: -26, scale: 0.6, arc: 30, ease: "in" }] },
      { id: "astro", sprite: "astronaut", show: [8.4, 14], path: [{ t: 0, x: -18, y: -26 }],
        wobble: { from: 8.4, to: 11, rot: 10, speed: 8 } },
      { id: "duck", sprite: "i2_duck", px: 5, show: [1.5, 8.4],
        path: [{ t: 1.5, x: -18, y: -14 }, { t: 3, x: -40, y: -14, arc: 14 }, { t: 4.5, x: 0, y: -14, arc: 14, flip: true },
               { t: 6, x: -24, y: -14, arc: 14, flip: false }, { t: 8.4, x: -18, y: -14 }] },
      { id: "quack", text: "quack?", color: "#ffd65a", size: 16, show: [2, 5], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -30, on: "duck" }] },
      { id: "laugh", text: "mwahaha", color: "#c38bff", size: 18, show: [1.8, 4.6], fade: [0.2, 0.5],
        path: [{ t: 0, x: 0, y: -48, on: "cat" }], wobble: { y: 3, speed: 8 } },
      { id: "yawn", text: "…", color: "#dfe8ff", size: 18, show: [5.4, 7], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -40, on: "cat" }] },
      { id: "dizzy", text: "@", color: "#fff6c0", size: 18, show: [8.6, 11.4], fade: [0.2, 0.5], spin: 360,
        path: [{ t: 0, x: 0, y: -50, on: "astro" }] }
    ]),
    bursts: [
      { at: "duck", t: 1.3, duration: 1.2, count: 5, size: 50, colors: ["#c38bff", "#ffffff"] },
      { at: "astro", t: 8.3, duration: 1.2, count: 5, size: 50, colors: ["#c38bff", "#ffffff"] },
      { at: "cat", t: 9.5, duration: 1, count: 3, size: 36, colors: ["#c38bff", "#5a2a80"] }
    ],
    particles: [
      { at: "orb", style: "twinkle", count: 5, rate: 3, color: ["#c38bff", "#ffffff"], size: 1.2, from: 0, to: 1.4 }
    ]
  },

  {
    id: "ecDistract",
    title: "Historia · el gato malvado y el ovillo",
    zone: "island",
    length: 8,
    manual: true,
    island: { scene: "idle", hide: { cat: [0, 8] } },
    actors: [
      book({ sprite: "ec_bookOpen" })
    ].concat(evilCat(
      { id: "cat", sprite: "catSit", gait: true,
        path: [{ t: 0, x: PERCH.x, y: PERCH.y, flip: true }, { t: 1.6, x: 96, y: -16, ease: "in" },
               { t: 3, x: 60, y: -16, ease: "linear" }, { t: 4.2, x: 104, y: -16, ease: "linear", flip: false },
               { t: 5.4, x: 96, y: -16, flip: true }, { t: 8, x: 96, y: -16 }],
        wobble: { from: 5.4, to: 8, rot: 8, speed: 6 } },
      [0, 8]), [
      { id: "yarn", sprite: "yarn", px: 3, spin: -260,
        path: [{ t: 0, x: PERCH.x - 20, y: PERCH.y + 10 }, { t: 1.4, x: 80, y: -8, ease: "in" },
               { t: 2.8, x: 40, y: -8, ease: "out" }, { t: 4, x: 120, y: -8, arc: 20 }, { t: 5.4, x: 72, y: -8, arc: 10 },
               { t: 8, x: 72, y: -8 }] },
      { id: "orb", sprite: "ec_orb", px: 4, show: [0, 1.2], path: [{ t: 0, x: 26, y: 4, on: "cat", scale: 1.2 },
        { t: 1.2, x: 26, y: 4, on: "cat", scale: 0 }] },
      { id: "play", text: "!", color: "#ffd65a", size: 22, show: [0.6, 2.6], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -48, on: "cat" }] }
    ]),
    particles: [
      { at: "orb", style: "sparks", count: 10, every: 9, dur: 1.2, radius: 40, from: 0.4, to: 1.6, color: ["#c38bff", "#ffffff"] },
      { at: "book", style: "twinkle", count: 4, rate: 1.2, color: "#c38bff", size: 1.2, from: 3, to: 8, offset: [0, -10] }
    ]
  },

  {
    id: "ecClosed",
    title: "Historia · se cierra el libro",
    zone: "island",
    length: 9,
    manual: true,
    island: { hide: { cat: [0, 8.6] } },
    actors: [
      book({ swap: [[0, "ec_bookOpen"], [0.6, "ec_book"]], show: [0, 7], fade: [0, 1.5] })
    ].concat(evilCat(
      { id: "cat", sprite: "catSit", gait: true,
        path: [{ t: 0, x: 96, y: -16, flip: true }, { t: 6, x: 96, y: -16 }, { t: 8.6, x: 66, y: -16, ease: "linear" }] },
      [0, 1.6], [0, 0.4]), [
      { id: "yarn", sprite: "yarn", px: 3, path: [{ t: 0, x: 72, y: -8 }], show: [0, 8.6], fade: [0, 1] },
      { id: "oops", text: "^^;", color: "#ffb0c0", size: 18, show: [2.4, 5.6], fade: [0.3, 0.5],
        path: [{ t: 0, x: 0, y: -40, on: "cat" }] }
    ]),
    bursts: [
      { at: "book", t: 0.5, duration: 1.2, count: 4, size: 40, colors: ["#c38bff", "#5a2a80"] },
      { at: "cat", t: 1.4, duration: 1.1, count: 4, size: 44, colors: ["#ffffff", "#c38bff"] }
    ]
  },

  {
    id: "ecLick",
    title: "Historia · el lengüetazo del perro",
    zone: "island",
    length: 10,
    manual: true,
    island: { hide: { cat: [0, 9.6], dog: [0, 9.6] } },
    actors: [
      book({ sprite: "ec_bookOpen", show: [0, 7], fade: [0, 2] }),
      { id: "dog", sprite: "dog", gait: true,
        path: [{ t: 0, x: -78, y: -16 }, { t: 2.4, x: 66, y: -16, ease: "linear" }, { t: 4.4, x: 66, y: -16 },
               { t: 4.6, x: 66, y: -16, flip: true }, { t: 7, x: -78, y: -16, ease: "linear" }, { t: 9.6, x: -78, y: -16 }] }
    ].concat(evilCat(
      { id: "cat", sprite: "catSit", gait: true,
        path: [{ t: 0, x: 96, y: -16, flip: true }, { t: 3.4, x: 96, y: -16 }, { t: 3.8, x: 96, y: -56, ease: "out" },
               { t: 4.3, x: 96, y: -16, ease: "in" }, { t: 7, x: 96, y: -16 }, { t: 9.6, x: 66, y: -16, ease: "linear", flip: false }] },
      [0, 3.6], [0, 0.4]), [
      { id: "yarn", sprite: "yarn", px: 3, path: [{ t: 0, x: 72, y: -8 }], show: [0, 9.6], fade: [0, 1] },
      { id: "slurp", text: "slurp!", color: "#ff8fa8", size: 18, show: [2.6, 4.2], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -40, on: "dog" }] },
      { id: "purr", text: "prrr", color: "#ffd65a", size: 16, show: [4.6, 8], fade: [0.3, 0.6],
        path: [{ t: 0, x: 0, y: -36, on: "cat" }], wobble: { x: 2, xspeed: 20, speed: 20 } }
    ]),
    bursts: [{ at: "cat", t: 3.5, duration: 1.1, count: 4, size: 44, colors: ["#ffffff", "#c38bff"] }],
    particles: [
      { at: "cat", style: "rise", count: 3, rate: 0.8, glyph: "♥", color: "#ff8fa8", height: 40, from: 4.4, to: 8 },
      { at: "dog", style: "rise", count: 3, rate: 0.8, glyph: "♥", color: "#ff8fa8", height: 40, from: 4.4, to: 7 }
    ]
  },

  {
    id: "ecNap",
    title: "Historia · el gato malvado se duerme",
    zone: "island",
    length: 12,
    manual: true,
    island: { hide: { cat: [0, 11.6] } },
    actors: [
      book({ sprite: "ec_bookOpen", show: [0, 10.6], fade: [0, 1.5] })
    ].concat(evilCat(
      { id: "cat", sprite: "catSit", gait: true,
        path: [{ t: 0, x: 96, y: -16, flip: true }, { t: 2, x: 96, y: -16 }, { t: 3.6, x: BOOK.x - 4, y: -22, ease: "inOut", flip: false },
               { t: 8.6, x: BOOK.x - 4, y: -22 }, { t: 9, x: BOOK.x - 4, y: -16 }, { t: 11.6, x: 66, y: -16, ease: "linear", flip: true }],
        wobble: { from: 3.6, to: 8.6, y: 1.5, speed: 1.5 } },
      [0, 7.6], [0, 3]), [
      { id: "yarn", sprite: "yarn", px: 3, path: [{ t: 0, x: 72, y: -8 }], show: [0, 11.6], fade: [0, 1] },
      { id: "yawn", text: "…", color: "#dfe8ff", size: 18, show: [0.8, 2.6], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -40, on: "cat" }] },
      { id: "wake", text: "!", color: "#ffd65a", size: 22, show: [8.6, 10], fade: [0.1, 0.4],
        path: [{ t: 0, x: 0, y: -40, on: "cat" }] }
    ]),
    particles: [z("cat", 3.8, 8.6)]
  }
]

if (typeof module !== "undefined") module.exports = { ART: ART, EPISODES: EPISODES, BOOK: BOOK, PERCH: PERCH }
