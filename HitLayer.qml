import QtQuick
import "looks.js" as Looks
import "fleet.js" as Fleet
import "memory.js" as Memory

// Clickable, hoverable spots over the scene, in this screen's coordinates:
// hangars 0-3, billboard 4, ships 5-8, moons 9-16, the castaway island 17,
// and on it the dog 18, the cat 19 and the astronaut 20, then drifting rocks
// 21-28 you can drag and throw, and the memory scene's cities on the planet
// 29-48, then what a story waits for you to click or drag 49-50, then the
// hangars of omarchy.agents' other agents 51-53 and their shared hangar 54.
Item {
  id: layer

  property var sim: null
  property var view: null
  property var strings: null

  property int hoverSlot: -1

  // What the computer does to the planet now (machine.js), for the billboard.
  function machineLines() {
    var m = sim.machine
    if (!sim.cfg.planetMachine || !sim.cfg.weather || !m) return []
    var out = [strings.t("machine.title")]
    if (m.disk) out.push(strings.t(m.disk.full ? "machine.diskFull" : "machine.disk").arg(m.disk.used).arg(m.disk.size))
    out.push(strings.t("machine.ram").arg(m.ram.used).arg(m.ram.clouds))
    out.push(strings.t("machine.cpu").arg(m.cpu.used).arg(Math.round(m.cpu.spin * 10) / 10))
    return out
  }

  function hitItem(i) { return [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h12, h13, h14, h15, h16, h17, h18, h19, h20,
    h21, h22, h23, h24, h25, h26, h27, h28, h29, h30, h31, h32, h33, h34, h35, h36, h37, h38, h39, h40, h41, h42, h43,
    h44, h45, h46, h47, h48, h49, h50, h51, h52, h53, h54][i] || null }

  // ---------------------------------------------------- memory scene cities
  readonly property int firstCity: 29
  readonly property int maxCities: 20
  readonly property var cityList: sim && sim.cfg.memoryScene && sim.memoryData ? Memory.cities(sim.memoryData.projects) : []
  readonly property var cityPlaces: Memory.cityMap(cityList, planetAnchor ? planetAnchor.radius || 250 : 250)
  readonly property var planetAnchor: sim ? sim.attractors.find(function(b) { return b.kind === "planet" }) || null : null

  // The project under the pointer: a city, or the moon of a project. The
  // memory scene animates that city.
  readonly property string hoverCityId: {
    if (hoverSlot >= firstCity && hoverSlot < firstCity + maxCities) {
      var c = cityList[hoverSlot - firstCity]
      return c ? c.id : ""
    }
    if (hoverSlot >= 9 && hoverSlot <= 16) {
      var p = projectOfMoon(moonAt(hoverSlot - 9))
      return p ? p.id : ""
    }
    return ""
  }

  function moonAt(k) {
    var n = 0
    for (var i = 0; i < sim.bodies.length; i++) {
      var b = sim.bodies[i]
      if (b.kind !== "moon" || !b.label) continue
      if (n++ === k) return b
    }
    return null
  }

  function projectOfMoon(body) {
    if (!body || !sim.memoryData) return null
    var keys = body.aliases || []
    return sim.memoryData.projects.find(function(p) { return keys.indexOf(p.id) >= 0 }) || null
  }

  // Size, documents, language, state: what the memory knows of a project.
  function projectLines(p) {
    var lines = [strings.t("city.size").arg(Memory.sizeText(p.gb, strings.t("decimal")))
                   + " · " + strings.tn("city.docs", p.docs).arg(p.docs),
                 Memory.languageName(p.language) + " · " + strings.t("status." + p.status)
                   + " · " + strings.t("form." + p.form)]
    if (p.working) lines.push(strings.t("city.working"))
    return lines
  }

  function setHover(slot, on) {
    if (on) hoverSlot = slot
    else if (hoverSlot === slot) hoverSlot = -1
  }

  readonly property var none: ({ x: 0, y: 0, w: 0, h: 0, target: "", title: "", lines: [] })

  // World rect -> this screen, or nothing when it is not on this screen.
  function place(wx, wy, w, h, extra) {
    var sx = view.localX(wx + w / 2) - w / 2 - view.offX
    var sy = wy - view.offY
    if (sx + w < 0 || sx > view.width || sy + h < 0 || sy > view.height) return none
    var out = { x: Math.round(sx), y: Math.round(sy), w: w, h: h }
    for (var k in extra) out[k] = extra[k]
    return out
  }

  function modeText(ship) {
    var mode = ship ? ship.mode : "docked"
    return strings.t("mode." + mode)
  }

  function agentLines(agent) {
    var info = sim.fleetData && sim.fleetData.agents ? (sim.fleetData.agents[agent] || {}) : {}
    var ship = sim.ships[agent]
    var lines = [modeText(ship)]
    if (ship && ship.mode === "mission" && ship.workspace) lines.push(strings.t("mission.target").arg(ship.workspace))
    if (ship && ship.mode === "mission" && String(ship.taskId || "").indexOf("session-") === 0) lines.push(strings.t("mission.session"))
    lines.push(strings.t("tokens.short").arg(Fleet.shortNumber(info.tokens_today || 0)))
    lines.push(strings.tn("prompts", info.prompts_today || 0).arg(info.prompts_today || 0))
    lines = lines.concat(fuelLines(agent, info))
    // Only the core four run Hub tasks, which Coordination shows.
    if (Fleet.AGENTS.indexOf(agent) >= 0 && sim.canOpen("local.coordination")) lines.push(strings.t("open.coordination"))
    return lines
  }

  function fuelLines(agent, info) {
    if (agent === "local") return [strings.t("fuel.solar")]
    if (info.login) return [strings.t("fuel.login")]
    var pct = Math.round(Fleet.fuel(agent, info, sim.cfg.budgets) * 100)
    var out = [info.limit_window ? strings.t("fuel.window").arg(pct).arg(info.limit_window) : strings.t("fuel").arg(pct)]
    if (info.limit_source === "omarchy" && sim.cfg.fuelReserve > 0 && pct / 100 <= sim.cfg.fuelReserve)
      out.push(strings.t("fuel.reserve").arg(Math.round(sim.cfg.fuelReserve * 100)))
    return out
  }

  // Screen point (in this layer) -> world, for dragging rocks.
  // The held rock keeps the slot it was grabbed in: if the slots were
  // reshuffled, the box under the pointer would jump away for a frame, the
  // compositor would see the pointer leave the input region, and the press
  // would end right there.
  property int heldSlot: -1
  function grabAt(id, sx, sy, slot) {
    heldSlot = slot === undefined ? -1 : slot
    return sim.grabRock(id, sx + view.offX, sy + view.offY)
  }
  function dragAt(sx, sy) { sim.dragRock(sx + view.offX, sy + view.offY) }
  function release() { heldSlot = -1; sim.throwRock() }

  // The rocks on this screen, one per slot (0..7); the held one stays put.
  function rockFor(k) {
    var held = sim.heldRock ? sim.rockById(sim.heldRock.id) : null
    var keep = held && heldSlot >= 21 ? heldSlot - 21 : -1
    if (held && (k === keep || keep < 0 && k === 0)) return held
    if (held && keep < 0) k--
    var n = 0
    for (var i = 0; i < sim.bodies.length; i++) {
      var b = sim.bodies[i]
      if (b.kind !== "rock" || !b.active || b === held) continue
      var sx = view.localX(b.x) - view.offX
      if (sx < -40 || sx > view.width + 40 || b.y < -40 || b.y > view.height + view.offY + 40) continue
      if (n === keep) n++
      if (n++ === k) return b
    }
    return null
  }

  // A hangar's box, as big as it is drawn (fleet.js padScale).
  function padBox(pad, what) {
    var k = sim.fleetCtx.padScale || 1
    return place(pad.x - 120 * k, pad.y - 80 * k, 210 * k, 135 * k, what)
  }

  function geomFor(slot) {
    var ctx = sim.fleetCtx
    if (!ctx || !view || !strings) return none
    var agent, pad
    if (slot < 4) {
      if (!sim.fleetData || !sim.cfg.fleet) return none
      agent = Fleet.AGENTS[slot]
      pad = ctx.pads[agent]
      if (!pad) return none  // hidden in the Studio
      return padBox(pad, { target: "local.coordination", title: Fleet.label(agent, ctx), lines: agentLines(agent) })
    }
    if (slot >= 51 && slot <= 53) {
      if (!sim.fleetData || !sim.cfg.fleet || !ctx.roster) return none
      agent = ctx.roster.solo[slot - 51]
      if (!agent) return none
      pad = ctx.pads[agent]
      return padBox(pad, { target: "", title: Fleet.label(agent, ctx), lines: agentLines(agent) })
    }
    if (slot === 54) {
      if (!sim.fleetData || !sim.cfg.fleet || !ctx.hangar) return none
      var shared = ctx.roster.shared
      var k = ctx.padScale || 1
      var half = Math.max((ctx.hangar.cols * 39 + 48) / 2, 110)
      var tall = Math.max(1, Math.ceil(shared.length / ctx.hangar.cols)) * 26 + 30
      var lines = [strings.t("hangar.tip")]
      var asleep = 0
      for (var i = 0; i < shared.length; i++) {
        if (!ctx.roster.ready[shared[i]] && !(sim.ships[shared[i]] && sim.ships[shared[i]].mode !== "docked")) { asleep++; continue }
        var info = sim.fleetData.agents ? (sim.fleetData.agents[shared[i]] || {}) : {}
        if (lines.length < 9) lines.push(ctx.roster.names[shared[i]] + " · " + modeText(sim.ships[shared[i]]) + " · "
          + fuelLines(shared[i], info)[0])
      }
      if (asleep) lines.push(strings.t("hangar.more").arg(asleep))
      return place(ctx.hangar.x - half * k, ctx.hangar.y - (tall + 8) * k, 2 * half * k, (tall + 60) * k,
        { target: "", title: "Hangar", lines: lines })
    }
    if (slot === 4) {
      if (!sim.fleetData || !sim.cfg.fleet) return none
      return place(ctx.billboard.x - 150, ctx.billboard.y, 300, 64,
        { target: "local.coordination", title: sim.fleetData.hub && sim.fleetData.hub.status === "missing" ? strings.t("hub.localTitle") : "Hub",
          lines: [strings.t(sim.fleetData.hub && sim.fleetData.hub.online ? "hub.online"
              : sim.fleetData.hub && (sim.fleetData.hub.status === "missing" || sim.fleetData.hub.status === "disabled")
                ? "hub.localHint" : "hub.offline")]
            .concat(machineLines())
            .concat(sim.canOpen("local.coordination") ? [strings.t("open.coordination")] : []) })
    }
    if (slot < 9) {
      if (!sim.fleetData || !sim.cfg.fleet) return none
      agent = Fleet.AGENTS[slot - 5]
      var ship = sim.ships[agent]
      if (!ship || ship.mode === "docked" || ship.mode === "warmup") return none
      var p = Fleet.position(ship, ctx, sim.t, slot - 5)
      return place(p.x - 40, p.y - 25, 80, 50,
        { target: "local.coordination", title: Fleet.label(agent, ctx), lines: agentLines(agent) })
    }
    if (slot >= 21 && slot <= 28) {
      if (!sim.cfg.throwRocks) return none
      var rock = rockFor(slot - 21)
      if (!rock) return none
      // While held, a big box, so a quick drag never slips off it.
      var size = sim.heldRock && sim.heldRock.id === rock.id ? 360 : Math.round(rock.r * 2.6)
      return place(rock.x - size / 2, rock.y - size / 2, size, size, {
        grab: true, bodyId: rock.id, target: "", title: strings.t("rock.title"), lines: [strings.t("rock.drag")]
      })
    }
    if (slot >= 18 && slot <= 20) {
      // The island's characters, each with its own click episodes. Boxes are
      // offsets from the middle of the sand, like Castaway.qml draws them.
      if (!sim.cfg.episodes) return none
      var home = null
      for (var h = 0; h < sim.attractors.length; h++) if (sim.attractors[h].kind === "castaway") home = sim.attractors[h]
      // A small companion home plays no episodes, so it takes no clicks.
      if (!home || home.scale < 1) return none
      var who = ["dog", "cat", "astronaut"][slot - 18]
      if (sim.islandHidden(who)) return none
      var ground = home.y - 40 + Math.round(Math.sin(sim.t * 0.5) * 3) * 2
      var box = who === "dog" ? [-100, -38, 44, 42] : who === "cat" ? [48, -38, 36, 42]
        : sim.scene === "sleep" ? [0, -30, 64, 40] : [-42, -60, 48, 64]
      // On a round home they stand lower, on the curve (looks.js ground).
      var lift = Looks.ground(sim.look.home, 192 + box[0] + box[2] / 2).dy
      var asked = sim.storyAction() === "choose" && sim.story.wait.choose.indexOf(who) >= 0
      return place(home.x + box[0], ground + box[1] + lift, box[2], box[3], {
        target: "click:" + who, title: strings.t(who + ".title"),
        lines: [strings.t(asked ? sim.story.wait.hint + "." + who : sim.episode ? "island.busy" : who + ".click")]
      })
    }
    if (slot === 17) {
      // The island: a click makes something happen (an episode).
      if (!sim.cfg.episodes) return none
      var isle = null
      for (var a = 0; a < sim.attractors.length; a++) if (sim.attractors[a].kind === "castaway") isle = sim.attractors[a]
      if (!isle || isle.scale < 1) return none
      return place(isle.x - 190, isle.y - 130, 380, 170, {
        target: "episode", title: strings.t("island.title"),
        lines: [strings.t(sim.episode ? "island.busy" : "island.click")]
      })
    }
    if (slot === 49 || slot === 50) {
      // A story waiting for a click on something, or for you to drag it.
      var cue = sim.storyCue()
      var hits = cue ? cue.targets.filter(function(x) { return x.kind === "click" || x.kind === "drag" }) : []
      var hit = hits[slot - 49]
      if (!hit) return none
      var side = hit.held ? 420 : Math.max(90, Math.round(hit.r * 2))
      return place(hit.x - side / 2, hit.y - side / 2, side, side, {
        grab: hit.kind === "drag", bodyId: "story", target: hit.kind === "click" ? "story:" + hit.id : "",
        title: strings.t("story." + sim.story.id + ".title"), lines: [strings.t(cue.hint)]
      })
    }
    if (slot >= firstCity && slot < firstCity + maxCities) {
      var city = cityList[slot - firstCity]
      var at = planetAnchor
      if (!city || !at || !sim.cfg.memoryScene) return none
      var spot = cityPlaces[slot - firstCity]
      if (!spot) return none
      var e = Memory.cityExtent(city.gb)
      return place(at.x + spot.x - e - 4, at.y + spot.y - e * 0.7 - 16, 2 * e + 8, e * 1.4 + 22, {
        target: "local.workbench", title: city.name,
        lines: projectLines(city).concat(sim.canOpen("local.workbench") ? [strings.t("open.workbench")] : [])
      })
    }
    var b = slot >= 9 && slot <= 16 ? moonAt(slot - 9) : null
    if (!b) return none
    var project = b.moonKind === "project"
    var known = project ? projectOfMoon(b) : null
    return place(b.x - 28, b.y - 28, 56, 56, {
      target: project ? "local.workbench" : "local.coordination",
      title: b.label,
      lines: (known ? projectLines(known) : [strings.t(project ? "moon.project" : "moon.workspace")])
        .concat(sim.canOpen(project ? "local.workbench" : "local.coordination")
          ? [strings.t(project ? "open.workbench" : "open.coordination")] : [])
    })
  }

  HitBox { id: h0; slot: 0; host: layer }
  HitBox { id: h1; slot: 1; host: layer }
  HitBox { id: h2; slot: 2; host: layer }
  HitBox { id: h3; slot: 3; host: layer }
  HitBox { id: h4; slot: 4; host: layer }
  HitBox { id: h5; slot: 5; host: layer }
  HitBox { id: h6; slot: 6; host: layer }
  HitBox { id: h7; slot: 7; host: layer }
  HitBox { id: h8; slot: 8; host: layer }
  HitBox { id: h9; slot: 9; host: layer }
  HitBox { id: h10; slot: 10; host: layer }
  HitBox { id: h11; slot: 11; host: layer }
  HitBox { id: h12; slot: 12; host: layer }
  HitBox { id: h13; slot: 13; host: layer }
  HitBox { id: h14; slot: 14; host: layer }
  HitBox { id: h15; slot: 15; host: layer }
  HitBox { id: h16; slot: 16; host: layer }
  HitBox { id: h17; slot: 17; host: layer }
  HitBox { id: h18; slot: 18; host: layer }
  HitBox { id: h19; slot: 19; host: layer }
  HitBox { id: h20; slot: 20; host: layer }
  HitBox { id: h21; slot: 21; host: layer }
  HitBox { id: h22; slot: 22; host: layer }
  HitBox { id: h23; slot: 23; host: layer }
  HitBox { id: h24; slot: 24; host: layer }
  HitBox { id: h25; slot: 25; host: layer }
  HitBox { id: h26; slot: 26; host: layer }
  HitBox { id: h27; slot: 27; host: layer }
  HitBox { id: h28; slot: 28; host: layer }
  HitBox { id: h29; slot: 29; host: layer }
  HitBox { id: h30; slot: 30; host: layer }
  HitBox { id: h31; slot: 31; host: layer }
  HitBox { id: h32; slot: 32; host: layer }
  HitBox { id: h33; slot: 33; host: layer }
  HitBox { id: h34; slot: 34; host: layer }
  HitBox { id: h35; slot: 35; host: layer }
  HitBox { id: h36; slot: 36; host: layer }
  HitBox { id: h37; slot: 37; host: layer }
  HitBox { id: h38; slot: 38; host: layer }
  HitBox { id: h39; slot: 39; host: layer }
  HitBox { id: h40; slot: 40; host: layer }
  HitBox { id: h41; slot: 41; host: layer }
  HitBox { id: h42; slot: 42; host: layer }
  HitBox { id: h43; slot: 43; host: layer }
  HitBox { id: h44; slot: 44; host: layer }
  HitBox { id: h45; slot: 45; host: layer }
  HitBox { id: h46; slot: 46; host: layer }
  HitBox { id: h47; slot: 47; host: layer }
  HitBox { id: h48; slot: 48; host: layer }
  HitBox { id: h49; slot: 49; host: layer }
  HitBox { id: h50; slot: 50; host: layer }
  HitBox { id: h51; slot: 51; host: layer }
  HitBox { id: h52; slot: 52; host: layer }
  HitBox { id: h53; slot: 53; host: layer }
  HitBox { id: h54; slot: 54; host: layer }

  // Tooltip for whatever the pointer is over.
  // It fades and grows in, and keeps what it said while it fades out.
  Rectangle {
    id: tip
    readonly property var live: { layer.sim.frame; return layer.hoverSlot >= 0 ? layer.geomFor(layer.hoverSlot) : layer.none }
    // A story's own hint already says what to do with what it waits for.
    readonly property bool on: layer.hoverSlot >= 0 && (layer.hoverSlot < 49 || layer.hoverSlot > 50) && live.w > 0 && !layer.sim.heldRock
    property var g: layer.none
    onLiveChanged: if (live.w > 0) g = live
    opacity: on ? 1 : 0
    scale: on ? 1 : 0.9
    transformOrigin: y < g.y ? Item.Bottom : Item.Top
    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
    visible: opacity > 0.01
    width: Math.max(titleText.implicitWidth, linesCol.implicitWidth) + 20
    height: titleText.implicitHeight + linesCol.implicitHeight + 18
    x: Math.max(4, Math.min(layer.width - width - 4, g.x + g.w / 2 - width / 2))
    y: g.y - height - 10 < 4 ? g.y + g.h + 10 : g.y - height - 10
    color: Qt.rgba(0.04, 0.05, 0.12, 0.92)
    border.color: "#58c8ff"; border.width: 2
    radius: 4

    Text {
      id: titleText
      x: 10; y: 6
      textFormat: Text.PlainText
      font.family: "monospace"; font.bold: true; font.pixelSize: 13
      color: "#ffd65a"
      text: tip.g.title || ""
    }
    Column {
      id: linesCol
      x: 10; y: titleText.y + titleText.implicitHeight + 3
      Repeater {
        model: tip.g.lines || []
        Text {
          required property var modelData
          textFormat: Text.PlainText
          font.family: "monospace"; font.pixelSize: 12
          color: "#dfe8ff"
          text: String(modelData)
        }
      }
    }
  }
}
