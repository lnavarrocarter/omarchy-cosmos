.pragma library

// Stories around the station (stories.js "adrift" and "blackout"). Zone
// "station": offsets from the station's centre. Every model (wheel, torus,
// spire, citadel) fits within about 240 px of it, so these play just
// outside: the left side (-260 and beyond) and the right side (+280).

var ART = {
  st_gen: { colors: { b: "#3d4466", c: "#5b6488", y: "#ffd65a", k: "#1a1d2e" },
    rows: [".kkkkkkk..", "kccccccck.", "kcyyyyyck.", "kcykkkyckk", "kcyyyyyckk", "kccccccck.", ".kkkkkkk..", "..k...k..."] },
  st_crank: { colors: { y: "#ffd65a", g: "#a3a9c2" }, rows: ["..yy", "..g.", "..g.", "ggg."] },
  st_bulb: { colors: { y: "#fff6c0", o: "#ffd65a", g: "#a3a9c2" }, rows: [".yyy.", "yyoyy", "yyoyy", ".yyy.", ".ggg.", ".ggg."] },
  st_bulbOff: { colors: { y: "#4a4f6a", o: "#2d3045", g: "#a3a9c2" }, rows: [".yyy.", "yyoyy", "yyoyy", ".yyy.", ".ggg.", ".ggg."] }
}

var HATCH = { x: -250, y: -40 }

function crew(id, path, extra) {
  var a = { id: id, sprite: "astronaut", px: 3, path: path }
  for (var k in extra) a[k] = extra[k]
  return a
}

var EPISODES = [
  // ------------------------------------------------------------ adrift

  {
    id: "sdCue",
    title: "Historia · un SOS junto a la estación",
    zone: "station",
    length: 5,
    manual: true,
    actors: [
      { id: "sos", text: "SOS", color: "#ff6a5a", size: 22, fade: [1, 0], glow: { r: 40, color: "#ff4d4d", a: 0.25 },
        path: [{ t: 0, x: HATCH.x - 40, y: HATCH.y - 70 }], wobble: { y: 3, speed: 6, rot: 6 } },
      crew("astro", [{ t: 0, x: HATCH.x - 50, y: HATCH.y + 10 }], { wobble: { y: 4, speed: 1.5, rot: 8 } }),
      { id: "clip", path: [{ t: 0, x: HATCH.x, y: HATCH.y }] }
    ],
    ropes: [{ a: "clip", b: "astro", sag: 10, color: "#d8e6ff" }]
  },

  {
    id: "sdFizzle",
    title: "Historia · el SOS se apaga",
    zone: "station",
    length: 3,
    manual: true,
    actors: [
      { id: "sos", text: "OK", color: "#9be37a", size: 22, fade: [0, 1.5], path: [{ t: 0, x: HATCH.x - 40, y: HATCH.y - 70 }] },
      crew("astro", [{ t: 0, x: HATCH.x - 50, y: HATCH.y + 10 }, { t: 2.6, x: HATCH.x + 10, y: HATCH.y }], { fade: [0, 0.6] }),
      { id: "clip", path: [{ t: 0, x: HATCH.x, y: HATCH.y }] }
    ],
    ropes: [{ a: "clip", b: "astro", sag: 10, color: "#d8e6ff" }]
  },

  {
    id: "sdDrift",
    title: "Historia · el astronauta a la deriva",
    zone: "station",
    length: 8,
    manual: true,
    actors: [
      { id: "void", text: "·", color: "#ffffff", opacity: 0.08, path: [{ t: 0, x: -820, y: -300 }] },
      { id: "clip", path: [{ t: 0, x: HATCH.x, y: HATCH.y }] },
      crew("astro", [{ t: 0, x: HATCH.x - 50, y: HATCH.y + 10 }, { t: 1.4, x: HATCH.x - 60, y: HATCH.y + 10 },
                     { t: 5, x: HATCH.x - 230, y: HATCH.y - 90, ease: "out" }], { spin: 50 }),
      { id: "snap", text: "¡tac!", color: "#ffd65a", size: 18, show: [1.3, 2.6], fade: [0.1, 0.5],
        path: [{ t: 0, x: HATCH.x - 30, y: HATCH.y - 30 }] },
      { id: "help", text: "¡ayuda!", color: "#ffd65a", size: 16, show: [3, 8], fade: [0.3, 0],
        path: [{ t: 0, x: HATCH.x - 230, y: HATCH.y - 130 }] }
    ],
    ropes: [{ a: "clip", b: "astro", sag: 6, color: "#d8e6ff", show: [0, 1.4] }]
  },

  {
    id: "sdSaved",
    title: "Historia · de vuelta a la escotilla",
    zone: "station",
    length: 9,
    manual: true,
    actors: [
      crew("astro", [{ t: 0, x: HATCH.x - 40, y: HATCH.y - 10 }, { t: 1.6, x: HATCH.x - 30, y: HATCH.y + 6, rot: 0, ease: "out" },
                     { t: 7, x: HATCH.x - 30, y: HATCH.y + 6 }, { t: 9, x: HATCH.x + 20, y: HATCH.y, o: 0 }]),
      crew("mate", [{ t: 1.6, x: HATCH.x + 20, y: HATCH.y, o: 0 }, { t: 2.6, x: HATCH.x - 6, y: HATCH.y + 2, o: 1, flip: true },
                    { t: 7, x: HATCH.x - 6, y: HATCH.y + 2 }, { t: 8.6, x: HATCH.x + 20, y: HATCH.y, o: 0 }], { show: [1.6, 9] }),
      { id: "phew", text: "¡uf!", color: "#bfe8ff", size: 18, show: [1.4, 3.6], fade: [0.2, 0.5],
        path: [{ t: 0, x: 0, y: -40, on: "astro" }] }
    ],
    particles: [
      { at: "astro", style: "rise", count: 4, rate: 0.9, glyph: "♥", color: "#ff8fa8", height: 50, from: 3, to: 7, offset: [14, -20] }
    ]
  },

  {
    id: "sdUfo",
    title: "Historia · lo trae un ovni",
    zone: "station",
    length: 16,
    manual: true,
    actors: [
      crew("astro", [{ t: 0, x: -820, y: -300 }, { t: 2, x: -800, y: -290 }, { t: 4.6, x: -800, y: -380, ease: "in" },
                     { t: 4.8, x: 0, y: 14, on: "ufo", o: 1 }, { t: 9.6, x: 0, y: 14, on: "ufo" },
                     { t: 11.2, x: HATCH.x - 30, y: HATCH.y + 6, ease: "out" }, { t: 16, x: HATCH.x - 30, y: HATCH.y + 6 }],
        { spin: 0, wobble: { from: 0, to: 4.6, rot: 20, speed: 2 } }),
      { id: "ufo", sprite: "ufo0", px: 4, show: [1, 13.5], fade: [0, 1.5],
        path: [{ t: 1, x: -1300, y: -520 }, { t: 3, x: -800, y: -450, ease: "out" }, { t: 5, x: -800, y: -450 },
               { t: 9.6, x: HATCH.x - 40, y: HATCH.y - 80, ease: "inOut" }, { t: 11.5, x: HATCH.x - 40, y: HATCH.y - 80 },
               { t: 13.5, x: HATCH.x - 600, y: HATCH.y - 400, ease: "in" }] },
      { id: "cow", sprite: "cow", px: 3, show: [10.6, 16], fade: [0.4, 0],
        path: [{ t: 10.6, x: 0, y: 30, on: "ufo" }, { t: 11.6, x: HATCH.x - 80, y: HATCH.y + 10, ease: "out" }],
        wobble: { from: 11.6, to: 16, y: 3, speed: 2, rot: 6 } },
      { id: "moo", text: "muu", color: "#ffffff", size: 16, show: [12, 15], fade: [0.2, 0.5],
        path: [{ t: 0, x: 0, y: -30, on: "cow" }] },
      { id: "wave", text: "¡chao!", color: "#9be37a", size: 16, show: [11.6, 14], fade: [0.2, 0.4],
        path: [{ t: 0, x: 0, y: -40, on: "astro" }] }
    ],
    beams: [{ src: "ufo", dst: "astro", show: [3.2, 4.8], color: "#9ff8ff", srcOffset: [0, 16] }]
  },

  // ------------------------------------------------------------ blackout

  {
    id: "boCue",
    title: "Historia · parpadean las luces",
    zone: "station",
    length: 5,
    manual: true,
    actors: [
      { id: "shade", text: "", glow: { r: 300, color: "#000000", a: 0.35 }, blink: { every: 0.7, dur: 0.35 },
        path: [{ t: 0, x: 0, y: 0 }] },
      { id: "bolt", text: "⚡", color: "#ffd65a", size: 34, glow: { r: 46, color: "#ffd65a", a: 0.22 }, fade: [1, 0],
        path: [{ t: 0, x: 290, y: -200 }], wobble: { y: 5, speed: 3, rot: 10 } }
    ]
  },

  {
    id: "boFizzle",
    title: "Historia · vuelve la luz sola",
    zone: "station",
    length: 3,
    manual: true,
    actors: [
      { id: "bolt", text: "⚡", color: "#ffd65a", size: 34, fade: [0, 1.6], show: [0, 2], path: [{ t: 0, x: 290, y: -200 }] }
    ]
  },

  {
    id: "boCrank",
    title: "Historia · la manivela del generador",
    zone: "station",
    length: 7,
    manual: true,
    actors: [
      { id: "shade", text: "", glow: { r: 320, color: "#000000", a: 0.5 }, fade: [1.2, 0], path: [{ t: 0, x: 0, y: 0 }] },
      { id: "gen", sprite: "st_gen", px: 4, fade: [0.8, 0], path: [{ t: 0, x: 320, y: -40 }] },
      { id: "crank", sprite: "st_crank", px: 4, fade: [0.8, 0], spin: 90, path: [{ t: 0, x: 362, y: -46 }] },
      { id: "bulb", sprite: "st_bulbOff", px: 4, fade: [0.8, 0], path: [{ t: 0, x: 320, y: -110 }] },
      crew("astro", [{ t: 0, x: 420, y: -160, o: 0 }, { t: 2, x: 384, y: -36, o: 1, ease: "out", flip: true }, { t: 7, x: 384, y: -36 }],
        { wobble: { from: 4, to: 7, rot: 12, speed: 10 } }),
      { id: "hmm", text: "¿?", color: "#bfe8ff", size: 18, show: [2, 4], fade: [0.2, 0.4], path: [{ t: 0, x: 0, y: -40, on: "astro" }] }
    ]
  },

  {
    id: "boLights",
    title: "Historia · ¡se hizo la luz!",
    zone: "station",
    length: 9,
    manual: true,
    actors: [
      { id: "shade", text: "", glow: { r: 320, color: "#000000", a: 0.5 }, show: [0, 1], fade: [0, 0.8], path: [{ t: 0, x: 0, y: 0 }] },
      { id: "gen", sprite: "st_gen", px: 4, fade: [0, 1.5], path: [{ t: 0, x: 320, y: -40 }] },
      { id: "bulb", sprite: "st_bulb", px: 4, fade: [0, 1.5], glow: { r: 70, color: "#fff6c0", a: 0.16 },
        path: [{ t: 0, x: 320, y: -110 }], wobble: { from: 0, to: 2, y: 4, speed: 12 } },
      crew("astro", [{ t: 0, x: 384, y: -36, flip: true }, { t: 1, x: 384, y: -80, ease: "out" }, { t: 1.6, x: 384, y: -36, ease: "in" },
                     { t: 7, x: 384, y: -36 }, { t: 9, x: 440, y: -170, o: 0 }]),
      { id: "yay", text: "¡luz!", color: "#fff6c0", size: 22, show: [0.6, 4], fade: [0.2, 0.6], path: [{ t: 0, x: 320, y: -170 }] }
    ],
    particles: [
      { region: { x: -260, y: -280, w: 640, h: 520 }, style: "sparks", count: 14, every: 1.2, dur: 1.1, radius: 50,
        color: ["#ffd65a", "#ff8fa8", "#7df9ff", "#9be37a"], from: 1, to: 7 },
      { at: "bulb", style: "twinkle", count: 6, rate: 2, color: "#fff6c0", size: 1.3, from: 0.5, to: 8 }
    ]
  },

  {
    id: "boFireflies",
    title: "Historia · luciérnagas al rescate",
    zone: "station",
    length: 12,
    manual: true,
    actors: [
      { id: "shade", text: "", glow: { r: 320, color: "#000000", a: 0.5 }, show: [0, 10], fade: [0, 4], path: [{ t: 0, x: 0, y: 0 }] },
      { id: "gen", sprite: "st_gen", px: 4, fade: [0, 2], show: [0, 10], path: [{ t: 0, x: 320, y: -40 }] },
      { id: "bulb", sprite: "st_bulbOff", px: 4, fade: [0, 2], show: [0, 10], path: [{ t: 0, x: 320, y: -110 }] },
      crew("astro", [{ t: 0, x: 384, y: -36, flip: true }, { t: 3, x: 384, y: -36 }, { t: 4, x: 384, y: -60 }, { t: 12, x: 384, y: -60 }],
        { fade: [0, 2] }),
      { id: "wow", text: "¡oh!", color: "#fff6c0", size: 18, show: [4, 6.5], fade: [0.2, 0.5], path: [{ t: 0, x: 0, y: -40, on: "astro" }] }
    ],
    particles: [
      { region: { x: -700, y: -420, w: 300, h: 300 }, style: "twinkle", count: 10, rate: 1.4, color: "#fff6c0", size: 1.4, from: 0, to: 4 },
      { region: { x: -280, y: -280, w: 560, h: 560 }, style: "twinkle", count: 30, rate: 0.8, color: ["#fff6c0", "#ffd65a", "#bfe8ff"],
        size: 1.6, from: 3, to: 12 },
      { region: { x: -280, y: -280, w: 560, h: 560 }, style: "rise", count: 12, rate: 0.5, color: "#fff6c0", height: 30, from: 3, to: 12 }
    ]
  }
]

if (typeof module !== "undefined") module.exports = { ART: ART, EPISODES: EPISODES, HATCH: HATCH }
