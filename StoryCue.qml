import QtQuick

// What a story's waiting chapter asks of you (Cosmos.qml storyCue): pulsing
// rings on what to click or drag, the place to drop it, and a hint with the
// time left. Also, for a moment, the ending you just found.
Item {
  id: root

  property var sim: null
  property var viewRef: null
  property var strings: null

  readonly property real t: { sim.frame; return sim.t }
  readonly property var cue: { sim.frame; return sim.storyCue() }
  readonly property var lead: cue && cue.targets.length ? cue.targets[0] : null
  function sx(wx) { return viewRef ? viewRef.localX(wx) : wx }
  function tr(key) { return strings ? strings.t(key) : key }

  readonly property color gold: "#ffd65a"

  // The place to drop what you drag: a slow dashed ring.
  Item {
    visible: !!root.cue && !!root.cue.drop
    readonly property var d: root.cue ? root.cue.drop : null
    x: d ? root.sx(d.x) : 0
    y: d ? d.y : 0
    Repeater {
      model: 24
      Rectangle {
        required property int index
        readonly property real a: (index / 24 + root.t * 0.03) * Math.PI * 2
        readonly property real r: parent.d ? parent.d.r : 100
        width: 10; height: 4; radius: 2
        x: Math.cos(a) * r - width / 2
        y: Math.sin(a) * r * 0.45 - height / 2
        rotation: a * 180 / Math.PI + 90
        color: "#9be37a"
        opacity: (root.cue && root.cue.targets.some(function(x) { return x.held })) ? 0.8 : 0.35
      }
    }
  }

  // Rings on each target, pulsing outwards.
  Repeater {
    model: root.cue ? root.cue.targets.length : 0
    Item {
      id: ring
      required property int index
      readonly property var g: root.cue ? root.cue.targets[index] || null : null
      x: g ? root.sx(g.x) : 0
      y: g ? g.y : 0
      Repeater {
        model: 2
        Rectangle {
          required property int index
          readonly property real k: ((root.t * 0.8 + index * 0.5) % 1)
          readonly property real r: ring.g ? ring.g.r * (0.8 + k * 0.6) : 0
          x: -r; y: -r; width: 2 * r; height: 2 * r; radius: r
          color: "transparent"
          border.width: 3
          border.color: ring.g && ring.g.kind === "drag" ? "#9be37a" : root.gold
          opacity: (1 - k) * 0.8
        }
      }
    }
  }

  // The hint, above the first target, with a bar for the time left.
  Rectangle {
    id: hint
    visible: !!root.lead
    readonly property real cx: root.lead ? root.sx(root.lead.x) : 0
    x: Math.round(cx - width / 2)
    y: root.lead ? Math.round(root.lead.y - root.lead.r - height - 18 + Math.sin(root.t * 3) * 3) : 0
    width: label.implicitWidth + 24
    height: label.implicitHeight + 18
    radius: 4
    color: Qt.rgba(0.04, 0.05, 0.12, 0.9)
    border.color: root.gold; border.width: 2
    Text {
      id: label
      x: 12; y: 6
      textFormat: Text.PlainText
      font.family: "monospace"; font.bold: true; font.pixelSize: 15
      color: "#fff6c0"
      text: root.cue ? root.tr(root.cue.hint) : ""
    }
    Rectangle {
      x: 6; y: parent.height - 7; height: 3; radius: 1
      width: (parent.width - 12) * (root.cue ? root.cue.left : 0)
      color: root.cue && root.cue.left < 0.3 ? "#ff6a5a" : root.gold
    }
    // Pressing again and again fills this one.
    Rectangle {
      visible: !!root.cue && root.cue.progress !== undefined
      x: 6; y: parent.height + 4; height: 8; radius: 2
      width: parent.width - 12
      color: Qt.rgba(0.04, 0.05, 0.12, 0.9)
      border.color: "#9be37a"; border.width: 1
      Rectangle {
        x: 2; y: 2; height: parent.height - 4; radius: 1
        width: (parent.width - 4) * (root.cue && root.cue.progress !== undefined ? root.cue.progress : 0)
        color: "#9be37a"
      }
    }
  }

  // The ending just found, over the island for a few seconds.
  Rectangle {
    id: banner
    readonly property var b: root.sim.storyBanner
    readonly property real age: b ? root.t - b.at : 99
    readonly property var isle: { root.sim.layoutVersion; return root.sim.episodeCtx().castaway }
    visible: !!b && !!isle && age < 6
    opacity: Math.min(1, age * 3, (6 - age) * 1.5)
    x: isle ? Math.round(root.sx(isle.x) - width / 2) : 0
    y: isle ? Math.round(isle.y - 250 - Math.min(1, age) * 20) : 0
    width: col.implicitWidth + 28
    height: col.implicitHeight + 18
    radius: 4
    color: Qt.rgba(0.04, 0.05, 0.12, 0.92)
    border.color: "#9be37a"; border.width: 2
    Column {
      id: col
      x: 14; y: 8
      spacing: 3
      Text {
        textFormat: Text.PlainText
        font.family: "monospace"; font.bold: true; font.pixelSize: 15
        color: "#9be37a"
        text: banner.b ? root.tr(banner.b.fresh ? "story.found" : "story.again")
                           .arg(root.tr("story." + banner.b.story + ".end." + banner.b.ending)) : ""
      }
      Text {
        textFormat: Text.PlainText
        font.family: "monospace"; font.pixelSize: 13
        color: "#dfe8ff"
        text: banner.b ? root.tr("story.count").arg(banner.b.found).arg(banner.b.total) : ""
      }
    }
  }
}
