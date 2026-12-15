import QtQuick
import "planetfx.js" as Fx
import "looks.js" as Looks

// The planet's own life, drawn over its disc: something different for each
// style, attached to the turning surface, plus its rare big moment
// (sim.planetEvent). Everything is in 3 px blocks, like the sprite.
//
// The item sits on the disc's centre; children place themselves around it.
Item {
  id: fx

  property var sim
  property real t: 0
  readonly property real rad: 240
  readonly property int px: 3
  // Effects read better in 2x2 sprite pixels at desktop distance.
  readonly property int blk: 6
  readonly property var spec: sim && sim.look ? sim.look.planet : null
  readonly property string style: spec ? spec.style : "bands"
  readonly property int seed: spec ? (spec.seed || 0) : 0
  readonly property var colors: spec && spec.colors ? spec.colors : ["#d98e5a", "#f1d3a1", "#b5653f", "#e8b980", "#8c4a3a", "#f0c48c"]
  readonly property real spin: sim ? sim.planetSpin : 0
  readonly property var lightDir: sim && sim.planetLight ? sim.planetLight.dir : null
  // How dark the sky is: 0 at noon, 1 on a moonless night.
  readonly property real dark: sim && sim.planetLight ? 1 - sim.planetLight.level : 0
  readonly property bool on: !!sim && sim.cfg.planetFx !== false
  // The planet's character (looks.js): how fast it lives, and its marks.
  readonly property real pace: Looks.pace(spec ? spec.mood : "")
  readonly property var features: spec && Array.isArray(spec.features) ? spec.features : []
  readonly property color accent: spec && spec.spot ? spec.spot : "#7dffb0"

  readonly property var ev: sim ? sim.planetEvent : null
  readonly property real evAge: ev ? t - ev.at : -1
  readonly property real evAmp: ev ? Fx.envelope(evAge, ev.length) : 0
  readonly property var evAt: ev ? Fx.project(ev.lon, ev.lat, spin, rad) : ({ x: 0, y: 0, front: -1 })

  visible: on
  width: 0; height: 0

  function at(lon, lat) { return Fx.project(lon, lat, spin, rad) }
  function lit(p) { return Fx.lit(p, rad, lightDir) }
  function h(n) { return Fx.hash(n) }
  function snap(v) { return Math.round(v / px) * px }

  // One block of the effect.
  component Px: Rectangle { width: fx.blk; height: fx.blk; antialiasing: false }

  // A pixel cloud: three rows, wider in the middle, squeezed by `k` towards
  // the limb. Clouds, dust storms.
  component Puff: Item {
    id: pu
    property color tint: "#f2f8ff"
    property real k: 1
    property real big: 1
    property real shade: 1
    Repeater {
      model: [[-2, -1, 4], [-4, 0, 8], [-3, 1, 6], [1, -2, 2]]
      Rectangle {
        required property var modelData
        antialiasing: false
        readonly property real u: fx.blk * pu.big
        x: fx.snap(modelData[0] * u * pu.k); y: fx.snap(modelData[1] * u)
        width: Math.max(fx.blk, fx.snap(modelData[2] * u * pu.k)); height: fx.snap(u)
        color: modelData[1] === 1 ? Qt.darker(pu.tint, 1.12) : pu.tint
        opacity: 0.3 + 0.7 * pu.shade
      }
    }
  }

  // A burst of blocks thrown up from a point and pulled back: lava, sparks,
  // geysers. `age` runs from 0; nothing shows once every block has landed.
  component Fountain: Item {
    id: fo
    property real age: -1
    property int count: 6
    property real spread: 1.2
    property real speed: 60
    property real gravity: 70
    property real life: 1.6
    property real size: 6
    property real stagger: 0.05
    property int seedN: 0
    property var tones: ["#fff4b0", "#ffb347", "#ff6a2b", "#8a2a1a"]
    visible: age >= 0 && age < life + count * stagger
    // The vent glows while it throws.
    Rectangle {
      readonly property real g: Math.max(0, 1 - Math.max(0, fo.age) / fo.life)
      width: fo.size * 5; height: width; radius: width / 2
      x: -width / 2; y: -height / 2
      color: fo.tones[1]; opacity: 0.35 * g
    }
    Repeater {
      model: fo.count
      Rectangle {
        required property int index
        readonly property real a: fo.age - index * fo.stagger
        readonly property real dir: -Math.PI / 2 + (Fx.hash(fo.seedN * 7 + index * 3.7) - 0.5) * fo.spread
        readonly property real v: fo.speed * (0.55 + 0.45 * Fx.hash(fo.seedN * 11 + index * 5.3))
        visible: a >= 0 && a < fo.life
        width: fo.size; height: fo.size; antialiasing: false
        x: fx.snap(Math.cos(dir) * v * a) - width / 2
        y: fx.snap(Math.sin(dir) * v * a + fo.gravity * a * a / 2) - height / 2
        color: fo.tones[Math.min(fo.tones.length - 1, Math.floor(Math.max(0, a) / fo.life * fo.tones.length))]
        opacity: 1 - Math.max(0, a) / fo.life * 0.6
      }
    }
  }

  // ------------------------------------------------ character: aurora, moonlet

  // Aurora: curtains of light round both poles, swaying.
  Repeater {
    model: fx.features.indexOf("aurora") >= 0 ? 48 : 0
    Item {
      required property int index
      readonly property bool north: index < 24
      readonly property real lon: (index % 24) * Math.PI * 2 / 24 + fx.t * 0.08 * fx.pace
      readonly property var p: fx.at(lon, north ? -0.9 : 0.9)
      readonly property real sway: 0.5 + 0.5 * Math.sin(fx.t * 1.3 * fx.pace + index * 0.9)
      visible: p.front > 0.05
      x: fx.snap(p.x); y: fx.snap(p.y)
      Repeater {
        model: 3
        Px {
          required property int index
          y: (parent.north ? -1 : 1) * fx.snap(index * fx.blk * (1 + parent.sway))
          color: index === 0 ? "#ffffff" : fx.accent
          opacity: (0.55 - index * 0.15) * (0.5 + 0.5 * parent.sway) * (0.45 + 0.55 * fx.dark)
        }
      }
    }
  }

  // A small moon of its own, close in, hidden while it passes behind.
  Item {
    id: moonlet
    readonly property real a: fx.t * 0.22 * fx.pace + fx.seed
    readonly property real r: fx.rad * 1.5
    readonly property real mx: Math.cos(a) * r
    readonly property real my: Math.sin(a) * r * 0.28 - fx.rad * 0.12
    visible: fx.features.indexOf("moonlet") >= 0 && (Math.sin(a) > 0 || Math.abs(mx) > fx.rad * 1.04)
    x: fx.snap(mx); y: fx.snap(my)
    Rectangle {
      x: -15; y: -15; width: 30; height: 30; radius: 15
      color: fx.colors[Math.min(1, fx.colors.length - 1)]
      // Its night side, away from the planet's sun.
      Rectangle {
        x: parent.width * 0.45; y: 0; width: parent.width * 0.55; height: parent.height
        radius: parent.radius; color: "#1a1428"; opacity: 0.55
      }
    }
  }

  // ------------------------------------------------ gas giants: wisps, vortex

  Repeater {
    model: fx.style === "bands" || fx.style === "storm" ? 7 : 0
    Rectangle {
      required property int index
      readonly property var p: fx.at(index * 0.9 + fx.t * 0.012 * fx.pace * (1 + (index % 3) * 0.4), (Fx.hash(fx.seed + index * 5) - 0.5) * 1.5)
      visible: p.front > 0.12
      antialiasing: false
      width: fx.snap((30 + 30 * Fx.hash(index * 3)) * p.front) + fx.blk
      height: fx.blk
      x: fx.snap(p.x) - width / 2; y: fx.snap(p.y)
      color: fx.colors[1]
      opacity: (0.35 + 0.2 * Math.sin(fx.t * 0.7 + index)) * (0.35 + 0.65 * fx.lit(p))
    }
  }

  // The storm giant's great spot turns.
  Item {
    id: vortex
    readonly property var p: fx.at(0.45, 0.32)
    visible: fx.style === "storm" && p.front > 0.15
    x: p.x; y: p.y
    Repeater {
      model: 12
      Px {
        required property int index
        readonly property real a: index * Math.PI * 2 / 12 + fx.t * 0.5 + (index % 2) * 0.3
        readonly property real r: index % 2 ? 0.55 : 0.85
        x: fx.snap(Math.cos(a) * 80 * r * vortex.p.front) - 3; y: fx.snap(Math.sin(a) * 32 * r) - 3
        color: index % 3 ? Qt.lighter(fx.spec ? fx.spec.spot || "#c2453a" : "#c2453a", 1.35) : "#fff0e0"
        opacity: 0.85 * (0.35 + 0.65 * fx.lit(vortex.p))
      }
    }
  }

  // ------------------------------------------------ clouds and the ocean's glint

  // Clouds: the RAM in use (machine.js) on any world, ash over lava; with
  // the computer left out, only the ocean world has its usual nine.
  readonly property int clouds: sim && sim.planetClouds >= 0 ? sim.planetClouds : (style === "ocean" ? 9 : 0)
  Repeater {
    model: fx.clouds
    Puff {
      tint: fx.style === "lava" ? "#8f8794" : fx.style === "tech" ? "#d8e4f0" : "#f2f8ff"
      required property int index
      readonly property var p: fx.at(index * 0.72 + fx.t * 0.02 * fx.pace, (Fx.hash(fx.seed * 3 + index * 7) - 0.5) * 1.4)
      visible: p.front > 0.08
      x: fx.snap(p.x); y: fx.snap(p.y)
      k: Math.max(0.2, p.front); big: 0.8 + 0.5 * Fx.hash(index * 5)
      shade: fx.lit(p)
      opacity: 0.9 * Math.min(1, p.front * 3)
    }
  }

  // Where the sun mirrors on the sea.
  Item {
    id: glint
    readonly property var n: {
      if (!fx.lightDir) return [-0.35, -0.3, 0.88]
      var v = [fx.lightDir[0], fx.lightDir[1], fx.lightDir[2] + 1]
      var m = Math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
      return [v[0] / m, v[1] / m, v[2] / m]
    }
    visible: fx.style === "ocean" && fx.dark < 0.55
    x: fx.snap(n[0] * fx.rad); y: fx.snap(n[1] * fx.rad)
    opacity: (0.55 + 0.45 * Math.sin(fx.t * 3.1)) * (1 - fx.dark)
    Px { x: -3; y: -9; color: "#ffffff" }
    Px { x: -9; y: -3; color: "#ffffff" }
    Px { x: -3; y: -3; color: "#ffffff" }
    Px { x: 3; y: -3; color: "#ffffff" }
    Px { x: -3; y: 3; color: "#ffffff" }
  }

  // ------------------------------------------------ lava: vents erupt

  Repeater {
    model: fx.style === "lava" ? Fx.spots(fx.seed + 5, 6, 0.7) : []
    Fountain {
      required property var modelData
      readonly property var p: fx.at(modelData.lon, modelData.lat)
      readonly property real cycle: 7 + modelData.i * 1.7
      visible: p.front > 0.05 && age >= 0 && age < life + count * stagger
      x: fx.snap(p.x); y: fx.snap(p.y)
      age: ((fx.t + modelData.i * 2.3) % cycle) - (cycle - 2.6)
      seedN: modelData.i * 13 + Math.floor((fx.t + modelData.i * 2.3) / cycle)
      count: 10; speed: 55 + 35 * p.front; gravity: 55; life: 2.2; spread: 1.5
    }
  }

  // Embers glow brighter on the night side.
  Repeater {
    model: fx.style === "lava" ? Fx.spots(fx.seed + 9, 14, 0.85) : []
    Px {
      required property var modelData
      readonly property var p: fx.at(modelData.lon, modelData.lat)
      visible: p.front > 0.1
      x: fx.snap(p.x); y: fx.snap(p.y)
      color: modelData.i % 3 ? "#ff8a3a" : "#ffe08a"
      opacity: (0.25 + 0.6 * (1 - fx.lit(p))) * (0.5 + 0.5 * Math.sin(fx.t * (1.3 + modelData.i * 0.21) + modelData.i))
    }
  }

  // ------------------------------------------------ ice: sparkle and aurora

  Repeater {
    model: fx.style === "ice" ? Fx.spots(fx.seed + 2, 16, 0.85) : []
    Item {
      required property var modelData
      readonly property var p: fx.at(modelData.lon, modelData.lat)
      readonly property real tw: Math.max(0, Math.sin(fx.t * (0.9 + modelData.i * 0.13) + modelData.i * 2.1))
      visible: p.front > 0.2 && tw > 0.55 && fx.lit(p) > 0.25
      x: fx.snap(p.x); y: fx.snap(p.y)
      opacity: (tw - 0.55) / 0.45
      Px { x: -3; y: -3; color: "#ffffff" }
      Px { x: -3; y: -9; color: "#dff6ff"; visible: parent.tw > 0.85 }
      Px { x: -3; y: 3; color: "#dff6ff"; visible: parent.tw > 0.85 }
      Px { x: -9; y: -3; color: "#dff6ff"; visible: parent.tw > 0.85 }
      Px { x: 3; y: -3; color: "#dff6ff"; visible: parent.tw > 0.85 }
    }
  }

  // Curtains over the north pole, brightest at night.
  Repeater {
    model: fx.style === "ice" ? 22 : 0
    Rectangle {
      required property int index
      readonly property real u: (index / 21 - 0.5) * 1.5
      readonly property real wave: Math.sin(fx.t * 0.8 + index * 0.55) + 0.5 * Math.sin(fx.t * 1.7 - index * 0.9)
      id: curtain
      readonly property color tint: index % 4 === 1 ? "#7ad8ff" : "#7dffb0"
      antialiasing: false
      width: fx.blk
      height: fx.snap(40 + 18 * wave)
      x: fx.snap(u * fx.rad * 0.62)
      y: fx.snap(-fx.rad * 0.98 + Math.abs(u) * 50 + wave * 4) - height
      gradient: Gradient {
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 0.6; color: curtain.tint }
        GradientStop { position: 1; color: Qt.lighter(curtain.tint, 1.3) }
      }
      opacity: (0.35 + 0.45 * fx.dark) * (0.6 + 0.4 * Math.sin(fx.t * 1.1 + index))
    }
  }

  // ------------------------------------------------ rocky: dust and flashes

  // A dust storm rolls round the planet along one band.
  Repeater {
    model: fx.style === "rocky" ? 7 : 0
    Puff {
      required property int index
      readonly property var p: fx.at(index * 0.34 + fx.t * 0.03, 0.2 + 0.12 * Math.sin(index * 1.7) + 0.05 * Math.sin(fx.t * 0.2))
      visible: p.front > 0.1
      x: fx.snap(p.x); y: fx.snap(p.y)
      k: Math.max(0.2, p.front); big: 0.9 + 0.4 * Fx.hash(index * 3)
      tint: Qt.lighter(fx.colors[Math.min(1, fx.colors.length - 1)], 1.45)
      shade: fx.lit(p)
      opacity: 0.7 * (0.6 + 0.4 * Math.sin(fx.t * 0.4 + index)) * Math.min(1, p.front * 3)
    }
  }

  // A small impact somewhere every few seconds.
  Item {
    id: impact
    readonly property real cycle: 6.5
    readonly property int n: Math.floor(fx.t / cycle)
    readonly property real a: fx.t - n * cycle
    readonly property var p: fx.at(fx.spin + (Fx.hash(n * 3) - 0.5) * 2.4, (Fx.hash(n * 7) - 0.5) * 1.4)
    visible: fx.style === "rocky" && a < 0.8 && p.front > 0.15
    x: fx.snap(p.x); y: fx.snap(p.y)
    Rectangle {
      readonly property real s: 6 + impact.a * 50
      x: -s / 2; y: -s / 2; width: s; height: s; radius: s / 2
      color: Qt.rgba(1, 0.75, 0.45, 0.25); border.color: "#ffcf8a"; border.width: 3
      opacity: 1 - impact.a / 0.8
    }
    Px { x: -3; y: -3; color: "#fff4d0"; opacity: 1 - impact.a / 0.4 }
  }

  // ------------------------------------------------ crystal: prism glints

  Repeater {
    model: fx.style === "crystal" ? Fx.spots(fx.seed + 4, 14, 0.85) : []
    Item {
      required property var modelData
      readonly property var p: fx.at(modelData.lon, modelData.lat)
      readonly property real tw: Math.max(0, Math.sin(fx.t * (0.7 + modelData.i * 0.11) + modelData.i * 1.3))
      readonly property color hue: Qt.hsla(((fx.t * 0.08 + modelData.i * 0.17) % 1), 0.9, 0.72, 1)
      visible: p.front > 0.15 && tw > 0.4
      x: fx.snap(p.x); y: fx.snap(p.y)
      opacity: (tw - 0.4) / 0.6 * (0.5 + 0.5 * fx.lit(p))
      Px { x: -3; y: -3; color: "#ffffff" }
      Repeater {
        model: [[0, -1], [0, 1], [-1, 0], [1, 0], [0, -2], [0, 2]]
        Px {
          required property var modelData
          required property int index
          visible: index < 4 || parent.tw > 0.85
          x: -3 + modelData[0] * fx.blk; y: -3 + modelData[1] * fx.blk
          color: parent.hue
        }
      }
    }
  }

  // ------------------------------------------------ tech: beacons and sparks

  Repeater {
    model: fx.style === "tech" ? Fx.spots(fx.seed + 8, 14, 0.8) : []
    Px {
      required property var modelData
      readonly property var p: fx.at(modelData.lon, modelData.lat)
      readonly property real ph: (fx.t * (0.6 + modelData.i * 0.05) + modelData.i * 0.37) % 1
      visible: p.front > 0.12 && ph < 0.18
      x: fx.snap(p.x) - 3; y: fx.snap(p.y) - 3
      color: modelData.i % 4 ? "#ff4a4a" : "#e6f4ff"
      opacity: 0.55 + 0.45 * (1 - fx.lit(p))
      Rectangle { x: -6; y: -6; width: 18; height: 18; radius: 9; color: parent.color; opacity: 0.3 }
    }
  }

  Repeater {
    model: fx.style === "tech" ? Fx.spots(fx.seed + 3, 4, 0.6) : []
    Fountain {
      required property var modelData
      readonly property var p: fx.at(modelData.lon, modelData.lat)
      readonly property real cycle: 4.5 + modelData.i * 1.3
      visible: p.front > 0.1 && age >= 0 && age < life + count * stagger
      x: fx.snap(p.x); y: fx.snap(p.y)
      age: ((fx.t + modelData.i * 1.9) % cycle) - (cycle - 1.1)
      seedN: modelData.i * 17 + Math.floor((fx.t + modelData.i * 1.9) / cycle)
      count: 5; speed: 40; gravity: 60; life: 0.8; spread: 2.6; stagger: 0.02
      tones: ["#ffffff", "#fff2a0", "#ffb84a"]
    }
  }

  // ------------------------------------------------ the big moment

  Item {
    id: big
    readonly property string kind: fx.ev ? fx.ev.kind : ""
    readonly property var p: fx.evAt
    readonly property real amp: fx.evAmp
    readonly property real age: fx.evAge
    visible: fx.ev !== null && amp > 0

    // Gas giants: lightning crowds into one storm cell.
    Repeater {
      model: big.kind === "superstorm" ? 10 : 0
      Item {
        required property int index
        readonly property real tick: big.age * (3 + index * 0.7) + index * 0.37
        readonly property int sd: Math.floor(tick) * 7 + index * 131
        visible: (tick - Math.floor(tick)) < 0.22 && Fx.hash(sd) < 0.2 + 0.6 * big.amp && big.p.front > 0.05
        x: fx.snap(big.p.x + (Fx.hash(sd + 1) - 0.5) * 140 * big.p.front)
        y: fx.snap(big.p.y + (Fx.hash(sd + 2) - 0.5) * 50)
        Rectangle { x: -45; y: -45; width: 90; height: 90; radius: 45; color: "#fff6c0"; opacity: 0.3 }
        Rectangle { x: -18; y: -6; width: 30; height: 6; color: "#ffffff" }
        Rectangle { x: 6; y: 0; width: 6; height: 18; color: "#ffffff" }
        Rectangle { x: -12; y: 12; width: 24; height: 6; color: "#fff6c0" }
        Rectangle { x: -18; y: 18; width: 6; height: 12; color: "#fff6c0" }
      }
    }

    // Ocean: a hurricane spins up and drifts.
    Item {
      visible: big.kind === "hurricane" && big.p.front > 0.08
      x: fx.snap(big.p.x); y: fx.snap(big.p.y)
      Repeater {
        model: 42
        Px {
          required property int index
          readonly property int arm: index % 3
          readonly property real s: Math.floor(index / 3) / 14
          width: s < 0.5 ? 9 : 6; height: width
          readonly property real a: arm * Math.PI * 2 / 3 + s * 4.2 - big.age * 1.4
          readonly property real r: (10 + s * 90) * big.amp
          x: fx.snap(Math.cos(a) * r * big.p.front) - 3; y: fx.snap(Math.sin(a) * r * 0.75) - 3
          color: "#f4fbff"
          opacity: (1 - s * 0.6) * 0.9 * (0.3 + 0.7 * fx.lit(big.p))
        }
      }
      Px { x: -3; y: -3; color: "#3a6a8a" }
    }

    // Lava: one vent goes off, ash and all.
    Fountain {
      visible: big.kind === "eruption" && big.p.front > 0.03
      x: fx.snap(big.p.x); y: fx.snap(big.p.y)
      age: big.kind === "eruption" ? big.age % 2.6 : -1
      seedN: 900 + Math.floor(big.age / 2.6)
      count: 26; speed: 150 * Math.max(0.3, big.amp); gravity: 70; life: 2.5; spread: 1.0; size: 9; stagger: 0.03
    }
    Repeater {
      model: big.kind === "eruption" ? 8 : 0
      Rectangle {
        required property int index
        readonly property real a: (big.age * 0.6 + index * 0.4) % 3.2
        visible: big.p.front > 0.03
        antialiasing: false
        width: fx.snap(15 + a * 10); height: width
        x: fx.snap(big.p.x + Math.sin(index * 2.1) * 10 + a * 9) - width / 2
        y: fx.snap(big.p.y - 70 - a * 45) - height / 2
        color: "#3a3036"
        opacity: 0.75 * (1 - a / 3.2) * big.amp
      }
    }

    // Ice: a geyser plume that falls back as snow.
    Fountain {
      visible: big.kind === "geyser" && big.p.front > 0.03
      x: fx.snap(big.p.x); y: fx.snap(big.p.y)
      age: big.kind === "geyser" ? big.age % 3 : -1
      seedN: 700 + Math.floor(big.age / 3)
      count: 26; speed: 170 * Math.max(0.3, big.amp); gravity: 55; life: 2.9; spread: 0.4; size: 6; stagger: 0.05
      tones: ["#ffffff", "#e8faff", "#b9ecff", "#7ad8ff"]
    }

    // Rocky: a meteor shower.
    Repeater {
      model: big.kind === "meteors" ? 9 : 0
      Item {
        id: met
        required property int index
        readonly property real cycle: 1.7 + index * 0.23
        readonly property int n: Math.floor((big.age + index * 0.5) / cycle)
        readonly property real a: (big.age + index * 0.5) - n * cycle
        readonly property real fall: 0.55
        readonly property var hit: fx.at(big.p ? fx.ev.lon + (Fx.hash(n * 5 + index) - 0.5) * 1.6 : 0,
                                         (Fx.hash(n * 9 + index * 3) - 0.5) * 1.3)
        visible: hit.front > 0.12 && big.amp > 0.05
        x: fx.snap(hit.x); y: fx.snap(hit.y)
        // The streak in, from the top left.
        Repeater {
          model: 5
          Px {
            required property int index
            readonly property real d: (1 - met.a / met.fall) * 200 + index * 10
            visible: met.a < met.fall
            x: fx.snap(-d * 0.8); y: fx.snap(-d * 0.6)
            color: index === 0 ? "#fff4d0" : "#ff9a4a"
            opacity: 1 - index * 0.18
          }
        }
        Rectangle {
          readonly property real s: 8 + (met.a - met.fall) * 90
          visible: met.a >= met.fall && met.a < met.fall + 0.6
          x: -s / 2; y: -s / 2; width: s; height: s; radius: s / 2
          color: Qt.rgba(1, 0.8, 0.5, 0.3); border.color: "#ffcf8a"; border.width: 3
          opacity: 1 - (met.a - met.fall) / 0.6
        }
      }
    }

    // Crystal: the planet rings like a bell.
    Repeater {
      model: big.kind === "resonance" ? 3 : 0
      Rectangle {
        required property int index
        readonly property real a: (big.age * 0.5 + index / 3) % 1
        readonly property real r: fx.rad * (1 + a * 0.9)
        x: -r; y: -r * 0.98; width: r * 2; height: r * 1.96; radius: r
        color: "transparent"
        border.width: 6
        border.color: Qt.hsla((big.age * 0.15 + index * 0.33) % 1, 0.85, 0.7, 1)
        opacity: (1 - a) * 0.7 * big.amp
      }
    }

    // Tech: the forge overloads, flashes and sheds sparks.
    Rectangle {
      visible: big.kind === "overload"
      readonly property real pulse: Math.max(0, Math.sin(big.age * 9)) * big.amp
      x: -fx.rad; y: -fx.rad; width: fx.rad * 2; height: fx.rad * 2; radius: fx.rad
      color: "transparent"; border.color: "#ffb84a"; border.width: 9
      opacity: 0.15 + 0.5 * pulse
    }
    Repeater {
      model: big.kind === "overload" ? 2 : 0
      Rectangle {
        required property int index
        readonly property real a: (big.age * 0.45 + index * 0.5) % 1
        readonly property real r: fx.rad * (1.02 + a * 1.1)
        x: -r; y: -r * 0.98; width: r * 2; height: r * 1.96; radius: r
        color: "transparent"; border.color: "#ffd88a"; border.width: 3
        opacity: (1 - a) * 0.6 * big.amp
      }
    }
    Repeater {
      model: big.kind === "overload" ? Fx.spots(fx.seed + 31, 6, 0.7) : []
      Fountain {
        required property var modelData
        readonly property var p: fx.at(modelData.lon, modelData.lat)
        visible: p.front > 0.08 && age >= 0 && age < life + count * stagger
        x: fx.snap(p.x); y: fx.snap(p.y)
        age: (big.age + modelData.i * 0.31) % 1.2
        seedN: 400 + modelData.i * 3 + Math.floor((big.age + modelData.i * 0.31) / 1.2)
        count: 6; speed: 55; gravity: 70; life: 1.0; spread: 2.8; stagger: 0.02
        tones: ["#ffffff", "#fff2a0", "#ffb84a", "#ff6a2b"]
      }
    }
  }
}
