.pragma library

// Chapters of the stories (stories.js): ordinary island episodes, marked
// manual so they never play at random. Each one starts where the chapter
// before left things, and the ones that wait loop their last stretch.
// Landmarks (island.js): dog -78 (centre y -16), astronaut -18 (centre -26),
// cat +66, palm -136; the black hole hangs at HOLE, up and right of the dome.

var HOLE = { x: 250, y: -250 }

// A black hole: a dark core inside a turning ring of hot gas.
function hole(frame) {
  var N = 20, c = 9.5, rows = []
  var RING = ["o", "y", "o", "r", "o", "y", "W", "r"]
  for (var y = 0; y < N; y++) {
    var line = ""
    for (var x = 0; x < N; x++) {
      var dx = x - c, dy = (y - c) * 1.2, d = Math.sqrt(dx * dx + dy * dy), ch = "."
      var ang = Math.atan2(dy, dx) / (Math.PI * 2) + 0.5
      if (d < 10 && d >= 7.4) ch = RING[(Math.floor(ang * 8) + frame) % 8]
      else if (d < 7.4 && d >= 6.2) ch = "p"
      else if (d < 6.2) ch = "z"
      line += ch
    }
    rows.push(line)
  }
  return { colors: { o: "#ff9447", y: "#ffd65a", r: "#d8452e", p: "#7a3a9e", z: "#05020c" }, rows: rows }
}

var ART = {
  bh_hole0: hole(0),
  bh_hole1: hole(1),
  bh_hole2: hole(2),
  bh_jar: { colors: { g: ["#bfe8ff", 150], z: "#05020c", o: "#ff9447", k: "#3a3f5c" },
    rows: [".kkkkk.", "g.....g", "g.ooo.g", "g.ozo.g", "g.ooo.g", "g.....g", ".ggggg."] },
  bh_rock: { colors: { a: "#8d84a8", b: "#5d5878" }, rows: [".aa.", "aaab", "abbb", ".bb."] }
}

var HOLE_FRAMES = ["bh_hole0", "bh_hole1", "bh_hole2"]

// The hole where every chapter keeps it, with a scale path of its own.
function holeActor(keys, extra) {
  var a = { id: "hole", frames: HOLE_FRAMES, fps: 7, px: 4, spin: 25,
    glow: { r: 110, color: "#ff9447", a: 0.16 },
    path: keys.map(function(k) {
      return { t: k[0], x: k[2] !== undefined ? k[2] : HOLE.x, y: k[3] !== undefined ? k[3] : HOLE.y,
               scale: k[1], ease: k[4] || "inOut", on: k[5] || null }
    }) }
  for (var key in extra) a[key] = extra[key]
  return a
}

// The dog at home, for chapters that hide the island's own dog.
function dogHome(from, to) {
  return { id: "dogHome", sprite: "dog", show: [from, to], path: [{ t: 0, x: -78, y: -16 }] }
}

var EPISODES = [
  {
    id: "bhCue",
    title: "Historia · un agujero negro diminuto",
    zone: "island",
    length: 5,
    manual: true,
    island: { scene: "idle" },
    actors: [
      holeActor([[0, 0.05], [2, 0.42, undefined, undefined, "out"]],
        { wobble: { from: 2, to: 5, y: 4, speed: 2.5 }, glow: { r: 45, color: "#ff9447", a: 0.18 } }),
      { id: "wonder", text: "?", color: "#ffd65a", size: 24, show: [1.2, 5], fade: [0.4, 0],
        path: [{ t: 0, x: -78, y: -54 }], wobble: { y: 3, speed: 4 } }
    ],
    particles: [
      { at: "hole", style: "twinkle", count: 6, rate: 1.4, color: ["#ffd65a", "#ff9447"], size: 1.2, from: 1, to: 5 }
    ]
  },

  {
    id: "bhFizzle",
    title: "Historia · el agujero se apaga",
    zone: "island",
    length: 3,
    manual: true,
    actors: [holeActor([[0, 0.42], [1.4, 0, undefined, undefined, "in"]],
      { show: [0, 1.5], glow: { r: 45, color: "#ff9447", a: 0.18 } })],
    particles: [
      { at: "hole", style: "sparks", count: 10, every: 9, dur: 1.2, radius: 40, from: 1.3, to: 2.6,
        color: ["#ffd65a", "#ffffff"] }
    ]
  },

  {
    id: "bhGrow",
    title: "Historia · el agujero negro crece",
    zone: "island",
    length: 9,
    manual: true,
    island: { scene: "idle", hide: { dog: [0, 9] } },
    effects: { wind: [1, 9, 14] },
    actors: [
      holeActor([[0, 0.42], [3, 1.3, undefined, undefined, "out"]],
        { wobble: { from: 3, to: 9, rot: 6, speed: 3, y: 3 } }),
      { id: "rockA", sprite: "bh_rock", px: 3, show: [0.5, 4.2], spin: 300,
        path: [{ t: 0.5, x: -160, y: -150 }, { t: 4.2, x: HOLE.x, y: HOLE.y, scale: 0.2, o: 0.2, arc: 60, ease: "in" }] },
      { id: "rockB", sprite: "bh_rock", px: 3, show: [1.5, 5.4], spin: -260,
        path: [{ t: 1.5, x: 120, y: -40 }, { t: 5.4, x: HOLE.x, y: HOLE.y, scale: 0.2, o: 0.2, arc: 40, ease: "in" }] },
      { id: "dog", sprite: "dog", gait: true,
        path: [
          { t: 0, x: -78, y: -16 },
          { t: 2.6, x: -78, y: -16 },
          { t: 4.6, x: -10, y: -16, ease: "in" },
          { t: 5.6, x: 30, y: -80, rot: 25, ease: "out" },
          { t: 7, x: 70, y: -120, rot: -15 }
        ],
        wobble: { from: 5.6, to: 9, rot: 18, speed: 7, y: 4 } },
      { id: "alarm", text: "!", color: "#ff6a5a", size: 28, show: [1.6, 4.4], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -42, on: "dog" }], wobble: { y: 4, speed: 9 } },
      { id: "help", text: "¡guau!", color: "#ffd65a", size: 18, show: [6, 9], fade: [0.3, 0],
        path: [{ t: 0, x: 0, y: -40, on: "dog" }] }
    ],
    particles: [
      { region: { x: HOLE.x - 160, y: HOLE.y - 120, w: 320, h: 240 }, style: "twinkle", count: 10, rate: 1.8,
        color: ["#ffd65a", "#ff9447", "#fff6c0"], size: 1.2, from: 1, to: 9 }
    ]
  },

  {
    id: "bhSucked",
    title: "Historia · el agujero se traga al perro",
    zone: "island",
    length: 10,
    manual: true,
    island: { hide: { dog: [0, 10] } },
    actors: [
      holeActor([[0, 1.3], [2, 1.3], [3.6, 1.6], [4.4, 1.2], [5.2, 1.3], [7.4, 0, undefined, undefined, "in"]],
        { show: [0, 7.5], wobble: { from: 1.8, to: 4.4, rot: 20, speed: 10, x: 6, xspeed: 12 } }),
      { id: "dog", sprite: "dog", spin: 0,
        path: [
          { t: 0, x: HOLE.x, y: HOLE.y },
          { t: 1.2, x: HOLE.x, y: HOLE.y, scale: 0.1, o: 0, rot: 540, ease: "in" },
          { t: 4.4, x: HOLE.x, y: HOLE.y, scale: 0.1, o: 0, rot: 540 },
          { t: 4.6, x: HOLE.x, y: HOLE.y - 20, scale: 1, o: 1, rot: 540 },
          { t: 7.4, x: -78, y: -16, rot: 1440, arc: 220, ease: "out" },
          { t: 10, x: -78, y: -16, rot: 1440 }
        ] },
      { id: "hic", text: "hic!", color: "#ffd65a", size: 20, show: [2.2, 4.2], fade: [0.2, 0.3],
        path: [{ t: 0, x: HOLE.x + 60, y: HOLE.y - 50 }], wobble: { y: 5, speed: 8 } },
      { id: "dizzy", text: "@", color: "#fff6c0", size: 18, show: [7.4, 10], fade: [0.2, 0.5],
        path: [{ t: 0, x: 0, y: -34, on: "dog" }], spin: 360 }
    ],
    bursts: [{ at: "hole", t: 4.4, duration: 1.4, count: 5, size: 70, colors: ["#ffffff", "#fff6c0", "#ff9447"] }],
    particles: [
      { at: "dog", style: "twinkle", count: 5, rate: 2, offset: [0, -30], color: "#ffd65a", size: 1.2, from: 7.4, to: 10 }
    ]
  },

  {
    id: "bhSaved",
    title: "Historia · el perro a salvo",
    zone: "island",
    length: 7,
    manual: true,
    island: { hide: { dog: [0, 7] } },
    actors: [
      holeActor([[0, 1.3]], { wobble: [{ from: 0, to: 7, rot: 10, speed: 4 }, { from: 1, to: 7, y: 6, speed: 2 }] }),
      { id: "dog", sprite: "dog",
        path: [{ t: 0, x: -50, y: -80 }, { t: 0.7, x: -78, y: -16, ease: "in" }, { t: 7, x: -78, y: -16 }],
        wobble: { from: 0.8, to: 7, y: 2, speed: 6 } },
      { id: "bark", text: "¡guau!", color: "#ffd65a", size: 18, show: [1.2, 3.6], fade: [0.2, 0.4],
        path: [{ t: 0, x: 10, y: -40, on: "dog" }] },
      { id: "grr", text: "grr", color: "#ff9447", size: 18, show: [3.4, 7], fade: [0.3, 0],
        path: [{ t: 0, x: HOLE.x - 70, y: HOLE.y - 40 }], wobble: { y: 3, speed: 6 } }
    ],
    particles: [
      { at: "dog", style: "rise", count: 3, rate: 0.8, glyph: "♥", color: "#ff8fa8", height: 40, from: 0.8, to: 3.5 }
    ]
  },

  {
    id: "bhYarn",
    title: "Historia · el gato le tira el ovillo",
    zone: "island",
    length: 10,
    manual: true,
    island: { hide: { dog: [0, 10], cat: [0, 9] } },
    actors: [
      dogHome(0, 10),
      holeActor([[0, 1.3], [3.6, 1.3], [5, 1.7], [6.2, 0, undefined, undefined, "in"]],
        { show: [0, 6.3], wobble: { from: 3.6, to: 6, rot: 25, speed: 12, x: 5, xspeed: 14 } }),
      { id: "cat", sprite: "catSit", gait: true,
        path: [{ t: 0, x: 66, y: -16 }, { t: 1.2, x: 120, y: -16 }, { t: 1.8, x: 128, y: -60, ease: "out", flip: false },
               { t: 2.4, x: 120, y: -16, ease: "in" }, { t: 8, x: 120, y: -16 }, { t: 9, x: 66, y: -16 }] },
      { id: "yarn", sprite: "yarn", px: 3, spin: -400, show: [1.6, 3.7],
        path: [{ t: 1.6, x: 128, y: -70 }, { t: 3.6, x: HOLE.x, y: HOLE.y, scale: 0.6, arc: 120, ease: "linear" }] },
      { id: "pop", text: "¡pop!", color: "#fff6c0", size: 26, show: [6, 8], fade: [0.1, 0.8],
        path: [{ t: 6, x: HOLE.x, y: HOLE.y }, { t: 8, x: HOLE.x, y: HOLE.y - 40 }] },
      { id: "proud", text: "♪", color: "#ffd65a", size: 20, show: [6.5, 9], fade: [0.3, 0.5],
        path: [{ t: 0, x: 0, y: -36, on: "cat" }], wobble: { y: 3, speed: 5 } }
    ],
    ropes: [{ a: "cat", b: "yarn", sag: 10, color: "#d98ab0", show: [1.6, 3.7] }],
    bursts: [{ at: "hole", t: 6, duration: 1.2, count: 4, size: 50, colors: ["#fff6c0", "#ff9447"] }],
    particles: [
      { at: "hole", style: "sparks", count: 14, every: 9, dur: 1.4, radius: 70, from: 6, to: 7.5,
        color: ["#ffd65a", "#d98ab0", "#ffffff"] },
      { at: "dogHome", style: "rise", count: 3, rate: 0.8, glyph: "♥", color: "#ff8fa8", height: 40, from: 6.5, to: 9.5 }
    ]
  },

  {
    id: "bhJar",
    title: "Historia · el astronauta lo guarda en un frasco",
    zone: "island",
    length: 13,
    manual: true,
    island: { scene: "idle", hide: { dog: [0, 13], astronaut: [0, 12.5] } },
    actors: [
      dogHome(0, 13),
      { id: "astro", sprite: "astronaut",
        path: [{ t: 0, x: -18, y: -26 }, { t: 1, x: -18, y: -40 }, { t: 3.6, x: HOLE.x - 50, y: HOLE.y + 20, ease: "inOut" },
               { t: 6.4, x: HOLE.x - 50, y: HOLE.y + 20 }, { t: 9.4, x: 140, y: -26, ease: "inOut" },
               { t: 10.4, x: 140, y: -26, flip: true }, { t: 12.4, x: -18, y: -26, ease: "linear" }],
        wobble: { from: 3.6, to: 6.4, y: 4, speed: 3 } },
      { id: "pack", path: [{ t: 0, x: 0, y: 30, on: "astro" }] },
      { id: "jar", sprite: "bh_jar", px: 4, show: [0.8, 13],
        path: [{ t: 0, x: 22, y: 0, on: "astro" }, { t: 10, x: 22, y: 0, on: "astro" }, { t: 10.4, x: 165, y: -12 }] },
      holeActor([[0, 1.3], [3.6, 1.3], [5.6, 0.22, 0, -2, "in", "jar"], [13, 0.22, 0, -2, "linear", "jar"]],
        { glow: { r: 40, color: "#ff9447", a: 0.2 } }),
      { id: "gotcha", text: "¡listo!", color: "#bfe8ff", size: 18, show: [5.8, 8], fade: [0.2, 0.5],
        path: [{ t: 0, x: 0, y: -50, on: "astro" }] }
    ],
    particles: [
      { at: "pack", style: "smoke", count: 8, rate: 2.5, drift: [0, 40], size: 0.35, color: ["#ff9447", "#ffd65a"],
        from: 1, to: 9.4 },
      { at: "dogHome", style: "rise", count: 3, rate: 0.8, glyph: "♥", color: "#ff8fa8", height: 40, from: 10, to: 12.5 }
    ]
  },

  {
    id: "bhDrift",
    title: "Historia · el agujero se va con hambre",
    zone: "island",
    length: 12,
    manual: true,
    island: { hide: { dog: [0, 12] } },
    actors: [
      dogHome(0, 12),
      holeActor([[0, 1.3], [5, 1.3, HOLE.x + 140, HOLE.y - 60], [6, 1.5, HOLE.x + 160, HOLE.y - 70],
                 [12, 0.4, HOLE.x + 760, HOLE.y - 330, "in"]], { fade: [0, 2] }),
      { id: "sat", sprite: "satellite", px: 3, show: [0, 5.8], spin: 120,
        path: [{ t: 0, x: HOLE.x + 520, y: HOLE.y - 180 }, { t: 3.6, x: HOLE.x + 300, y: HOLE.y - 100 },
               { t: 5.6, x: HOLE.x + 150, y: HOLE.y - 65, scale: 0.1, o: 0, ease: "in" }] },
      { id: "burp", text: "¡burp!", color: "#ffd65a", size: 22, show: [6.2, 8.4], fade: [0.2, 0.6],
        path: [{ t: 0, x: 40, y: -60, on: "hole" }] },
      { id: "bye", text: "!!", color: "#ff6a5a", size: 22, show: [1, 4], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -40, on: "dogHome" }], wobble: { y: 4, speed: 9 } }
    ]
  }
]

if (typeof module !== "undefined") module.exports = { ART: ART, EPISODES: EPISODES, HOLE: HOLE }
