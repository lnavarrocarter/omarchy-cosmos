.pragma library

// Stories around the planet (stories.js "satellite", "launch", "whale").
// Zone "planet": offsets from the planet's centre. The disc has a radius of
// 240 px (its top at y -240); the ring is an ellipse of about 375 x 112 px
// tilted 11.5 degrees, its right end near (+367, +75).

function moonlet() {
  var N = 12, c = 5.5, rows = []
  for (var y = 0; y < N; y++) {
    var line = ""
    for (var x = 0; x < N; x++) {
      var dx = x - c, dy = y - c, d = Math.sqrt(dx * dx + dy * dy)
      line += d > 5.8 ? "." : (dx + dy > 3 ? "m" : (x * 7 + y * 3) % 11 === 0 ? "m" : "M")
    }
    rows.push(line)
  }
  return { colors: { M: "#b9bcd6", m: "#7d809e" }, rows: rows }
}

var ART = { pl_moonlet: moonlet() }

var PAD = { x: 0, y: -268 }          // the rocket standing on top of the planet
var SAFE = { x: 420, y: -380 }       // a safe orbit for the satellite
var SURFACE = { x: 150, y: -190 }    // where a falling satellite hits
var MOONLET = { x: -420, y: -430 }
var RINGSPOT = { x: 367, y: 66 }
var WHALE = { x: 330, y: 40 }

function rocket(path, extra) {
  var a = { id: "rocket", sprite: "p2_rocketV", px: 4, path: path }
  for (var k in extra) a[k] = extra[k]
  return a
}

function whale(path, extra) {
  var a = { id: "whale", sprite: "p2_gasWhale", px: 4, path: path }
  for (var k in extra) a[k] = extra[k]
  return a
}

var EPISODES = [
  // ------------------------------------------------------------ satellite

  {
    id: "psCue",
    title: "Historia · un satélite echa chispas",
    zone: "planet",
    length: 5,
    manual: true,
    actors: [
      { id: "sat", sprite: "satellite", px: 4, fade: [1, 0], spin: 30, path: [{ t: 0, x: 330, y: -300 }],
        wobble: { y: 4, speed: 2 } },
      { id: "alert", text: "!", color: "#ff6a5a", size: 26, show: [1, 5], fade: [0.3, 0], blink: { every: 0.6, dur: 0.4 },
        path: [{ t: 0, x: 330, y: -350 }] }
    ],
    particles: [
      { at: "sat", style: "sparks", count: 6, every: 0.9, dur: 0.6, radius: 26, color: ["#ffd65a", "#ffffff"], from: 0.5, to: 5 }
    ]
  },

  {
    id: "psFizzle",
    title: "Historia · el satélite se arregla solo",
    zone: "planet",
    length: 4,
    manual: true,
    actors: [
      { id: "sat", sprite: "satellite", px: 4, fade: [0, 1.5],
        path: [{ t: 0, x: 330, y: -300 }, { t: 4, x: 700, y: -420, ease: "in" }] }
    ]
  },

  {
    id: "psFall",
    title: "Historia · el satélite cae",
    zone: "planet",
    length: 6,
    manual: true,
    actors: [
      { id: "surface", text: "·", color: "#ffffff", opacity: 0.08, path: [{ t: 0, x: SURFACE.x, y: SURFACE.y }] },
      { id: "sat", sprite: "satellite", px: 4, spin: 220, path: [{ t: 0, x: 330, y: -300 }, { t: 3, x: 290, y: -262, ease: "in" }] },
      { id: "uhoh", text: "¡ay ay ay!", color: "#ffd65a", size: 16, show: [0.6, 6], fade: [0.3, 0],
        path: [{ t: 0, x: 300, y: -330 }] }
    ],
    particles: [
      { at: "sat", style: "smoke", count: 6, rate: 2, drift: [40, -30], size: 0.5, from: 0.5, to: 6 }
    ]
  },

  {
    id: "psFixed",
    title: "Historia · el satélite a salvo",
    zone: "planet",
    length: 11,
    manual: true,
    actors: [
      { id: "sat", sprite: "satellite", px: 4,
        path: [{ t: 0, x: SAFE.x, y: SAFE.y, rot: 40 }, { t: 1.2, x: SAFE.x, y: SAFE.y, rot: 0, ease: "out" },
               { t: 7, x: SAFE.x, y: SAFE.y }, { t: 11, x: SAFE.x + 520, y: SAFE.y - 120, ease: "in" }] },
      { id: "astro", sprite: "astronaut", px: 3,
        path: [{ t: 0, x: SAFE.x + 420, y: SAFE.y - 200, flip: true }, { t: 3, x: SAFE.x + 40, y: SAFE.y - 10, ease: "out" },
               { t: 6.4, x: SAFE.x + 40, y: SAFE.y - 10 }, { t: 9.4, x: SAFE.x + 500, y: SAFE.y - 260, ease: "in", flip: false }] },
      { id: "pack", path: [{ t: 0, x: 10, y: 20, on: "astro" }] },
      { id: "clank", text: "¡clank!", color: "#bfe8ff", size: 18, show: [3.4, 5.6], fade: [0.1, 0.5],
        path: [{ t: 0, x: SAFE.x + 10, y: SAFE.y - 50 }] },
      { id: "song", text: "♪", color: "#ffd65a", size: 22, show: [6, 10], fade: [0.3, 0.6],
        path: [{ t: 0, x: 0, y: -30, on: "sat" }], wobble: { y: 4, speed: 4 } }
    ],
    particles: [
      { at: "sat", style: "sparks", count: 8, every: 0.7, dur: 0.5, radius: 22, color: ["#ffd65a", "#ffffff"], from: 3.4, to: 5.8 },
      { at: "pack", style: "smoke", count: 6, rate: 2.5, drift: [0, 30], size: 0.3, color: ["#ff9447", "#ffd65a"], from: 0, to: 10 }
    ]
  },

  {
    id: "psSplash",
    title: "Historia · el satélite se zambulle",
    zone: "planet",
    length: 10,
    manual: true,
    actors: [
      { id: "sat", sprite: "satellite", px: 4, spin: 400,
        path: [{ t: 0, x: SURFACE.x, y: SURFACE.y }, { t: 0.8, x: SURFACE.x - 20, y: SURFACE.y + 20, scale: 0.2, o: 0, ease: "in" },
               { t: 5, x: SURFACE.x - 20, y: SURFACE.y + 20, scale: 0.2, o: 0 }, { t: 5.2, x: SURFACE.x, y: SURFACE.y, scale: 1, o: 1 },
               { t: 10, x: SURFACE.x + 700, y: SURFACE.y - 360, arc: 160, ease: "out" }] },
      { id: "puff", sprite: "p2_puff", px: 4, show: [0.8, 3.6], fade: [0.2, 1.2],
        path: [{ t: 0.8, x: SURFACE.x, y: SURFACE.y - 10, scale: 0.4 }, { t: 3.6, x: SURFACE.x + 10, y: SURFACE.y - 60, scale: 1.3 }] },
      { id: "blub", text: "blub", color: "#bfe8ff", size: 18, show: [2.4, 4.6], fade: [0.2, 0.4],
        path: [{ t: 0, x: SURFACE.x - 40, y: SURFACE.y - 50 }], wobble: { y: 4, speed: 5 } },
      { id: "ouch", text: "¡ay!", color: "#ffd65a", size: 20, show: [5.4, 8], fade: [0.2, 0.5],
        path: [{ t: 0, x: 0, y: -34, on: "sat" }] }
    ],
    bursts: [{ at: "sat", t: 5.1, duration: 1.2, count: 4, size: 44, colors: ["#ffd65a", "#ff9447"] }],
    particles: [
      { at: "sat", style: "smoke", count: 8, rate: 3, drift: [-40, 20], size: 0.6, from: 5.2, to: 10 }
    ]
  },

  // ------------------------------------------------------------ launch

  {
    id: "plCue",
    title: "Historia · un cohete en la cima",
    zone: "planet",
    length: 5,
    manual: true,
    actors: [
      rocket([{ t: 0, x: PAD.x, y: PAD.y }], { fade: [1, 0] }),
      { id: "count", text: "3·2·1?", color: "#ffd65a", size: 18, show: [1, 5], fade: [0.4, 0], blink: { every: 1, dur: 0.7 },
        path: [{ t: 0, x: PAD.x, y: PAD.y - 64 }] }
    ]
  },

  {
    id: "plFizzle",
    title: "Historia · el cohete se cansa de esperar",
    zone: "planet",
    length: 3,
    manual: true,
    actors: [rocket([{ t: 0, x: PAD.x, y: PAD.y }, { t: 2.6, x: PAD.x, y: PAD.y + 40, ease: "in" }], { fade: [0, 1.4] })]
  },

  {
    id: "plFuel",
    title: "Historia · cargando los motores",
    zone: "planet",
    length: 6,
    manual: true,
    actors: [
      rocket([{ t: 0, x: PAD.x, y: PAD.y }], { wobble: { from: 1, to: 6, rot: 3, x: 2, xspeed: 40, speed: 30 } }),
      { id: "go", text: "¡más!", color: "#ffd65a", size: 16, show: [3, 6], fade: [0.3, 0], path: [{ t: 0, x: PAD.x + 60, y: PAD.y - 40 }] }
    ],
    particles: [
      { region: { x: PAD.x - 30, y: PAD.y + 20, w: 60, h: 14 }, style: "smoke", count: 10, rate: 2.5, drift: [30, -20], size: 0.6,
        color: ["#d8e6ff", "#a3a9c2"], from: 1, to: 6 }
    ]
  },

  {
    id: "plFlop",
    title: "Historia · el cohete hace plop",
    zone: "planet",
    length: 8,
    manual: true,
    actors: [
      rocket([{ t: 0, x: PAD.x, y: PAD.y }, { t: 0.8, x: PAD.x, y: PAD.y - 50, ease: "out" }, { t: 1.6, x: PAD.x, y: PAD.y, ease: "in" },
              { t: 2.8, x: PAD.x, y: PAD.y }, { t: 3.6, x: PAD.x + 26, y: PAD.y + 16, rot: 90, ease: "in" }, { t: 8, x: PAD.x + 26, y: PAD.y + 16 }],
        { fade: [0, 1.5] }),
      { id: "cough", text: "cof cof", color: "#d8e6ff", size: 16, show: [1.6, 3.4], fade: [0.2, 0.4], path: [{ t: 0, x: PAD.x - 60, y: PAD.y - 50 }] },
      { id: "plop", text: "plop", color: "#ffd65a", size: 18, show: [3.6, 6], fade: [0.1, 0.6], path: [{ t: 0, x: PAD.x + 70, y: PAD.y - 10 }] }
    ],
    particles: [
      { region: { x: PAD.x - 30, y: PAD.y + 10, w: 60, h: 20 }, style: "smoke", count: 8, rate: 3, drift: [10, -40], size: 0.8,
        color: ["#6b7290", "#a3a9c2"], from: 1.4, to: 3.4 }
    ]
  },

  {
    id: "plFly",
    title: "Historia · ¡despegue!",
    zone: "planet",
    length: 6,
    manual: true,
    actors: [
      rocket([{ t: 0, x: PAD.x, y: PAD.y - 50 }, { t: 2, x: PAD.x, y: -480, ease: "out" }], { wobble: { from: 2, to: 6, y: 5, speed: 2 } }),
      { id: "flame", path: [{ t: 0, x: 0, y: 34, on: "rocket" }] },
      { id: "moonlet", sprite: "pl_moonlet", px: 4, fade: [1.5, 0], glow: { r: 50, color: "#b9bcd6", a: 0.15 },
        path: [{ t: 0, x: MOONLET.x, y: MOONLET.y }], wobble: { y: 3, speed: 1 } },
      { id: "ringspot", sprite: "p2_flag", px: 4, fade: [1.5, 0], path: [{ t: 0, x: RINGSPOT.x, y: RINGSPOT.y - 20 }],
        wobble: { rot: 8, speed: 3 } }
    ],
    particles: [
      { at: "flame", style: "exhaust", forward: true, count: 8, rate: 4, reach: 40, from: 0, to: 2.4 },
      { at: "flame", style: "smoke", count: 6, rate: 2, drift: [0, 30], size: 0.4, from: 2.4, to: 6 }
    ]
  },

  {
    id: "plMoon",
    title: "Historia · una bandera en la luna",
    zone: "planet",
    length: 10,
    manual: true,
    actors: [
      { id: "moonlet", sprite: "pl_moonlet", px: 4, glow: { r: 50, color: "#b9bcd6", a: 0.15 }, fade: [0, 1.5],
        path: [{ t: 0, x: MOONLET.x, y: MOONLET.y }] },
      rocket([{ t: 0, x: PAD.x, y: -480 }, { t: 3, x: MOONLET.x + 4, y: MOONLET.y - 52, ease: "inOut" }, { t: 10, x: MOONLET.x + 4, y: MOONLET.y - 52 }],
        { fade: [0, 1.5] }),
      { id: "flame", path: [{ t: 0, x: 0, y: 34, on: "rocket" }] },
      { id: "flag", sprite: "p2_flag", px: 3, show: [3.8, 10], fade: [0.3, 1.5], path: [{ t: 3.8, x: MOONLET.x + 34, y: MOONLET.y - 30, scale: 0.2 },
        { t: 4.4, x: MOONLET.x + 34, y: MOONLET.y - 34, scale: 1, ease: "out" }] },
      { id: "mine", text: "¡mía!", color: "#ffd65a", size: 18, show: [4.4, 7.6], fade: [0.2, 0.5], path: [{ t: 0, x: MOONLET.x, y: MOONLET.y - 110 }] }
    ],
    particles: [
      { at: "flame", style: "exhaust", forward: true, count: 6, rate: 4, reach: 30, from: 0, to: 3 },
      { at: "flag", style: "twinkle", count: 5, rate: 1.5, color: "#ffd65a", size: 1.2, from: 4.4, to: 9 }
    ]
  },

  {
    id: "plRing",
    title: "Historia · surf en el anillo",
    zone: "planet",
    length: 11,
    manual: true,
    actors: [
      rocket([{ t: 0, x: PAD.x, y: -480 }, { t: 2.4, x: RINGSPOT.x, y: RINGSPOT.y - 30, ease: "inOut" }], { show: [0, 2.4] }),
      { id: "surfer", sprite: "p2_rocketV", px: 4, show: [2.4, 8.6],
        orbit: { x: 0, y: 0, rx: 372, ry: 112, tilt: 11.5, from: 10, to: 370, t0: 2.4, t1: 8.6, dy: -30, hideBehind: 240, ease: "inOut" } },
      rocket([{ t: 8.6, x: RINGSPOT.x, y: RINGSPOT.y - 30 }, { t: 11, x: RINGSPOT.x + 500, y: -500, ease: "in" }],
        { id: "away", show: [8.6, 11] }),
      { id: "wee", text: "¡wiii!", color: "#7df9ff", size: 20, show: [3, 8.4], fade: [0.3, 0.5], path: [{ t: 0, x: 0, y: -46, on: "surfer" }] }
    ],
    particles: [
      { at: "surfer", style: "twinkle", count: 8, rate: 3, color: ["#7df9ff", "#ffffff"], size: 1.2, trail: true, from: 2.4, to: 8.6 }
    ]
  },

  {
    id: "plLoop",
    title: "Historia · vueltas y paracaídas",
    zone: "planet",
    length: 13,
    manual: true,
    actors: [
      rocket([{ t: 0, x: PAD.x, y: -480 }], { show: [0, 0.4] }),
      { id: "looper", sprite: "p2_rocketV", px: 4, show: [0.4, 7.4],
        orbit: { x: 0, y: 0, rx: 330, ry: 330, from: -90, to: 630, t0: 0.4, t1: 7.4, dy: -150, ease: "inOut" } },
      rocket([{ t: 7.4, x: PAD.x, y: -480 }, { t: 12.4, x: PAD.x, y: PAD.y, ease: "out" }, { t: 13, x: PAD.x, y: PAD.y }],
        { id: "lander", show: [7.4, 13], fade: [0, 0.6] }),
      { id: "chute", sprite: "p2_chute", px: 4, show: [7.6, 12.6], fade: [0.3, 0.4], path: [{ t: 0, x: 0, y: -58, on: "lander" }],
        wobble: { rot: 6, speed: 2 } },
      { id: "dizzy", text: "@", color: "#fff6c0", size: 18, show: [7.6, 12.6], fade: [0.3, 0.4], spin: 360,
        path: [{ t: 0, x: 36, y: -10, on: "lander" }] }
    ],
    particles: [
      { at: "looper", style: "twinkle", count: 8, rate: 3, color: ["#ffd65a", "#ffffff"], size: 1.2, trail: true, from: 0.4, to: 7.4 }
    ]
  },

  // ------------------------------------------------------------ whale

  {
    id: "whCue",
    title: "Historia · una ballena canta en el anillo",
    zone: "planet",
    length: 5,
    manual: true,
    actors: [
      whale([{ t: 0, x: WHALE.x, y: WHALE.y, rot: -10 }], { fade: [1.2, 0], wobble: { rot: 3, speed: 1.5 } })
    ],
    particles: [
      { at: "whale", style: "rise", count: 4, rate: 1, glyph: "♪", color: "#7df9ff", height: 70, offset: [-30, -30], from: 0.8, to: 5 }
    ]
  },

  {
    id: "whFizzle",
    title: "Historia · la ballena se hunde en las nubes",
    zone: "planet",
    length: 3,
    manual: true,
    actors: [whale([{ t: 0, x: WHALE.x, y: WHALE.y, rot: -10 }, { t: 2.8, x: WHALE.x - 40, y: WHALE.y + 30 }], { fade: [0, 2] })]
  },

  {
    id: "whStuck",
    title: "Historia · la ballena enredada",
    zone: "planet",
    length: 6,
    manual: true,
    actors: [
      whale([{ t: 0, x: WHALE.x, y: WHALE.y, rot: -10 }], { wobble: { from: 0.6, to: 6, rot: 10, speed: 9, x: 4, xspeed: 11 } }),
      { id: "uuh", text: "¡uuuh!", color: "#7df9ff", size: 18, show: [0.6, 6], fade: [0.3, 0], path: [{ t: 0, x: WHALE.x - 40, y: WHALE.y - 60 }] }
    ],
    particles: [
      { at: "whale", style: "sparks", count: 6, every: 1.1, dur: 0.6, radius: 30, color: ["#a3a9c2", "#ffffff"], from: 0.6, to: 6 }
    ]
  },

  {
    id: "whFree",
    title: "Historia · la ballena libre",
    zone: "planet",
    length: 11,
    manual: true,
    actors: [
      whale([{ t: 0, x: WHALE.x + 30, y: WHALE.y - 60, rot: -10 }, { t: 3, x: 250, y: -360, rot: -20, arc: 40, ease: "out" },
             { t: 6, x: -150, y: -440, rot: 0, flip: false }, { t: 11, x: -900, y: -560, ease: "in" }], { fade: [0, 2] }),
      { id: "spout", path: [{ t: 0, x: 20, y: -26, on: "whale" }] },
      { id: "song", text: "♪♪", color: "#7df9ff", size: 20, show: [1, 7], fade: [0.3, 0.6], path: [{ t: 0, x: 0, y: -50, on: "whale" }] }
    ],
    particles: [
      { at: "spout", style: "spout", count: 10, rate: 2.5, color: ["#7df9ff", "#ffffff", "#ffd65a"], from: 1.5, to: 8 },
      { region: { x: -260, y: -320, w: 520, h: 120 }, style: "fall", count: 24, rate: 0.6, color: ["#7df9ff", "#ffd65a", "#ffffff"],
        height: 260, from: 3, to: 11 }
    ]
  },

  {
    id: "whNap",
    title: "Historia · la hamaca del anillo",
    zone: "planet",
    length: 11,
    manual: true,
    actors: [
      whale([{ t: 0, x: WHALE.x, y: WHALE.y, rot: -10 }, { t: 2, x: WHALE.x, y: WHALE.y + 6, rot: -6 }, { t: 9, x: WHALE.x, y: WHALE.y + 6 },
             { t: 11, x: WHALE.x - 30, y: WHALE.y + 40, rot: -2 }], { fade: [0, 2], wobble: { from: 2, to: 9, rot: 4, speed: 1, y: 3 } }),
      { id: "sigh", text: "…", color: "#dfe8ff", size: 18, show: [0.6, 2.4], fade: [0.2, 0.4], path: [{ t: 0, x: -30, y: -50, on: "whale" }] }
    ],
    particles: [
      { at: "whale", style: "rise", glyph: "z", color: "#bfe8ff", height: 50, count: 3, rate: 0.7, offset: [-40, -20], from: 2.4, to: 9.5 }
    ]
  }
]

if (typeof module !== "undefined") module.exports = { ART: ART, EPISODES: EPISODES, PAD: PAD, SAFE: SAFE, SURFACE: SURFACE }
