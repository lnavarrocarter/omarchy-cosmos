import QtQuick

// The other places notice the planet's big moment (sim.planetEvent): a
// wave rolls out from the planet across every screen, the station turns a
// searchlight on it, and someone on the island points. Drawn on every
// screen, so the wave crosses bezels like everything else.
Item {
  id: root

  property var sim: null
  property var viewRef: null

  readonly property real t: { sim.frame; return sim.t }
  readonly property var ev: sim.planetEvent
  readonly property real age: ev ? t - ev.at : -1
  readonly property real amp: ev ? Math.min(1, age * 2) * Math.max(0, Math.min(1, (ev.length - age) / 3)) : 0

  function anchorFor(kind) {
    var a = sim.attractors, best = null
    for (var i = 0; i < a.length; i++)
      if (a[i].kind === kind && (!best || (a[i].scale || 1) > (best.scale || 1))) best = a[i]
    return best
  }
  readonly property var planet: { sim.layoutVersion; return anchorFor("planet") }
  readonly property var station: { sim.layoutVersion; return anchorFor("station") }
  readonly property var castaway: { sim.layoutVersion; return anchorFor("castaway") }
  readonly property color tint: !ev ? "#ffffff"
    : ({ eruption: "#ff8a3a", overload: "#ffb84a", resonance: "#c9a8ff", superstorm: "#fff6c0",
         hurricane: "#bfe8ff", geyser: "#bff4ff", meteors: "#ffcf8a" })[ev.kind] || "#ffffff"

  visible: !!ev && !!planet && amp > 0

  // The wave: two rings racing out from the planet over the whole panorama.
  Repeater {
    model: 2
    Rectangle {
      required property int index
      readonly property real r: Math.max(1, (root.age - index * 0.8) * 900)
      readonly property real fade: Math.max(0, 1 - r / Math.max(1, root.sim.world.width * 0.75))
      visible: root.age - index * 0.8 > 0 && fade > 0
      x: root.planet ? root.viewRef.localX(root.planet.x) - r : 0
      y: root.planet ? root.planet.y - r * 0.6 : 0
      width: r * 2; height: r * 1.2; radius: r
      color: "transparent"
      border.color: root.tint; border.width: 3
      opacity: 0.35 * fade * root.amp
    }
  }

  // The station's searchlight finds the planet and holds on it.
  Item {
    id: beam
    readonly property real s: root.station ? root.station.scale || 1 : 1
    readonly property real dx: root.planet && root.station ? root.planet.x - root.station.x : 0
    readonly property real dy: root.planet && root.station ? root.planet.y - root.station.y : 0
    readonly property real aim: Math.atan2(dy, dx) * 180 / Math.PI
    // It swings across before it settles.
    readonly property real sweep: 26 * Math.exp(-root.age * 0.6) * Math.sin(root.age * 3)
    visible: !!root.station && root.age > 0.6
    x: root.station ? root.viewRef.localX(root.station.x) : 0
    y: root.station ? root.station.y : 0
    rotation: aim + sweep
    Rectangle {
      readonly property real len: Math.min(900, Math.hypot(beam.dx, beam.dy) * 0.7) * Math.min(1, (root.age - 0.6) * 2)
      x: 0; y: -height / 2
      width: len; height: 46 * beam.s
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.rgba(1, 1, 0.85, 0.55) }
        GradientStop { position: 1; color: "transparent" }
      }
      opacity: root.amp
    }
    Rectangle { x: -9 * beam.s; y: -9 * beam.s; width: 18 * beam.s; height: width; radius: width / 2; color: "#fff6c0"; opacity: root.amp }
  }

  // On the island, a "!" pops up and bobs while it lasts.
  Item {
    readonly property real s: root.castaway ? root.castaway.scale || 1 : 1
    visible: !!root.castaway && root.age > 1 && root.age < 9
    x: root.castaway ? root.viewRef.localX(root.castaway.x) + 40 * s : 0
    y: root.castaway ? root.castaway.y - 175 * s + Math.sin(root.t * 5) * 3 : 0
    scale: s * Math.min(1, (root.age - 1) * 4)
    Rectangle { x: -15; y: -42; width: 30; height: 42; color: "#f4f2ff"; border.color: "#1a1530"; border.width: 3 }
    Rectangle { x: -6; y: -6; width: 9; height: 9; color: "#f4f2ff"; rotation: 45 }
    Rectangle { x: -3; y: -36; width: 6; height: 18; color: "#e0453a" }
    Rectangle { x: -3; y: -15; width: 6; height: 6; color: "#e0453a" }
  }
}
