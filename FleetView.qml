import QtQuick
import "fleet.js" as Fleet
import "memory.js" as Memory

// The agent fleet in world coordinates: hangar pads with fuel tanks under
// the station, one ship per agent, prompt scouts, and a status billboard.
// Past Fleet.MAX_PADS agents, the ones omarchy.agents adds share one big
// hangar with a badge each; their ships show only while they are out.
Item {
  id: root

  property var sim: null
  property var viewRef: null
  property var strings: null

  readonly property real t: { sim.frame; return sim.t }
  readonly property var ctx: { sim.layoutVersion; sim.fleetVersion; return sim.fleetCtx }
  readonly property var fleet: { sim.fleetVersion; return sim.fleetData }
  readonly property bool ready: !!ctx && !!fleet && !!sim.sprites.ships

  function color(agent) { return sim.agentColors[agent] || Fleet.colorFor(agent) }
  readonly property var agents: ctx && ctx.roster ? ctx.roster.agents : Fleet.AGENTS
  readonly property var padAgents: ctx && ctx.padAgents ? ctx.padAgents : Fleet.AGENTS
  readonly property var shared: ctx && ctx.roster ? ctx.roster.shared : []
  function info(agent) { return fleet && fleet.agents && fleet.agents[agent] ? fleet.agents[agent] : { tokens_today: 0, prompts_today: 0 } }
  function totalTokens() {
    var sum = 0
    for (var i = 0; i < agents.length; i++) sum += info(agents[i]).tokens_today || 0
    return sum
  }

  visible: ready && sim.cfg.fleet

  // ---------------------------------------------------------------- billboard

  Item {
    visible: root.ready
    // Under the station; when the hangars sit under another place (one or two
    // screens, zones.js), down between the middle hangars, clear of it (fleet.js).
    x: root.ready ? root.viewRef.localX(root.ctx.billboard.x) - 150 : 0
    y: root.ready ? root.ctx.billboard.y : 0
    width: 300; height: 64

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0.05, 0.06, 0.14, 0.75)
      border.color: "#2d2f45"; border.width: 3
    }
    // Hub online, Hub down (blinking red), or no Hub at all: then this
    // computer's own sessions, steady blue.
    readonly property string hubState: !root.fleet || !root.fleet.hub ? "offline"
      : root.fleet.hub.online ? "online" : (root.fleet.hub.status === "missing" || root.fleet.hub.status === "disabled") ? "local" : "offline"
    readonly property int working: {
      var n = 0, s = root.fleet && root.fleet.sessions ? root.fleet.sessions : []
      for (var i = 0; i < s.length; i++) if (s[i].status === "running") n++
      return n
    }
    Rectangle {
      x: 12; y: 17; width: 12; height: 12; radius: 6
      color: parent.hubState === "online" ? "#5dff9d" : parent.hubState === "local" ? "#58c8ff" : "#ff4d4d"
      opacity: parent.hubState === "offline" ? (Math.floor(root.t * 2) % 2 ? 1 : 0.3) : 1
    }
    Text {
      x: 32; y: 6
      textFormat: Text.PlainText
      font.family: "monospace"; font.bold: true; font.pixelSize: 13
      color: "#dfe8ff"
      text: !root.strings ? "" : parent.hubState === "local" ? root.strings.t("hub.local").arg(parent.working)
        : root.strings.t(parent.hubState === "online" ? "hub.online" : "hub.offline")
    }
    Text {
      x: 32; y: 24
      textFormat: Text.PlainText
      font.family: "monospace"; font.pixelSize: 12
      color: "#ffd65a"
      text: root.strings ? root.strings.t("tokens.today").arg(Fleet.shortNumber(root.totalTokens())) : ""
    }
    Text {
      readonly property var w: root.sim.weather
      visible: !!w && root.sim.cfg.weather
      x: 32; y: 42
      textFormat: Text.PlainText
      font.family: "monospace"; font.pixelSize: 11
      color: "#7dffb0"
      readonly property var disk: root.sim.machine ? root.sim.machine.disk : null
      text: w && root.strings ? root.strings.t("weather.line").arg(w.cpu).arg(w.ram).arg(w.gpu < 0 ? "-" : w.gpu)
        .arg(disk ? disk.used : "-") : ""
    }
  }

  // ---------------------------------------------------------------- hangars

  Repeater {
    model: root.padAgents

    Item {
      id: hangar
      required property string modelData
      required property int index
      readonly property string agent: modelData
      readonly property var pad: root.ready ? root.ctx.pads[agent] : { x: 0, y: 0 }
      readonly property var stats: root.info(agent)
      readonly property real fuel: Fleet.fuel(agent, stats, root.sim.cfg.budgets)
      readonly property var ship: root.sim.ships[agent] || null
      readonly property bool warming: !!ship && ship.mode === "warmup"

      x: root.ready ? root.viewRef.localX(pad.x) : 0
      y: pad.y
      // A crowded row on a narrow screen draws its hangars smaller (fleet.js).
      scale: root.ready ? root.ctx.padScale : 1
      transformOrigin: Item.TopLeft

      // Landing pad.
      Rectangle { x: -78; y: 0; width: 156; height: 12; color: "#4b5170"; border.color: "#2d2f45"; border.width: 2 }
      Rectangle { x: -74; y: 2; width: 148; height: 3; color: root.color(hangar.agent) }
      Rectangle { x: -60; y: 12; width: 8; height: 26; color: "#2d2f45" }
      Rectangle { x: 52; y: 12; width: 8; height: 26; color: "#2d2f45" }
      Repeater {
        model: 5
        Rectangle {
          required property int index
          x: -70 + index * 34; y: -4; width: 6; height: 4
          color: hangar.warming ? "#ffd65a" : "#5dff9d"
          opacity: hangar.warming ? (Math.floor(root.t * 4 + index) % 2 ? 1 : 0.2)
                                  : (Math.floor(root.t * 0.8 + index * 0.2) % 5 === index ? 1 : 0.25)
        }
      }

      // Fuel tank: the plan limit (omarchy.agents, else Codex's logs) or today's
      // tokens drain it; Qwen runs on solar. The red mark is the Hub's reserve.
      Item {
        x: -112; y: -64
        width: 20; height: 76
        Rectangle { anchors.fill: parent; color: "#14182c"; border.color: "#6b7290"; border.width: 2 }
        Rectangle {
          readonly property color level: hangar.agent === "local" ? "#ffd65a"
            : hangar.fuel > 0.5 ? "#5dff9d" : hangar.fuel > 0.2 ? "#ffd65a" : "#ff4d4d"
          x: 4; width: 12
          height: Math.round((parent.height - 8) * hangar.fuel)
          y: parent.height - 4 - height
          color: level
          opacity: hangar.agent !== "local" && hangar.fuel < 0.15 ? (Math.floor(root.t * 2) % 2 ? 1 : 0.35) : 0.9
        }
        Repeater {
          model: 3
          Rectangle { required property int index; x: 2; y: 18 + index * 18; width: 6; height: 2; color: "#6b7290" }
        }
        Rectangle {
          visible: hangar.agent !== "local" && root.sim.cfg.fuelReserve > 0
          x: 0; width: parent.width; height: 2; color: "#ff4d4d"; opacity: 0.8
          y: parent.height - 4 - Math.round((parent.height - 8) * root.sim.cfg.fuelReserve)
        }
      }

      Text {
        x: -78; y: 18
        width: 156
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        font.family: "monospace"; font.bold: true; font.pixelSize: 13
        color: root.color(hangar.agent)
        text: Fleet.label(hangar.agent, root.ctx)
      }
      Text {
        x: -78; y: 34
        width: 156
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        font.family: "monospace"; font.pixelSize: 11
        color: "#a3a9c2"
        text: !root.strings ? "" : hangar.agent === "local" && !(hangar.stats.tokens_today > 0)
          ? root.strings.t("solar")
          : root.strings.t("usage.line").arg(Fleet.shortNumber(hangar.stats.tokens_today || 0)).arg(hangar.stats.prompts_today || 0)
      }
    }
  }

  // ---------------------------------------------------------- shared hangar

  Item {
    id: big
    readonly property var at: root.ready && root.ctx.hangar ? root.ctx.hangar : null
    readonly property int cols: at ? at.cols : 1
    readonly property int rows: Math.max(1, Math.ceil(root.shared.length / cols))
    readonly property int tall: rows * 26 + 30
    readonly property int out: {
      root.sim.fleetVersion
      var n = 0
      for (var i = 0; i < root.shared.length; i++) {
        var s = root.sim.ships[root.shared[i]]
        if (s && s.mode !== "docked") n++
      }
      return n
    }
    readonly property int signedIn: {
      if (!root.ctx || !root.ctx.roster) return 0
      var n = 0
      for (var i = 0; i < root.shared.length; i++) if (root.ctx.roster.ready[root.shared[i]]) n++
      return n
    }
    // Half its width, as fleet.js' sharedHalf: the badges plus a frame.
    readonly property real half: (cols * 39 + 48) / 2
    visible: !!at
    x: at ? root.viewRef.localX(at.x) : 0
    y: at ? at.y : 0
    scale: root.ready ? root.ctx.padScale : 1
    transformOrigin: Item.TopLeft

    // Pad and building.
    Rectangle { x: -big.half; y: 0; width: big.half * 2; height: 12; color: "#4b5170"; border.color: "#2d2f45"; border.width: 2 }
    Rectangle { x: -big.half + 30; y: 12; width: 8; height: 26; color: "#2d2f45" }
    Rectangle { x: big.half - 38; y: 12; width: 8; height: 26; color: "#2d2f45" }
    Rectangle {
      x: -big.half + 12; y: -big.tall; width: big.half * 2 - 24; height: big.tall
      color: "#1a1d30"; border.color: "#2d2f45"; border.width: 3
    }
    // Roof door: it glows while ships are out.
    Rectangle {
      x: -Math.min(44, big.half - 24); y: -big.tall - 6; width: Math.min(88, big.half * 2 - 48); height: 8
      color: big.out > 0 ? "#ffd65a" : "#2d2f45"
      opacity: big.out > 0 ? (Math.floor(root.t * 3) % 2 ? 1 : 0.5) : 1
    }
    // One badge per agent: lit when it is signed in, blinking while its ship is out.
    Repeater {
      model: root.shared
      Rectangle {
        id: badge
        required property string modelData
        required property int index
        readonly property var ship: root.sim.ships[modelData] || null
        readonly property bool away: !!ship && ship.mode !== "docked"
        readonly property bool lit: !!root.ctx && !!root.ctx.roster.ready[modelData]
        x: -big.half + 22 + (index % big.cols) * 39
        y: -big.tall + 12 + Math.floor(index / big.cols) * 26
        width: 34; height: 22; radius: 3
        color: lit ? Qt.darker(root.color(modelData), 2.2) : "#14182c"
        border.width: 2
        border.color: away && Math.floor(root.t * 3 + index) % 2 ? "#ffd65a" : root.color(modelData)
        opacity: lit || away ? 1 : 0.4
        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          font.family: "monospace"; font.bold: true; font.pixelSize: 11
          color: badge.lit ? "#eef0f7" : root.color(badge.modelData)
          text: Fleet.initials(root.ctx ? root.ctx.roster.names[badge.modelData] : badge.modelData)
        }
      }
    }
    Text {
      x: -Math.max(big.half, 110); y: 18; width: Math.max(big.half, 110) * 2
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      font.family: "monospace"; font.bold: true; font.pixelSize: 13
      color: "#dfe8ff"
      text: root.strings ? root.strings.t("hangar.title").arg(root.shared.length) : ""
    }
    Text {
      x: -Math.max(big.half, 110); y: 34; width: Math.max(big.half, 110) * 2
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      font.family: "monospace"; font.pixelSize: 11
      color: "#a3a9c2"
      text: root.strings ? root.strings.t("hangar.line").arg(big.signedIn).arg(big.out) : ""
    }
  }

  // ---------------------------------------------------------------- ships

  Repeater {
    model: root.agents

    Item {
      id: craft
      required property string modelData
      required property int index
      readonly property string agent: modelData
      readonly property var ship: root.sim.ships[agent] || { agent: agent, mode: "docked", since: 0 }
      readonly property var pos: {
        root.sim.frame
        return root.ready ? Fleet.position(ship, root.ctx, root.t, index % Fleet.MAX_PADS) : { x: 0, y: 0, dir: -1, flame: 0 }
      }
      // A ship of the shared hangar is inside it unless it is out flying.
      readonly property bool inside: root.ready && !!root.ctx.pads[agent] && !!root.ctx.pads[agent].shared
        && (ship.mode === "docked" || ship.mode === "warmup"
            || (ship.mode === "inbound" && root.t - (ship.since || 0) >= Fleet.INBOUND))
      visible: !inside
      // Its ship as worn as its plan is spent (fleet.js wear), or always new.
      readonly property int wear: root.sim.cfg.shipWear === false ? 0 : Fleet.wear(agent, root.info(agent), root.sim.cfg.budgets)
      readonly property var art: {
        var worn = root.sim.cfg.shipWear !== false && root.sim.sprites.shipWear ? root.sim.sprites.shipWear[agent] : null
        return worn ? worn[craft.wear] : root.sim.sprites.ships ? root.sim.sprites.ships[agent] : null
      }
      readonly property real sx: root.ready ? root.viewRef.localX(pos.x) : 0

      // Smoke trail when a task failed, and a thin one from a wreck in flight.
      Repeater {
        model: craft.pos.smoke ? 6 : craft.wear >= 3 && craft.pos.flame > 0 ? 3 : 0
        Rectangle {
          required property int index
          readonly property real age: ((root.t * 1.5 + index / 6) % 1)
          width: 8 + age * 18; height: width; radius: width / 2
          x: craft.sx - craft.pos.dir * (30 + age * 70) - width / 2
          y: craft.pos.y - 6 - age * 20 - height / 2
          color: "#6b6f80"
          opacity: 0.55 * (1 - age)
        }
      }

      // Engine flame behind the ship.
      Rectangle {
        visible: craft.pos.flame > 0
        readonly property real len: (8 + 10 * craft.pos.flame) * (0.75 + 0.25 * Math.sin(root.t * 31 + craft.index))
        width: len; height: 6
        x: craft.pos.dir < 0 ? craft.sx + sprite.width / 2 - 2 : craft.sx - sprite.width / 2 - len + 2
        y: craft.pos.y - 3
        color: "#ffd65a"
        Rectangle {
          width: parent.width * 0.55; height: 4
          x: craft.pos.dir < 0 ? 0 : parent.width - width; y: 1
          color: "#ffffff"
        }
      }

      PixelSprite {
        id: sprite
        sprite: craft.art
        px: 4
        mirrored: craft.pos.dir > 0
        x: craft.sx - width / 2
        y: craft.pos.y - height / 2
      }

      // A brand-new ship (plenty of plan left) glints now and then.
      Repeater {
        model: craft.wear === 0 && root.sim.cfg.shipWear !== false ? 2 : 0
        Rectangle {
          required property int index
          readonly property real phase: (root.t * 0.45 + craft.index * 0.37 + index * 0.5) % 1
          visible: phase < 0.18
          width: 3; height: 3
          rotation: 45
          color: "#ffffff"
          opacity: 1 - Math.abs(phase - 0.09) / 0.09
          x: craft.sx + (index ? 14 : -18) - 1
          y: craft.pos.y + (index ? -10 : 4) - 1
          Rectangle { anchors.centerIn: parent; width: 9; height: 1; color: "#ffffff"; opacity: 0.6; rotation: -45 }
          Rectangle { anchors.centerIn: parent; width: 1; height: 9; color: "#ffffff"; opacity: 0.6; rotation: -45 }
        }
      }

      PixelSprite {
        visible: !!craft.pos.cargo
        sprite: root.sim.sprites.crate || null
        px: 3
        x: craft.sx - width / 2
        y: craft.pos.y + sprite.height / 2 - 2
      }

      // Passengers: the models this agent used today, as lit windows along the
      // hull and their names under the ship.
      readonly property var crew: {
        var stats = root.info(craft.agent)
        return stats && Array.isArray(stats.models) ? stats.models : []
      }
      Repeater {
        model: craft.crew.length
        Rectangle {
          required property int index
          readonly property string model: craft.crew[index].model
          x: craft.sx - (craft.crew.length * 7) / 2 + index * 7
          y: craft.pos.y - 3
          width: 4; height: 4
          color: Qt.hsla((Memory.hash(model) % 360) / 360, 0.75, 0.68, 1)
          border.color: "#101221"; border.width: 1
          opacity: 0.75 + 0.25 * Math.sin(root.t * 2 + index)
        }
      }
      Text {
        visible: craft.crew.length > 0
        x: craft.sx - implicitWidth / 2
        y: craft.pos.y + sprite.height / 2 + (craft.pos.cargo ? 16 : 4)
        textFormat: Text.PlainText
        font.family: "monospace"; font.pixelSize: 10
        color: root.color(craft.agent)
        style: Text.Outline; styleColor: "#101221"
        opacity: 0.8
        text: craft.crew.map(function(m) { return m.model }).join(" · ")
      }

      // Beacon while a task waits for the user's answer.
      Rectangle {
        visible: !!craft.pos.beacon
        x: craft.sx - 4; y: craft.pos.y - sprite.height / 2 - 14
        width: 8; height: 8; radius: 4
        color: "#ff4d4d"
        opacity: Math.floor(root.t * 2.5) % 2 ? 1 : 0.2
      }
      Text {
        visible: !!craft.pos.beacon
        x: craft.sx + 8; y: craft.pos.y - sprite.height / 2 - 30
        textFormat: Text.PlainText
        font.family: "monospace"; font.bold: true; font.pixelSize: 22
        color: "#ffd65a"
        text: "?"
      }
    }
  }

  // ---------------------------------------------------------------- scouts

  Repeater {
    model: { root.sim.fleetVersion; return root.sim.scoutList.length }

    Item {
      id: scout
      required property int index
      readonly property var s: root.sim.scoutList[index] || null
      readonly property var pos: { root.sim.frame; return s && root.ready ? Fleet.scoutPosition(s, root.ctx, root.t) : null }
      readonly property real sx: pos ? root.viewRef.localX(pos.x) : 0
      visible: !!pos
      opacity: pos ? pos.opacity : 0

      Rectangle {
        x: scout.sx + 10; y: scout.pos ? scout.pos.y - 1 : 0
        width: 140; height: 3
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: scout.s ? root.color(scout.s.agent) : "white" }
          GradientStop { position: 1; color: "transparent" }
        }
      }
      PixelSprite {
        sprite: scout.s && root.sim.sprites.ships ? root.sim.sprites.ships[scout.s.agent] : null
        px: 2
        x: scout.sx - width / 2
        y: scout.pos ? scout.pos.y - height / 2 : 0
      }
    }
  }
}
