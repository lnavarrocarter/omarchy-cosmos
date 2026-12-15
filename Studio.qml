import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "looks.js" as Looks
import "sprites.js" as Sprites
import "fleet.js" as Fleet
import "aisetup.js" as AiSetup

// Cosmos Studio: make the scene your own. A card on the right of the
// focused screen, over a live view of that screen's scene. At its top a
// small diorama previews the planet, the home and its characters as they
// are now; every change is saved at once (sim.saveConfig) and can be undone.
// Opened with `omarchy-shell lnavarrocarter.cosmos studio` or a right click
// on the bar widget; Escape, Close or a click outside the card closes it.
Item {
  id: studio

  property var sim: null
  property bool opened: false
  property string tab: "scene"

  function open() {
    if (!thumbs) buildThumbs()
    opened = true
    detect()
    Qt.callLater(function() { keys.forceActiveFocus() })
  }
  function close() { opened = false; resetArmed = false }
  function toggle() { opened ? close() : open() }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var cfg: sim ? sim.cfg : ({})
  readonly property var look: sim ? sim.look : Looks.normalize({})
  readonly property var sprites: sim ? sim.sprites : ({})
  readonly property color fg: Commons.Color.menu.text
  readonly property color accent: Commons.Color.accent
  readonly property string autoLabel: strings.t("studio.color.auto")
  // For the inline components below, which cannot see `strings`.
  function tr(key) { return strings.t(key) }
  readonly property string useAutoLabel: strings.t("studio.color.useAuto")

  // ---------------------------------------------------------------- saving, undo

  property var history: []

  function remember() {
    var h = history.slice(-19)
    h.push(JSON.stringify(sim ? sim.userConfig : {}))
    history = h
  }
  function save(patch) { if (!sim) return; remember(); sim.saveConfig(patch) }
  function saveLook(part, value) { var l = ({}); l[part] = value; save({ look: l }) }

  // ---------------------------------------------------------------- agents and AI

  // cfg.ai as written may lack newer keys: read it over the defaults.
  readonly property var ai: {
    var out = ({ engine: "auto", ollamaUrl: "http://127.0.0.1:11434", ollamaModel: "", claude: false, claudeModel: "",
                 hub: false, hubAgent: "auto", hubWorkspace: "", cli: false })
    var c = cfg.ai || ({})
    for (var k in c) out[k] = c[k]
    return out
  }
  function saveAi(patch) {
    var a = JSON.parse(JSON.stringify(ai))
    for (var k in patch) a[k] = patch[k]
    save({ ai: a })
  }
  // ---------------------------------------------------------------- what this computer has

  // agents_detect.py's answer: agents (omarchy.agents and CLIs), the Hub,
  // Ollama and Claude's API key. Looked for each time the Studio opens.
  property var detected: null
  property bool detecting: false
  property var proposal: null       // AiSetup.recommend, waiting for "Apply"
  property bool advanced: false

  function detect() {
    if (!sim || detectProc.running) return
    detecting = true
    detectProc.command = ["python3", sim.pluginPath("agents_detect.py"), "--ollama-url", String(ai.ollamaUrl || "http://127.0.0.1:11434")]
    detectProc.running = true
  }
  Process {
    id: detectProc
    stdout: StdioCollector {
      onStreamFinished: {
        studio.detecting = false
        var d
        try { d = JSON.parse(String(text || "")) } catch (e) { return }
        if (d && typeof d === "object" && Array.isArray(d.agents)) studio.detected = d
      }
    }
    onExited: studio.detecting = false
  }

  readonly property var hubInfo: detected && detected.hub ? detected.hub
    : (sim && sim.fleetData && sim.fleetData.hub ? sim.fleetData.hub : ({}))
  readonly property var hubWorkspaces: Array.isArray(hubInfo.workspaces) ? hubInfo.workspaces : []
  // The Hub's options show only where the Hub is installed.
  readonly property bool hubPresent: !detected || !!(detected.hub && detected.hub.installed)
  readonly property var ollamaModels: detected && detected.ollama && Array.isArray(detected.ollama.models) ? detected.ollama.models : []
  readonly property var hubAgentOptions: {
    var out = [{ value: "auto", label: strings.t("studio.hubAi.auto") }, { value: "local", label: strings.t("studio.localModel") }]
    // The agents the Hub runs, and those whose own CLI is here.
    var have = (hubInfo.agents || []).concat(detected ? AiSetup.cliAgents(detected) : [])
    var names = { claude: "Claude", codex: "Codex", copilot: "Copilot" }
    for (var a in names) if (!detected || have.indexOf(a) >= 0) out.push({ value: a, label: names[a] })
    if (detected && !hubPresent) out.splice(1, 1)   // the local model only runs through the Hub
    return out
  }
  readonly property var nowEngine: detected ? AiSetup.effective(ai, detected) : null
  readonly property string nowText: {
    if (!nowEngine) return ""
    var name = strings.t("studio.engine." + nowEngine.engine)
    if (nowEngine.engine === "hub" || nowEngine.engine === "cli")
      return name + " · " + (nowEngine.detail ? nowEngine.detail : strings.t(nowEngine.engine === "cli" ? "studio.cli.auto" : "studio.hubAi.auto"))
    return nowEngine.detail ? name + " · " + nowEngine.detail : name
  }
  // One line per thing found, for the AI tab.
  readonly property var foundLines: {
    if (!detected) return []
    var out = []
    var list = detected.agents || []
    var shown = 0, rest = 0
    for (var i = 0; i < list.length; i++) {
      var a = list[i]
      if (!a.ready && !a.cli) { rest++; continue }
      // Local models have no account: they are just installed.
      var bits = [a.id === "local" ? strings.t("studio.agent.localCaption")
        : a.ready ? strings.t("studio.found.signedIn") : strings.t("studio.found.signedOut")]
      if (a.plan) bits.push(a.plan)
      if (a.cli) bits.push(strings.t("studio.found.cli").arg(a.cli))
      out.push({ ok: a.ready || !!a.cli, text: a.name + " · " + bits.join(" · ") })
      shown++
    }
    if (!shown) out.push({ ok: false, text: strings.t("studio.found.noAgents") })
    if (rest) out.push({ ok: false, text: strings.t("studio.found.more").arg(rest) })
    var hub = detected.hub || {}
    out.push({ ok: !!hub.online, text: !hub.installed ? strings.t("studio.found.hubMissing")
      : !hub.configured ? strings.t("studio.found.hubUnconfigured")
      : hub.online ? strings.t("studio.found.hubOnline").arg((hub.agents || []).join(", ") || "-")
      : strings.t("studio.found.hubOffline") })
    var ol = detected.ollama || {}
    out.push({ ok: !!ol.online && (ol.models || []).length > 0, text: ol.online
      ? strings.t("studio.found.ollama").arg((ol.models || []).length) : strings.t("studio.found.ollamaOff") })
    var cl = detected.claude || {}
    out.push({ ok: !!cl.key && !!cl.sdk, text: cl.key && cl.sdk ? strings.t("studio.found.claudeOk")
      : cl.key ? strings.t("studio.found.claudeNoSdk") : strings.t("studio.found.claudeNoKey") })
    return out
  }

  // Every agent the Studio can dress or hide: the core four, the ones
  // omarchy.agents reports, and any hidden one it no longer lists.
  readonly property var hidden: Array.isArray(cfg.hiddenAgents) ? cfg.hiddenAgents : []
  readonly property var rosterList: sim && sim.fleetData && Array.isArray(sim.fleetData.roster) ? sim.fleetData.roster : []
  function detectedAgent(a) {
    var list = detected && Array.isArray(detected.agents) ? detected.agents : []
    for (var i = 0; i < list.length; i++) if (list[i].id === a) return list[i]
    return null
  }
  function rosterAgent(a) {
    for (var i = 0; i < rosterList.length; i++) if (rosterList[i] && rosterList[i].id === a) return rosterList[i]
    return null
  }
  readonly property var knownAgents: {
    var out = Fleet.AGENTS.slice()
    var found = detected && Array.isArray(detected.agents) ? detected.agents : []
    for (var k = 0; k < found.length; k++) if (out.indexOf(found[k].id) < 0) out.push(found[k].id)
    for (var i = 0; i < rosterList.length; i++) if (rosterList[i] && out.indexOf(rosterList[i].id) < 0) out.push(rosterList[i].id)
    for (var j = 0; j < hidden.length; j++) if (out.indexOf(hidden[j]) < 0) out.push(hidden[j])
    return out
  }
  // In use here: the core four, and any agent signed in, installed or with a ship now.
  function agentActive(a) {
    if (Fleet.AGENTS.indexOf(a) >= 0) return true
    var d = detectedAgent(a), r = rosterAgent(a)
    return !!(d && (d.ready || d.cli)) || !!r
  }
  readonly property var activeAgents: knownAgents.filter(function(a) { return agentActive(a) })
  readonly property var otherAgents: knownAgents.filter(function(a) { return !agentActive(a) })
  property bool showOtherAgents: false
  function agentName(a) {
    var d = detectedAgent(a), r = rosterAgent(a)
    if (a === "local") return strings.t("studio.localModel")
    if (d) return d.name
    if (r) return r.name
    return Fleet.LABELS[a] ? Fleet.LABELS[a].charAt(0) + Fleet.LABELS[a].slice(1).toLowerCase() : a
  }
  // A short line under each agent: signed in, its plan, its CLI.
  function agentCaption(a) {
    var d = detectedAgent(a), r = rosterAgent(a)
    var bits = []
    if (a === "local") bits.push(strings.t("studio.agent.localCaption"))
    else if ((d && d.ready) || (r && r.ready)) bits.push(strings.t("studio.found.signedIn"))
    else if (d || r) bits.push(strings.t("studio.found.signedOut"))
    if (d && d.plan) bits.push(d.plan)
    if (d && d.cli) bits.push(strings.t("studio.found.cli").arg(d.cli))
    return bits.join(" · ")
  }
  function toggleHidden(a) {
    var h = hidden.slice()
    var i = h.indexOf(a)
    if (i >= 0) h.splice(i, 1); else h.push(a)
    save({ hiddenAgents: h })
  }
  // The agent whose colours are open in the Fleet tab.
  property string shipAgent: ""

  // Choosing Claude or the Hub as the engine turns it on as well.
  function pickEngine(v) {
    var patch = ({ engine: v })
    if (v === "claude") patch.claude = true
    if (v === "hub") patch.hub = true
    saveAi(patch)
  }
  function undo() {
    if (!sim || !history.length) return
    var h = history.slice()
    var prev = h.pop()
    history = h
    sim.replaceConfig(JSON.parse(prev))
  }
  property bool resetArmed: false
  Timer { id: disarm; interval: 3500; onTriggered: studio.resetArmed = false }
  function resetAll() {
    if (!resetArmed) { resetArmed = true; disarm.restart(); return }
    resetArmed = false
    remember()
    sim.replaceConfig({})
  }

  // Colours offered for characters and ships.
  readonly property var swatches: ["#eef0f7", "#a3a9c2", "#1b1d2b", "#e2524a", "#ff8fa8", "#ff6ad5", "#9b6bff",
    "#3d6fd8", "#58c8ff", "#7df9ff", "#3fae6a", "#9be37a", "#ffd65a", "#f2a541", "#ff9447", "#e9cf93",
    "#c9a86a", "#8a5a35"]

  // ---------------------------------------------------------------- thumbnails

  // Small renders of every planet preset and every home, made once.
  property var thumbs: null
  function buildThumbs() {
    var planets = ({}), homes = ({})
    for (var k in Looks.PLANETS) planets[k] = Sprites.planet(22, 0, Looks.planet({ preset: k }))
    for (var i = 0; i < Looks.HOMES.length; i++) {
      var h = Looks.HOMES[i], lay = Looks.HOME_LAYOUT[h]
      homes[h] = { home: Sprites.home(h, 4), left: Sprites.decor(lay.left), right: Sprites.decor(lay.right) }
    }
    var stations = ({ classic: Sprites.wheel(40), torus: Sprites.stationTorus(70), spire: Sprites.stationSpire(),
      citadel: Sprites.stationCitadel() })
    thumbs = { planets: planets, homes: homes, stations: stations }
  }

  // ---------------------------------------------------------------- planet from a description

  property string aiStatus: ""
  property bool aiBusy: false

  Process {
    id: planetProc
    stdout: StdioCollector {
      onStreamFinished: {
        studio.aiBusy = false
        var r
        try { r = JSON.parse(String(text || "")) } catch (e) { studio.aiStatus = strings.t("studio.ai.failed"); return }
        if (!r || !r.planet) { studio.aiStatus = strings.t("studio.ai.failed"); return }
        studio.saveLook("planet", r.planet)
        // Every planet made is kept, so trying another never loses it.
        studio.keepPlanet(r.planet)
        studio.aiStatus = strings.t("studio.ai.done").arg(r.engine || "?").arg(String(r.planet.name || ""))
          + (r.planet.lore ? "\n“" + Looks.planet(r.planet).lore + "”" : "")
      }
    }
    onExited: function(code) { if (code !== 0 && studio.aiBusy) { studio.aiBusy = false; studio.aiStatus = strings.t("studio.ai.failed") } }
  }

  // ---------------------------------------------------------------- the planet's character

  // Change part of the planet's design by hand: it becomes your own planet.
  function savePlanet(patch) {
    var p = Looks.design(look.planet)
    for (var k in patch) p[k] = patch[k]
    p.preset = "custom"
    saveLook("planet", p)
  }
  function toggleFeature(f) {
    var list = (look.planet.features || []).slice()
    var i = list.indexOf(f)
    if (i >= 0) list.splice(i, 1)
    else { list.push(f); if (list.length > 3) list.shift() }
    savePlanet({ features: list })
  }
  // A slider's 0..100 for a value in lo..hi, and back.
  function toPct(v, lo, hi) { return Math.round((Number(v) - lo) / (hi - lo) * 100) }
  function fromPct(v, lo, hi) { return Math.round((lo + (hi - lo) * v / 100) * 100) / 100 }
  // Its word for a 0..100 slider; lo and hi are where low ends and high starts.
  function third(v, key, lo, hi) {
    return strings.t(key + (v < (lo === undefined ? 34 : lo) ? ".low" : v > (hi === undefined ? 66 : hi) ? ".high" : ".mid"))
  }

  // ---------------------------------------------------------------- sharing planets

  readonly property var gallery: Looks.gallery(cfg.planetGallery)
  property string shareStatus: ""
  function keepPlanet(p) { save({ planetGallery: Looks.galleryAdd(cfg.planetGallery, p) }) }
  function copyPlanetCode() {
    copyProc.command = ["wl-copy", "--", Looks.planetCode(look.planet)]
    copyProc.running = true
    shareStatus = strings.t("studio.share.copied")
  }
  function usePlanetCode(text) {
    var p = Looks.planetFromCode(text)
    if (!p) { shareStatus = strings.t("studio.share.badCode"); return false }
    saveLook("planet", p)
    keepPlanet(p)
    shareStatus = strings.t("studio.share.pasted").arg(p.name)
    return true
  }
  Process { id: copyProc }

  // The computer's traits on the planet now (machine.js, via Cosmos).
  readonly property var machine: sim && sim.machine ? sim.machine : null
  readonly property var machineLines: {
    var m = machine
    if (!m || !cfg.weather) return [strings.t("studio.machine.noWeather")]
    var out = []
    if (m.disk) out.push(strings.t(m.disk.full ? "machine.diskFull" : "machine.disk").arg(m.disk.used).arg(m.disk.size))
    out.push(strings.t("machine.ram").arg(m.ram.used).arg(m.ram.clouds))
    out.push(strings.t("machine.cpu").arg(m.cpu.used).arg(Math.round(m.cpu.spin * 10) / 10))
    return out
  }

  function describePlanet(text) {
    text = String(text || "").trim()
    if (!text || aiBusy || !sim) return
    aiBusy = true
    aiStatus = strings.t("studio.ai.working")
    var a = ai
    planetProc.command = ["python3", sim.pluginPath("planet_ai.py"), "--engine", String(a.engine || "auto"),
      "--ollama-url", String(a.ollamaUrl || "http://127.0.0.1:11434"), "--ollama-model", String(a.ollamaModel || ""),
      "--claude", a.claude === true ? "on" : "off", "--claude-model", String(a.claudeModel || ""),
      "--hub", a.hub === true ? "on" : "off", "--hub-agent", String(a.hubAgent || "auto"),
      "--hub-workspace", String(a.hubWorkspace || ""), "--cli", a.cli === true ? "on" : "off", "--", text.slice(0, 300)]
    planetProc.running = true
  }

  // ---------------------------------------------------------------- window

  OverlayWindow {
    id: win
    shown: studio.opened
    WlrLayershell.namespace: "cosmos-studio"

    // The live scene of this screen, behind the card.
    SkyView {
      anchors.fill: parent
      sim: studio.sim
      screenName: win.targetScreen ? win.targetScreen.name : ""
      visible: !!studio.sim && studio.sim.layoutVersion > 0
    }

    MouseArea { anchors.fill: parent; onClicked: studio.close() }

    BorderSurface {
      id: card
      width: Math.min(Style.space(660), parent.width - Style.gapsOut * 4)
      anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: Style.gapsOut * 2 }
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
      padding: Style.spacing.panelPadding

      readonly property real innerW: width - contentLeftInset - contentRightInset

      MouseArea { anchors.fill: parent; onClicked: {} }

      // Escape closes from anywhere in the window, even while typing.
      Shortcut {
        sequence: "Escape"
        enabled: studio.opened
        onActivated: studio.close()
      }

      Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) { studio.close(); event.accepted = true }
          else if (event.key === Qt.Key_Z && (event.modifiers & Qt.ControlModifier)) { studio.undo(); event.accepted = true }
          else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp || event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            // Page through the tab from the keyboard.
            var max = Math.max(0, flick.contentHeight - flick.height)
            var to = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? max
              : flick.contentY + (event.key === Qt.Key_PageDown ? 1 : -1) * flick.height * 0.85
            flick.contentY = Math.max(0, Math.min(max, to))
            event.accepted = true
          }
        }
      }

      // ------------------------------------------------ header + preview + tabs
      Column {
        id: head
        x: card.contentLeftInset; y: card.contentTopInset
        width: card.innerW
        spacing: Style.spacing.lg

        Item {
          width: parent.width; height: Math.max(titleCol.height, closeBtn.height)
          Column {
            id: titleCol
            spacing: Style.spacing.xxs
            Text {
              textFormat: Text.PlainText
              text: strings.t("studio.title")
              color: studio.fg
              font.family: Style.font.family; font.pixelSize: Math.round(Style.font.title * 1.25); font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              text: strings.t("studio.subtitle")
              color: studio.fg; opacity: 0.6
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
          }
          Button {
            id: closeBtn
            anchors.right: parent.right; anchors.verticalCenter: titleCol.verticalCenter
            text: strings.t("studio.close")
            bordered: true
            onClicked: studio.close()
          }
        }

        Diorama { width: parent.width; height: Style.space(190) }

        ButtonGroup {
          width: parent.width
          value: studio.tab
          options: [
            { value: "scene", label: strings.t("studio.tab.scene") },
            { value: "world", label: strings.t("studio.tab.world") },
            { value: "crew", label: strings.t("studio.tab.crew") },
            { value: "fleet", label: strings.t("studio.tab.fleet") },
            { value: "ai", label: strings.t("studio.tab.ai") }
          ]
          onChanged: function(v) { studio.tab = v; flick.contentY = 0 }
        }
      }

      // ------------------------------------------------ footer
      Item {
        id: foot
        x: card.contentLeftInset
        width: card.innerW
        height: undoBtn.height
        y: card.height - card.contentBottomInset - height
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: strings.t("studio.autosave")
          color: studio.fg; opacity: 0.55
          font.family: Style.font.family; font.pixelSize: Style.font.caption
        }
        Row {
          anchors.right: parent.right
          spacing: Style.spacing.md
          Button {
            id: undoBtn
            text: strings.t("studio.undo")
            bordered: true
            opacity: studio.history.length ? 1 : 0.4
            onClicked: studio.undo()
          }
          Button {
            text: studio.resetArmed ? strings.t("studio.resetConfirm") : strings.t("studio.resetAll")
            bordered: true
            foreground: studio.resetArmed ? Commons.Color.urgent : studio.fg
            onClicked: studio.resetAll()
          }
        }
      }

      // A comfortable wheel: about four lines per notch (Flickable's own is
      // slow). It takes no buttons, so clicks still reach the controls.
      MouseArea {
        z: 2
        x: flick.x; y: flick.y; width: flick.width; height: flick.height
        acceptedButtons: Qt.NoButton
        onWheel: function(wheel) {
          var max = Math.max(0, flick.contentHeight - flick.height)
          flick.contentY = Math.max(0, Math.min(max, flick.contentY - wheel.angleDelta.y / 120 * Style.space(72)))
        }
      }

      Flickable {
        id: flick
        x: card.contentLeftInset
        y: head.y + head.height + Style.spacing.lg
        width: card.innerW
        height: foot.y - y - Style.spacing.lg
        contentHeight: body.implicitHeight + Style.spacing.lg
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: body
          width: flick.width
          spacing: Style.spacing.lg

          // ------------------------------------------------ scene
          Column {
            visible: studio.tab === "scene"
            width: parent.width
            spacing: Style.spacing.md

            Header { text: strings.t("studio.section.motion") }
            SwitchRow { st: studio; key: "episodes"; label: strings.t("studio.episodes"); hint: strings.t("studio.hint.episodes") }
            SwitchRow { st: studio; key: "eventEpisodes"; label: strings.t("studio.eventEpisodes"); hint: strings.t("studio.hint.eventEpisodes"); enabledRow: !!studio.cfg.episodes }
            SliderRow {
              st: studio
              label: strings.t("studio.episodeEvery")
              minimum: 1; maximum: 15; step: 1
              value: Math.round((studio.cfg.episodeEvery ? studio.cfg.episodeEvery[0] : 120) / 60)
              valueText: strings.t("studio.minutes").arg(Math.round(liveValue))
              onCommit: function(v) { studio.save({ episodeEvery: [Math.round(v) * 60, Math.round(v) * 150] }) }
            }
            SwitchRow { st: studio; key: "comets"; label: strings.t("studio.comets") }
            SwitchRow { st: studio; key: "warp"; label: strings.t("studio.warp"); hint: strings.t("studio.hint.warp") }
            SwitchRow { st: studio; key: "dayCycle"; label: strings.t("studio.dayCycle") }
            SwitchRow { st: studio; key: "planetSpin"; label: strings.t("studio.planetSpin") }
            SwitchRow { st: studio; key: "planetFx"; label: strings.t("studio.planetFx"); hint: strings.t("studio.hint.planetFx") }
            SwitchRow { st: studio; key: "planetEvents"; label: strings.t("studio.planetEvents"); hint: strings.t("studio.hint.planetEvents"); enabledRow: studio.cfg.planetFx !== false }
            SwitchRow { st: studio; key: "couriers"; label: strings.t("studio.couriers"); hint: strings.t("studio.hint.couriers") }
            SwitchRow { st: studio; key: "stories"; label: strings.t("studio.stories"); hint: strings.t("studio.hint.stories") }
            SwitchRow { st: studio; key: "hourlyRocket"; label: strings.t("studio.hourlyRocket") }
            SwitchRow { st: studio; key: "throwRocks"; label: strings.t("studio.throwRocks"); hint: strings.t("studio.hint.throwRocks") }
            SwitchRow { st: studio; key: "weather"; label: strings.t("studio.weather"); hint: strings.t("studio.hint.weather") }

            Header { text: strings.t("studio.section.crowd") }
            SliderRow {
              st: studio
              label: strings.t("studio.rocks"); minimum: 0; maximum: 40; step: 1
              value: Number(studio.cfg.rocks) || 0; valueText: String(Math.round(liveValue))
              onCommit: function(v) { studio.save({ rocks: Math.round(v) }) }
            }
            SliderRow {
              st: studio
              label: strings.t("studio.cats"); minimum: 0; maximum: 8; step: 1
              value: Number(studio.cfg.cats) || 0; valueText: String(Math.round(liveValue))
              onCommit: function(v) { studio.save({ cats: Math.round(v) }) }
            }
            SliderRow {
              st: studio
              label: strings.t("studio.satellites"); minimum: 0; maximum: 8; step: 1
              value: Number(studio.cfg.satellites) || 0; valueText: String(Math.round(liveValue))
              onCommit: function(v) { studio.save({ satellites: Math.round(v) }) }
            }

            Header { text: strings.t("studio.section.screens") }
            SwitchRow { st: studio; key: "screensaver"; label: strings.t("studio.screensaver"); hint: strings.t("studio.hint.screensaver") }
            SwitchRow { st: studio; key: "marathon"; label: strings.t("studio.marathon"); enabledRow: !!studio.cfg.screensaver }
            SwitchRow { st: studio; key: "pauseOnFullscreen"; label: strings.t("studio.pauseOnFullscreen"); hint: strings.t("studio.hint.pause") }
            ChoiceRow {
              st: studio
              label: strings.t("studio.fps")
              hint: strings.t("studio.hint.fps")
              value: String(studio.cfg.fps >= 50 ? 60 : 30)
              options: [{ value: "30", label: strings.t("studio.fps30") }, { value: "60", label: strings.t("studio.fps60") }]
              onPicked: function(v) { studio.save({ fps: Number(v) }) }
            }
          }

          // ------------------------------------------------ home and planet
          Column {
            visible: studio.tab === "world"
            width: parent.width
            spacing: Style.spacing.md

            // ------------------------------------------------ what shows, and the hero
            Header { text: strings.t("studio.section.places") }
            Text {
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: strings.t("studio.hint.places")
              color: studio.fg; opacity: 0.7
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            Repeater {
              model: ["planet", "castaway", "station"]
              SwitchRow {
                required property string modelData
                st: studio
                label: strings.t("studio.place." + modelData)
                readonly property var shown: studio.cfg.show || ({})
                checked: shown[modelData] !== false
                onFlip: {
                  var next = ({ planet: shown.planet !== false, castaway: shown.castaway !== false, station: shown.station !== false })
                  next[modelData] = !checked
                  // Keep at least one place on screen.
                  if (!next.planet && !next.castaway && !next.station) return
                  studio.save({ show: next })
                }
              }
            }
            ChoiceRow {
              st: studio
              label: strings.t("studio.hero")
              hint: strings.t("studio.hint.hero")
              value: studio.cfg.hero || "castaway"
              options: [{ value: "planet", label: strings.t("studio.place.planet") },
                        { value: "castaway", label: strings.t("studio.place.castaway") },
                        { value: "station", label: strings.t("studio.place.station") }]
              onPicked: function(v) { studio.save({ hero: v }) }
            }

            Header { text: strings.t("studio.section.home") }
            Grid {
              columns: 2
              spacing: Style.spacing.md
              Repeater {
                model: Looks.HOMES
                Tile {
                  id: homeTile
                  required property string modelData
                  st: studio
                  width: (card.innerW - Style.spacing.md) / 2
                  height: Style.space(112)
                  selected: studio.look.home === modelData
                  label: strings.t("studio.home." + modelData)
                  onPicked: studio.saveLook("home", modelData)
                  HomeThumb {
                    st: studio; home: homeTile.modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                  }
                }
              }
            }

            Header { text: strings.t("studio.section.station") }
            Grid {
              columns: 2
              spacing: Style.spacing.md
              Repeater {
                model: Looks.STATIONS
                Tile {
                  id: stationTile
                  required property string modelData
                  st: studio
                  width: (card.innerW - Style.spacing.md) / 2
                  height: Style.space(112)
                  selected: studio.look.station === modelData
                  label: strings.t("studio.station." + modelData)
                  onPicked: studio.saveLook("station", modelData)
                  PixelSprite {
                    readonly property var art: studio.thumbs ? studio.thumbs.stations[stationTile.modelData] : null
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top; anchors.topMargin: Style.space(8)
                    sprite: art
                    px: art ? Math.min(1, Style.space(72) / art.h) : 1
                  }
                }
              }
            }

            Header { text: strings.t("studio.section.planet") }
            Grid {
              columns: 3
              spacing: Style.spacing.md
              Repeater {
                model: Object.keys(Looks.PLANETS)
                Tile {
                  id: planetTile
                  required property string modelData
                  st: studio
                  width: (card.innerW - Style.spacing.md * 2) / 3
                  height: Style.space(96)
                  selected: studio.look.planet.preset === modelData
                  label: strings.t("studio.planet." + modelData)
                  onPicked: studio.saveLook("planet", { preset: modelData })
                  PixelSprite {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: -Style.space(8)
                    sprite: studio.thumbs ? studio.thumbs.planets[planetTile.modelData] : null
                    px: 1
                  }
                }
              }
            }
            Text {
              visible: studio.look.planet.preset === "custom"
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: strings.t("studio.customPlanet").arg(studio.look.planet.name)
              color: studio.accent
              font.family: Style.font.family; font.pixelSize: Style.font.body
            }
            SwitchRow {
              st: studio
              label: strings.t("studio.rings")
              checked: studio.look.planet.rings
              onFlip: {
                var p = JSON.parse(JSON.stringify(studio.look.planet))
                p.rings = !p.rings
                studio.saveLook("planet", p)
              }
            }

            Text {
              visible: !!studio.look.planet.lore
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "“" + studio.look.planet.lore + "”"
              color: studio.fg; opacity: 0.8
              font.family: Style.font.family; font.pixelSize: Style.font.body; font.italic: true
            }

            // Its character, by hand (the AI sets it too).
            Header { text: strings.t("studio.section.character") }
            Text {
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: strings.t("studio.char.hint")
              color: studio.fg; opacity: 0.55
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            SliderRow {
              st: studio
              label: strings.t("studio.char.terrain"); minimum: 0; maximum: 100; step: 1
              value: studio.toPct(studio.look.planet.terrain, 0.5, 2.5)
              valueText: studio.third(liveValue, "studio.char.terrain", 17, 55)
              onCommit: function(v) { studio.savePlanet({ terrain: studio.fromPct(v, 0.5, 2.5) }) }
            }
            SliderRow {
              st: studio
              label: strings.t("studio.char.swirl"); minimum: 0; maximum: 100; step: 1
              value: studio.toPct(studio.look.planet.swirl, 0, 1)
              valueText: studio.third(liveValue, "studio.char.swirl")
              onCommit: function(v) { studio.savePlanet({ swirl: studio.fromPct(v, 0, 1) }) }
            }
            SliderRow {
              st: studio
              label: strings.t("studio.char.haze"); minimum: 0; maximum: 100; step: 1
              value: studio.toPct(studio.look.planet.haze, 0, 1)
              valueText: studio.third(liveValue, "studio.char.haze")
              onCommit: function(v) { studio.savePlanet({ haze: studio.fromPct(v, 0, 1) }) }
            }
            Column {
              visible: studio.look.planet.rings && studio.look.planet.style !== "tech"
              width: parent.width
              spacing: Style.spacing.md
              SliderRow {
                st: studio
                label: strings.t("studio.char.ringTilt"); minimum: 0; maximum: 100; step: 1
                value: studio.toPct(studio.look.planet.ringTilt, -0.7, 0.7)
                valueText: studio.third(liveValue, "studio.char.ringTilt")
                onCommit: function(v) { studio.savePlanet({ ringTilt: studio.fromPct(v, -0.7, 0.7) }) }
              }
              SliderRow {
                st: studio
                label: strings.t("studio.char.ringOpen"); minimum: 0; maximum: 100; step: 1
                value: studio.toPct(studio.look.planet.ringOpen, 0.12, 0.6)
                valueText: studio.third(liveValue, "studio.char.ringOpen")
                onCommit: function(v) { studio.savePlanet({ ringOpen: studio.fromPct(v, 0.12, 0.6) }) }
              }
              SliderRow {
                st: studio
                label: strings.t("studio.char.ringWidth"); minimum: 0; maximum: 100; step: 1
                value: studio.toPct(studio.look.planet.ringWidth, 0.5, 1.6)
                valueText: studio.third(liveValue, "studio.char.ringWidth")
                onCommit: function(v) { studio.savePlanet({ ringWidth: studio.fromPct(v, 0.5, 1.6) }) }
              }
            }
            Text {
              textFormat: Text.PlainText
              text: strings.t("studio.char.features")
              color: studio.fg
              font.family: Style.font.family; font.pixelSize: Style.font.body
            }
            Flow {
              width: parent.width
              spacing: Style.spacing.sm
              Repeater {
                model: Looks.FEATURES
                Rectangle {
                  required property string modelData
                  readonly property bool on: (studio.look.planet.features || []).indexOf(modelData) >= 0
                  width: featText.implicitWidth + Style.spacing.lg * 2; height: featText.implicitHeight + Style.spacing.sm * 2
                  radius: height / 2
                  color: on ? Qt.rgba(studio.accent.r, studio.accent.g, studio.accent.b, 0.18) : Qt.rgba(1, 1, 1, 0.04)
                  border.width: on ? 2 : 1
                  border.color: on ? studio.accent : Qt.rgba(1, 1, 1, 0.14)
                  Text {
                    id: featText
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: strings.t("studio.feature." + parent.modelData)
                    color: parent.on ? studio.accent : studio.fg
                    font.family: Style.font.family; font.pixelSize: Style.font.caption
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: studio.toggleFeature(parent.modelData)
                  }
                }
              }
            }
            ChoiceRow {
              st: studio
              label: strings.t("studio.char.mood")
              value: String(studio.look.planet.mood || "lively")
              options: Looks.MOODS.map(function(m) { return { value: m, label: strings.t("studio.mood." + m) } })
              onPicked: function(v) { studio.savePlanet({ mood: v }) }
            }

            // Your computer lives in the planet (machine.js).
            Header { text: strings.t("studio.section.machine") }
            SwitchRow {
              st: studio; key: "planetMachine"
              label: strings.t("studio.machine.on"); hint: strings.t("studio.machine.hint")
            }
            Column {
              visible: !!studio.cfg.planetMachine
              width: parent.width
              spacing: Style.spacing.xxs
              Repeater {
                model: studio.machineLines
                Text {
                  required property string modelData
                  width: parent.width; wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                  text: "• " + modelData
                  color: studio.fg; opacity: 0.75
                  font.family: Style.font.family; font.pixelSize: Style.font.caption
                }
              }
            }

            // Keep planets, and pass them on as a code.
            Header { text: strings.t("studio.section.share") }
            Row {
              spacing: Style.spacing.md
              Button {
                text: strings.t("studio.share.keep")
                bordered: true
                onClicked: { studio.keepPlanet(studio.look.planet); studio.shareStatus = strings.t("studio.share.kept") }
              }
              Button {
                text: strings.t("studio.share.copy")
                bordered: true
                onClicked: studio.copyPlanetCode()
              }
            }
            Row {
              width: parent.width
              spacing: Style.spacing.md
              TextField {
                id: codeField
                width: parent.width - pasteButton.width - Style.spacing.md
                placeholderText: strings.t("studio.share.placeholder")
                maximumLength: 2048
                onAccepted: if (studio.usePlanetCode(text)) text = ""
              }
              Button {
                id: pasteButton
                text: strings.t("studio.share.use")
                bordered: true
                onClicked: if (studio.usePlanetCode(codeField.text)) codeField.text = ""
              }
            }
            Text {
              visible: studio.shareStatus !== ""
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: studio.shareStatus
              color: studio.accent
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            Text {
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: studio.gallery.length ? strings.t("studio.share.galleryHint") : strings.t("studio.share.empty")
              color: studio.fg; opacity: 0.55
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            Grid {
              visible: studio.gallery.length > 0
              columns: 4
              spacing: Style.spacing.sm
              Repeater {
                model: studio.gallery
                Tile {
                  id: keptTile
                  required property var modelData
                  required property int index
                  st: studio
                  width: (card.innerW - Style.spacing.sm * 3) / 4
                  height: Style.space(88)
                  selected: JSON.stringify(Looks.design(studio.look.planet)) === JSON.stringify(modelData)
                  label: modelData.name
                  onPicked: studio.saveLook("planet", Object.assign({ preset: "custom" }, modelData))
                  PixelSprite {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: -Style.space(8)
                    sprite: Sprites.planet(18, 0, Looks.planet(keptTile.modelData))
                    px: 1
                  }
                  // Forget it.
                  Text {
                    z: 3
                    anchors { right: parent.right; top: parent.top; margins: Style.spacing.xs }
                    textFormat: Text.PlainText
                    text: "×"
                    color: Commons.Color.menu.text; opacity: forgetMouse.containsMouse ? 1 : 0.45
                    font.family: Style.font.family; font.pixelSize: Style.font.body
                    MouseArea {
                      id: forgetMouse
                      anchors.fill: parent; anchors.margins: -Style.space(4)
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: studio.save({ planetGallery: Looks.galleryRemove(studio.cfg.planetGallery, keptTile.index) })
                    }
                  }
                }
              }
            }

            Header { text: strings.t("studio.section.describe") }
            Text {
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: strings.t("studio.describeHint")
              color: studio.fg; opacity: 0.7
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            TextField {
              id: describe
              width: parent.width
              placeholderText: strings.t("studio.describePlaceholder")
              maximumLength: 300
              enabled: !studio.aiBusy
              onAccepted: studio.describePlanet(text)
            }
            Row {
              spacing: Style.spacing.md
              Button {
                text: studio.aiBusy ? strings.t("studio.ai.busy") : strings.t("studio.ai.create")
                bordered: true
                onClicked: studio.describePlanet(describe.text)
              }
              // Who would make it now; the choice itself lives in the AI tab.
              Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: (studio.nowText ? strings.t("studio.madeWith").arg(studio.nowText) : "") + "  " + strings.t("studio.change")
                color: studio.accent
                font.family: Style.font.family; font.pixelSize: Style.font.caption; font.underline: changeMouse.containsMouse
                MouseArea {
                  id: changeMouse
                  anchors.fill: parent
                  anchors.margins: -Style.space(4)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: { studio.tab = "ai"; flick.contentY = 0 }
                }
              }
            }
            Text {
              visible: studio.aiStatus !== ""
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: studio.aiStatus
              color: studio.accent
              font.family: Style.font.family; font.pixelSize: Style.font.body
            }

            Header { text: strings.t("studio.section.memory") }
            SwitchRow { st: studio; key: "memoryScene"; label: strings.t("studio.memoryScene"); hint: strings.t("studio.hint.memoryScene") }
            SwitchRow { st: studio; key: "projectMoons"; label: strings.t("studio.projectMoons"); hint: strings.t("studio.hint.projectMoons") }
            SliderRow {
              st: studio
              label: strings.t("studio.maxMoons"); minimum: 1; maximum: 12; step: 1
              value: Number(studio.cfg.maxMoons) || 8; valueText: String(Math.round(liveValue))
              onCommit: function(v) { studio.save({ maxMoons: Math.round(v) }) }
            }
            TextRow {
              st: studio
              label: strings.t("studio.projectsRoot")
              hint: strings.t("studio.hint.projectsRoot")
              value: String(studio.cfg.projectsRoot || "")
              placeholder: "~/Local/project"
              onCommit: function(v) { if (v && v.length <= 200 && v.indexOf("\n") < 0) studio.save({ projectsRoot: v }) }
            }
          }

          // ------------------------------------------------ crew colours
          Column {
            visible: studio.tab === "crew"
            width: parent.width
            spacing: Style.spacing.md

            // Close-up portraits, in the colours chosen below.
            Rectangle {
              width: parent.width; height: Style.space(124)
              radius: Style.cornerRadius
              color: Qt.rgba(1, 1, 1, 0.04)
              Row {
                anchors.centerIn: parent
                spacing: Style.space(30)
                Portrait { sprite: studio.sprites.astronaut || null; label: strings.t("studio.section.astronaut") }
                Portrait { sprite: studio.sprites.catSit || null; label: strings.t("studio.section.cat") }
                Portrait { sprite: studio.sprites.dog || null; label: strings.t("studio.section.dog") }
                Portrait { sprite: studio.sprites.shuttle || null; label: strings.t("studio.section.shuttle"); px: 4 }
              }
            }

            Header { text: strings.t("studio.section.astronaut") }
            ColorRow { st: studio; part: "astronaut"; field: "suit"; label: strings.t("studio.color.suit") }
            ColorRow { st: studio; part: "astronaut"; field: "visor"; label: strings.t("studio.color.visor") }
            ColorRow { st: studio; part: "astronaut"; field: "accent"; label: strings.t("studio.color.accent") }
            Header { text: strings.t("studio.section.cat") }
            ColorRow { st: studio; part: "cat"; field: "fur"; label: strings.t("studio.color.fur") }
            ColorRow { st: studio; part: "cat"; field: "stripes"; label: strings.t("studio.color.stripes") }
            Header { text: strings.t("studio.section.dog") }
            ColorRow { st: studio; part: "dog"; field: "fur"; label: strings.t("studio.color.fur") }
            ColorRow { st: studio; part: "dog"; field: "spots"; label: strings.t("studio.color.spots") }
            ColorRow { st: studio; part: "dog"; field: "collar"; label: strings.t("studio.color.collar") }
            Header { text: strings.t("studio.section.shuttle") }
            ColorRow { st: studio; part: "shuttle"; field: "hull"; label: strings.t("studio.color.hull") }
            ColorRow { st: studio; part: "shuttle"; field: "stripe"; label: strings.t("studio.color.stripe") }
            Button {
              text: strings.t("studio.resetColors")
              bordered: true
              onClicked: studio.save({ look: { astronaut: null, cat: null, dog: null, shuttle: null } })
            }
          }

          // ------------------------------------------------ agent fleet
          Column {
            visible: studio.tab === "fleet"
            width: parent.width
            spacing: Style.spacing.md

            Text {
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: strings.t("studio.fleetHint")
              color: studio.fg; opacity: 0.7
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            SwitchRow { st: studio; key: "fleet"; label: strings.t("studio.fleet") }
            SwitchRow {
              st: studio; key: "sessionMissions"
              label: strings.t("studio.sessionMissions"); hint: strings.t("studio.hint.sessionMissions")
              enabledRow: !!studio.cfg.fleet
            }
            SwitchRow {
              visible: studio.hubPresent
              st: studio; key: "hub"; label: strings.t("studio.hub"); hint: strings.t("studio.hint.hub")
              enabledRow: !!studio.cfg.fleet
            }

            Header { text: strings.t("studio.section.hangars") }
            SwitchRow {
              st: studio; key: "fleetAll"; label: strings.t("studio.fleetAll"); hint: strings.t("studio.hint.fleetAll")
              enabledRow: !!studio.cfg.fleet
            }
            SliderRow {
              st: studio
              label: strings.t("studio.maxHangars"); minimum: 4; maximum: 10; step: 1
              value: Number(studio.cfg.maxHangars) || 7; valueText: String(Math.round(liveValue))
              onCommit: function(v) { studio.save({ maxHangars: Math.round(v) }) }
            }
            Text {
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: strings.t("studio.hint.maxHangars")
              color: studio.fg; opacity: 0.55
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            SwitchRow {
              st: studio
              label: strings.t("studio.shipWear"); hint: strings.t("studio.hint.shipWear")
              checked: studio.cfg.shipWear !== false
              onFlip: studio.save({ shipWear: studio.cfg.shipWear === false })
            }
            // The four wear levels of one ship, new to wrecked.
            Rectangle {
              width: parent.width; height: Style.space(64)
              radius: Style.cornerRadius
              color: Qt.rgba(1, 1, 1, 0.04)
              opacity: studio.cfg.shipWear !== false ? 1 : 0.4
              Row {
                anchors.centerIn: parent
                spacing: Style.space(28)
                Repeater {
                  model: 4
                  Column {
                    required property int index
                    spacing: Style.spacing.xxs
                    PixelSprite {
                      anchors.horizontalCenter: parent.horizontalCenter
                      sprite: Sprites.ship(Fleet.shipKind("claude", studio.look.shipKinds),
                        studio.look.ships.claude || Fleet.colorFor("claude"), index)
                      px: 4
                    }
                    Text {
                      anchors.horizontalCenter: parent.horizontalCenter
                      textFormat: Text.PlainText
                      text: strings.t("studio.wear." + index)
                      color: studio.fg; opacity: 0.6
                      font.family: Style.font.family; font.pixelSize: Style.font.caption
                    }
                  }
                }
              }
            }

            Header { text: strings.t("studio.section.ships") }
            Text {
              width: parent.width; wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: strings.t("studio.hint.ships")
              color: studio.fg; opacity: 0.55
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            Repeater {
              model: studio.activeAgents
              AgentRow { st: studio; agent: modelData; required property string modelData }
            }
            Text {
              visible: studio.otherAgents.length > 0
              textFormat: Text.PlainText
              text: (studio.showOtherAgents ? "▾ " : "▸ ") + strings.t("studio.agent.more").arg(studio.otherAgents.length)
              color: studio.accent
              font.family: Style.font.family; font.pixelSize: Style.font.body; font.underline: moreMouse.containsMouse
              MouseArea {
                id: moreMouse
                anchors.fill: parent
                anchors.margins: -Style.space(4)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: studio.showOtherAgents = !studio.showOtherAgents
              }
            }
            Repeater {
              model: studio.showOtherAgents ? studio.otherAgents : []
              AgentRow { st: studio; agent: modelData; required property string modelData }
            }
          }

          // ------------------------------------------------ AI and agents
          Column {
            visible: studio.tab === "ai"
            width: parent.width
            spacing: Style.spacing.md

            // What this computer has: found by agents_detect.py when the
            // Studio opens, and again on demand.
            Header { text: strings.t("studio.section.found") }
            Text {
              visible: !studio.detected
              textFormat: Text.PlainText
              text: strings.t("studio.found.searching")
              color: studio.fg; opacity: 0.6
              font.family: Style.font.family; font.pixelSize: Style.font.caption
            }
            Column {
              visible: !!studio.detected
              width: parent.width
              spacing: Style.spacing.xs
              Repeater {
                model: studio.foundLines
                Row {
                  required property var modelData
                  spacing: Style.spacing.sm
                  Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(8); height: width; radius: width / 2
                    color: modelData.ok ? "#5dff9d" : Qt.rgba(1, 1, 1, 0.25)
                  }
                  Text {
                    textFormat: Text.PlainText
                    text: modelData.text
                    color: studio.fg; opacity: modelData.ok ? 0.9 : 0.55
                    font.family: Style.font.family; font.pixelSize: Style.font.caption
                  }
                }
              }
            }
            Row {
              spacing: Style.spacing.md
              Button {
                text: strings.t("studio.found.setup")
                bordered: true
                enabled: !!studio.detected
                opacity: enabled ? 1 : 0.4
                onClicked: studio.proposal = AiSetup.recommend(studio.detected, studio.cfg)
              }
              Button {
                text: studio.detecting ? strings.t("studio.found.searchingShort") : strings.t("studio.found.again")
                bordered: true
                onClicked: studio.detect()
              }
            }
            // What "set up for me" would change, to confirm first.
            Rectangle {
              visible: !!studio.proposal
              width: parent.width
              height: proposalCol.implicitHeight + Style.spacing.lg * 2
              radius: Style.cornerRadius
              color: Qt.rgba(studio.accent.r, studio.accent.g, studio.accent.b, 0.1)
              border.width: 1; border.color: studio.accent
              Column {
                id: proposalCol
                x: Style.spacing.lg; y: Style.spacing.lg
                width: parent.width - Style.spacing.lg * 2
                spacing: Style.spacing.sm
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("studio.setup.title")
                  color: studio.fg
                  font.family: Style.font.family; font.pixelSize: Style.font.body; font.bold: true
                }
                Repeater {
                  model: studio.proposal ? studio.proposal.notes : []
                  Text {
                    required property string modelData
                    width: proposalCol.width; wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: "• " + strings.t("studio.setup." + modelData)
                    color: studio.fg
                    font.family: Style.font.family; font.pixelSize: Style.font.caption
                  }
                }
                Row {
                  spacing: Style.spacing.md
                  Button {
                    text: strings.t("studio.setup.apply")
                    bordered: true
                    onClicked: { studio.save(studio.proposal.patch); studio.proposal = null }
                  }
                  Button {
                    text: strings.t("studio.setup.cancel")
                    bordered: true
                    onClicked: studio.proposal = null
                  }
                }
              }
            }

            Header { text: strings.t("studio.section.who") }
            Flow {
              width: parent.width
              spacing: Style.spacing.md
              Repeater {
                model: AiSetup.ENGINES
                EngineCard {
                  required property string modelData
                  st: studio
                  width: (card.innerW - Style.spacing.md) / 2
                  selected: String(studio.ai.engine || "auto") === modelData
                  title: strings.t("studio.engine." + modelData)
                  body: strings.t("studio.engine." + modelData + ".body")
                  status: {
                    if (!studio.detected) return ""
                    var why = AiSetup.available(modelData, studio.ai, studio.detected)
                    return why ? strings.t("studio.why." + why) : strings.t("studio.engine.ready")
                  }
                  ok: !!studio.detected && AiSetup.available(modelData, studio.ai, studio.detected) === ""
                  onPicked: studio.pickEngine(modelData)
                }
              }
            }
            // The engine a planet would really be made with right now.
            Rectangle {
              visible: !!studio.detected
              width: parent.width
              height: nowCol.implicitHeight + Style.spacing.md * 2
              radius: Style.cornerRadius
              color: Qt.rgba(1, 1, 1, 0.05)
              Column {
                id: nowCol
                x: Style.spacing.md; y: Style.spacing.md
                width: parent.width - Style.spacing.md * 2
                spacing: Style.spacing.xxs
                Text {
                  width: parent.width; wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                  text: strings.t("studio.now").arg(studio.nowText)
                  color: studio.accent
                  font.family: Style.font.family; font.pixelSize: Style.font.body; font.bold: true
                }
                Repeater {
                  model: studio.nowEngine ? studio.nowEngine.skipped : []
                  Text {
                    required property var modelData
                    width: nowCol.width; wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: strings.t("studio.engine." + modelData.engine) + ": " + strings.t("studio.why." + modelData.why)
                    color: studio.fg; opacity: 0.6
                    font.family: Style.font.family; font.pixelSize: Style.font.caption
                  }
                }
              }
            }

            // Everything else, folded away.
            Text {
              textFormat: Text.PlainText
              text: (studio.advanced ? "▾ " : "▸ ") + strings.t("studio.advanced")
              color: studio.accent
              font.family: Style.font.family; font.pixelSize: Style.font.body; font.underline: advMouse.containsMouse
              MouseArea {
                id: advMouse
                anchors.fill: parent
                anchors.margins: -Style.space(4)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: studio.advanced = !studio.advanced
              }
            }
            Column {
              visible: studio.advanced
              width: parent.width
              spacing: Style.spacing.md

              Header { text: strings.t("studio.section.hubAi") }
              ChoiceRow {
                st: studio
                label: strings.t("studio.hubAi.agent")
                hint: strings.t("studio.hubAi.agentHint")
                value: String(studio.ai.hubAgent || "auto")
                options: studio.hubAgentOptions
                onPicked: function(v) { studio.saveAi({ hubAgent: v }) }
              }
              // Your agents straight from their CLIs: no Hub needed.
              SwitchRow {
                st: studio
                label: strings.t("studio.cli.use"); hint: strings.t("studio.cli.useHint")
                checked: studio.ai.cli === true
                onFlip: studio.saveAi({ cli: studio.ai.cli !== true })
              }
              Text {
                visible: !studio.hubPresent
                width: parent.width; wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: strings.t("studio.hubAi.missing")
                color: studio.fg; opacity: 0.6
                font.family: Style.font.family; font.pixelSize: Style.font.caption
              }
              Column {
                visible: studio.hubPresent
                width: parent.width
                spacing: Style.spacing.md
                SwitchRow {
                  st: studio
                  label: strings.t("studio.hubAi.use"); hint: strings.t("studio.hubAi.useHint")
                  checked: studio.ai.hub === true
                  onFlip: {
                    var on = studio.ai.hub !== true
                    studio.saveAi({ hub: on, engine: !on && studio.ai.engine === "hub" ? "auto" : studio.ai.engine })
                  }
                }
                Text {
                  textFormat: Text.PlainText
                  text: strings.t("studio.hubAi.workspace")
                  color: studio.fg
                  font.family: Style.font.family; font.pixelSize: Style.font.body
                }
                Dropdown {
                  width: Style.space(300)
                  showLabel: false
                  value: String(studio.ai.hubWorkspace || "")
                  options: [{ value: "", label: strings.t("studio.hubAi.anyWorkspace") }].concat(studio.hubWorkspaces.map(function(w) {
                    return { value: w, label: w }
                  }))
                  onChanged: function(v) { studio.saveAi({ hubWorkspace: v }) }
                }
                Text {
                  width: parent.width; wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                  text: strings.t("studio.hubAi.workspaceHint")
                  color: studio.fg; opacity: 0.55
                  font.family: Style.font.family; font.pixelSize: Style.font.caption
                }
              }

              Header { text: strings.t("studio.section.ollama") }
              Text {
                textFormat: Text.PlainText
                text: strings.t("studio.ai.ollamaModel")
                color: studio.fg
                font.family: Style.font.family; font.pixelSize: Style.font.body
              }
              Dropdown {
                visible: studio.ollamaModels.length > 0
                width: Style.space(300)
                showLabel: false
                value: String(studio.ai.ollamaModel || "")
                options: [{ value: "", label: strings.t("studio.ai.ollamaFirst") }].concat(studio.ollamaModels.map(function(m) {
                  return { value: m, label: m }
                }))
                onChanged: function(v) { studio.saveAi({ ollamaModel: v }) }
              }
              Text {
                visible: studio.ollamaModels.length === 0
                width: parent.width; wrapMode: Text.WordWrap
                textFormat: Text.PlainText
                text: strings.t("studio.ai.ollamaNone")
                color: studio.fg; opacity: 0.55
                font.family: Style.font.family; font.pixelSize: Style.font.caption
              }
              TextRow {
                st: studio
                label: strings.t("studio.ai.ollamaUrl")
                value: String(studio.ai.ollamaUrl || "")
                placeholder: "http://127.0.0.1:11434"
                onCommit: function(v) {
                  if (/^https?:\/\/[\w.\-:\[\]]+$/.test(v)) { studio.saveAi({ ollamaUrl: v }); studio.detect() }
                }
              }

              Header { text: strings.t("studio.section.claudeApi") }
              SwitchRow {
                st: studio
                label: strings.t("studio.ai.claude")
                hint: strings.t("studio.ai.claudeHint")
                checked: studio.ai.claude === true
                onFlip: {
                  var on = studio.ai.claude !== true
                  studio.saveAi({ claude: on, engine: !on && studio.ai.engine === "claude" ? "auto" : studio.ai.engine })
                }
              }
              TextRow {
                st: studio
                label: strings.t("studio.ai.claudeModel")
                value: String(studio.ai.claudeModel || "")
                placeholder: "claude-opus-5-5"
                onCommit: function(v) { if (/^[a-zA-Z0-9._:-]{0,80}$/.test(v)) studio.saveAi({ claudeModel: v }) }
              }
            }
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------- pieces

  // The preview: the planet and the home with its characters, as they are.
  component Diorama: Rectangle {
    id: dio
    radius: Style.cornerRadius
    clip: true
    gradient: Gradient {
      GradientStop { position: 0; color: "#05040f" }
      GradientStop { position: 1; color: "#1a1236" }
    }
    // A few fixed stars.
    Repeater {
      model: 40
      Rectangle {
        required property int index
        width: index % 7 === 0 ? 2 : 1; height: width
        x: (index * 97 % 1000) / 1000 * dio.width
        y: (index * 61 % 1000) / 1000 * dio.height
        color: "#dfe8ff"; opacity: 0.3 + (index % 5) * 0.12
      }
    }
    property real t: 0
    NumberAnimation on t { from: 0; to: Math.PI * 2; duration: 6000; loops: Animation.Infinite; running: studio.opened }

    PixelSprite {
      sprite: studio.sprites.planet || null
      px: sprite ? Math.min(1, (dio.height - 24) / sprite.h) : 1
      x: dio.width * 0.26 - width / 2
      y: (dio.height - height) / 2 + Math.sin(dio.t) * 2
    }

    // The home at px 2, laid out as Castaway.qml lays it out at px 4.
    Item {
      id: dHome
      readonly property real k: 0.5
      width: 384 * k; height: 160 * k
      x: dio.width * 0.68 - width / 2
      // A round home is tall: lift it so its top, where everyone stands, shows.
      y: dio.height * (studio.look.home === "planetoid" ? 0.36 : 0.52) - Math.round(Math.sin(dio.t) * 2)
      readonly property real surface: 32 * k
      function g(x) { var r = Looks.ground(studio.look.home, x); return { dy: r.dy * k, rot: r.rot } }

      PixelSprite { sprite: studio.sprites.home || null; px: 2; x: dHome.width / 2 - width / 2 }
      PixelSprite {
        readonly property var gr: dHome.g(56)
        sprite: studio.sprites.decoLeft || null; px: 2
        x: 56 * dHome.k - width / 2; y: dHome.surface - height + 3 + gr.dy
        rotation: gr.rot; transformOrigin: Item.Bottom
      }
      PixelSprite {
        readonly property var gr: dHome.g(308)
        sprite: studio.sprites.decoRight || null; px: 2
        x: 308 * dHome.k - width / 2; y: dHome.surface - height + 3 + gr.dy
        rotation: gr.rot; transformOrigin: Item.Bottom
      }
      PixelSprite {
        readonly property var gr: dHome.g(226)
        sprite: studio.sprites.fire ? studio.sprites.fire[Math.floor(dio.t * 6) % 3] : null; px: 2
        x: 216 * dHome.k; y: dHome.surface - height + 2 + gr.dy
        rotation: gr.rot; transformOrigin: Item.Bottom
      }
      PixelSprite {
        readonly property var gr: dHome.g(114)
        sprite: studio.sprites.dog || null; px: 2
        x: 92 * dHome.k; y: dHome.surface - height + 2 + gr.dy
        rotation: gr.rot; transformOrigin: Item.Bottom
      }
      PixelSprite {
        readonly property var gr: dHome.g(174)
        sprite: studio.sprites.astronaut || null; px: 2
        x: 150 * dHome.k; y: dHome.surface - height + 2 + gr.dy
        rotation: gr.rot; transformOrigin: Item.Bottom
      }
      PixelSprite {
        readonly property var gr: dHome.g(258)
        sprite: studio.sprites.catSit || null; px: 2
        x: 240 * dHome.k; y: dHome.surface - height + 2 + gr.dy
        rotation: gr.rot; transformOrigin: Item.Bottom
      }
    }
    PixelSprite {
      sprite: studio.sprites.shuttle || null; px: 2
      x: dio.width * 0.55 + Math.cos(dio.t) * 30
      y: dio.height * 0.14 + Math.sin(dio.t * 2) * 4
    }
    Text {
      anchors { left: parent.left; bottom: parent.bottom; margins: Style.spacing.md }
      textFormat: Text.PlainText
      text: studio.look.planet.name + "  ·  " + strings.t("studio.home." + studio.look.home)
      color: "#dfe8ff"; opacity: 0.75
      font.family: Style.font.family; font.pixelSize: Style.font.caption
    }
  }

  component Header: Text {
    textFormat: Text.PlainText
    color: Commons.Color.accent
    font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true
    font.capitalization: Font.AllUppercase
    font.letterSpacing: 1
    topPadding: Style.spacing.sm
  }

  component Portrait: Column {
    id: por
    property var sprite: null
    property string label: ""
    property real px: 5
    spacing: Style.spacing.sm
    Item {
      anchors.horizontalCenter: parent.horizontalCenter
      width: Math.max(Style.space(64), pic.width); height: Style.space(80)
      PixelSprite { id: pic; anchors.centerIn: parent; sprite: por.sprite; px: por.px }
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      textFormat: Text.PlainText
      text: por.label
      color: Commons.Color.menu.text; opacity: 0.7
      font.family: Style.font.family; font.pixelSize: Style.font.caption
    }
  }

  // A selectable card with a picture (its children) and a name.
  component Tile: Rectangle {
    id: tile
    required property var st
    property bool selected: false
    property string label: ""
    signal picked()
    radius: Style.cornerRadius
    color: selected ? Qt.rgba(st.accent.r, st.accent.g, st.accent.b, 0.16)
      : (hover.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.03))
    border.width: selected ? 2 : 1
    border.color: selected ? st.accent : Qt.rgba(1, 1, 1, 0.12)
    clip: true
    // The name on a small dark pill, so it reads over any picture.
    Rectangle {
      z: 2
      anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Style.spacing.sm }
      width: tileName.implicitWidth + Style.spacing.lg * 2; height: tileName.implicitHeight + Style.spacing.xs * 2
      radius: height / 2
      color: Qt.rgba(0.02, 0.02, 0.06, 0.78)
      Text {
        id: tileName
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: tile.label
        color: tile.selected ? tile.st.accent : Commons.Color.menu.text
        font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: tile.selected
      }
    }
    MouseArea {
      id: hover
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: tile.picked()
    }
  }

  // A home thumbnail: ground plus its two landmarks, laid out like
  // Castaway.qml (px 4) at a smaller pixel; a round home sits on its curve.
  component HomeThumb: Item {
    id: ht
    required property var st
    property string home: "island"
    readonly property var t: st.thumbs ? st.thumbs.homes[home] : null
    readonly property real p: home === "planetoid" ? 1.05 : 1.6
    readonly property real k: p / 4
    readonly property real topY: home === "planetoid" ? 22 : 18
    readonly property real surface: topY + 8 * p
    function g(x) { var r = Looks.ground(home, x); return { dy: r.dy * k, rot: r.rot } }
    width: 96 * 1.6; height: 70
    PixelSprite {
      sprite: ht.t ? ht.t.home : null; px: ht.p
      x: ht.width / 2 - width / 2; y: ht.topY
    }
    PixelSprite {
      readonly property var gr: ht.g(56)
      sprite: ht.t ? ht.t.left : null; px: ht.p
      x: ht.width / 2 + (56 - 192) * ht.k - width / 2; y: ht.surface - height + 1.5 * ht.p + gr.dy
      rotation: gr.rot; transformOrigin: Item.Bottom
    }
    PixelSprite {
      readonly property var gr: ht.g(308)
      sprite: ht.t ? ht.t.right : null; px: ht.p
      x: ht.width / 2 + (308 - 192) * ht.k - width / 2; y: ht.surface - height + 1.5 * ht.p + gr.dy
      rotation: gr.rot; transformOrigin: Item.Bottom
    }
  }

  // A labelled switch bound to a config key (or to `checked` + onFlip).
  component SwitchRow: Item {
    id: row
    required property var st
    property string key: ""
    property string label: ""
    property string hint: ""
    property bool checked: key ? !!st.cfg[key] : false
    property bool enabledRow: true
    signal flip()
    width: parent ? parent.width : 0
    height: Math.max(sw.height, texts.height)
    opacity: enabledRow ? 1 : 0.45
    Column {
      id: texts
      anchors { left: parent.left; right: sw.left; rightMargin: Style.spacing.lg; verticalCenter: parent.verticalCenter }
      spacing: Style.spacing.xxs
      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: row.label
        wrapMode: Text.WordWrap
        color: Commons.Color.menu.text
        font.family: Style.font.family; font.pixelSize: Style.font.body
      }
      Text {
        visible: row.hint !== ""
        width: parent.width
        textFormat: Text.PlainText
        text: row.hint
        wrapMode: Text.WordWrap
        color: Commons.Color.menu.text; opacity: 0.55
        font.family: Style.font.family; font.pixelSize: Style.font.caption
      }
    }
    // A clear on/off switch: accent track and knob on the right when on.
    Rectangle {
      id: sw
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      width: Style.space(42); height: Style.space(22); radius: height / 2
      color: row.checked ? Commons.Color.accent : Qt.rgba(1, 1, 1, 0.14)
      border.width: 1
      border.color: row.checked ? Qt.lighter(Commons.Color.accent, 1.2) : Qt.rgba(1, 1, 1, 0.22)
      Behavior on color { ColorAnimation { duration: Style.duration(140) } }
      Rectangle {
        width: parent.height - Style.space(6); height: width; radius: width / 2
        anchors.verticalCenter: parent.verticalCenter
        x: row.checked ? parent.width - width - Style.space(3) : Style.space(3)
        color: row.checked ? "#ffffff" : Qt.rgba(1, 1, 1, 0.6)
        Behavior on x { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
      }
      MouseArea {
        anchors.fill: parent
        anchors.margins: -Style.space(4)
        enabled: row.enabledRow
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (row.key) { var p = ({}); p[row.key] = !row.checked; row.st.save(p) }
          else row.flip()
        }
      }
    }

  }

  // One agent in the Fleet tab: its ship, name and state, a "Visible"
  // switch, and (opened by a click anywhere on the row) its ship's shape and colour.
  component AgentRow: Column {
    id: arow
    required property var st
    property string agent: ""
    readonly property bool shown: st.hidden.indexOf(agent) < 0
    readonly property bool open: st.shipAgent === agent
    readonly property string color: st.look.ships[agent] || Fleet.colorFor(agent)
    width: parent ? parent.width : 0
    spacing: Style.spacing.sm

    Rectangle {
      width: parent.width
      height: Math.max(Style.space(44), info.implicitHeight + Style.spacing.sm * 2)
      radius: Style.cornerRadius
      color: rowMouse.containsMouse || arow.open ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
      MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: arow.st.shipAgent = arow.open ? "" : arow.agent
      }
      Text {
        id: chevron
        anchors { left: parent.left; leftMargin: Style.spacing.sm; verticalCenter: parent.verticalCenter }
        textFormat: Text.PlainText
        text: arow.open ? "▾" : "▸"
        color: Commons.Color.menu.text; opacity: 0.6
        font.family: Style.font.family; font.pixelSize: Style.font.body
      }
      PixelSprite {
        id: preview
        anchors { left: chevron.right; leftMargin: Style.spacing.md; verticalCenter: parent.verticalCenter }
        sprite: Sprites.ship(Fleet.shipKind(arow.agent, arow.st.look.shipKinds), arow.color, 0)
        px: 2
        opacity: arow.shown ? 1 : 0.4
      }
      Column {
        id: info
        anchors { left: preview.right; leftMargin: Style.spacing.md; right: visibleBox.left; rightMargin: Style.spacing.md
                  verticalCenter: parent.verticalCenter }
        opacity: arow.shown ? 1 : 0.5
        Text {
          width: parent.width; elide: Text.ElideRight
          textFormat: Text.PlainText
          text: arow.st.agentName(arow.agent)
          color: Commons.Color.menu.text
          font.family: Style.font.family; font.pixelSize: Style.font.body
        }
        Text {
          visible: text !== ""
          width: parent.width; elide: Text.ElideRight
          textFormat: Text.PlainText
          text: arow.st.agentCaption(arow.agent)
          color: Commons.Color.menu.text; opacity: 0.55
          font.family: Style.font.family; font.pixelSize: Style.font.caption
        }
      }
      Row {
        id: visibleBox
        anchors { right: parent.right; rightMargin: Style.spacing.sm; verticalCenter: parent.verticalCenter }
        spacing: Style.spacing.sm
        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: arow.st.tr("studio.agent.visible")
          color: Commons.Color.menu.text; opacity: 0.6
          font.family: Style.font.family; font.pixelSize: Style.font.caption
        }
        SwitchRow {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(44)
          st: arow.st
          checked: arow.shown
          onFlip: arow.st.toggleHidden(arow.agent)
        }
      }
    }
    Column {
      visible: arow.open
      width: parent.width
      leftPadding: Style.space(28)
      spacing: Style.spacing.sm
      Text {
        textFormat: Text.PlainText
        text: arow.st.tr("studio.agent.shape")
        color: Commons.Color.menu.text
        font.family: Style.font.family; font.pixelSize: Style.font.body
      }
      Flow {
        width: parent.width - Style.space(28)
        spacing: Style.spacing.sm
        Repeater {
          model: [""].concat(Looks.SHIP_KINDS)
          Rectangle {
            required property string modelData
            readonly property bool picked: (arow.st.look.shipKinds[arow.agent] || "") === modelData
            width: kindCol.implicitWidth + Style.spacing.md * 2; height: kindCol.implicitHeight + Style.spacing.sm * 2
            radius: Style.cornerRadius
            color: picked ? Qt.rgba(arow.st.accent.r, arow.st.accent.g, arow.st.accent.b, 0.16) : Qt.rgba(1, 1, 1, 0.04)
            border.width: picked ? 2 : 1
            border.color: picked ? arow.st.accent : Qt.rgba(1, 1, 1, 0.12)
            Column {
              id: kindCol
              anchors.centerIn: parent
              spacing: Style.spacing.xxs
              PixelSprite {
                anchors.horizontalCenter: parent.horizontalCenter
                sprite: Sprites.ship(modelData || Fleet.shipKind(arow.agent, {}), arow.color, 0)
                px: 2
              }
              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: arow.st.tr("studio.kind." + (modelData || "auto"))
                color: Commons.Color.menu.text
                font.family: Style.font.family; font.pixelSize: Style.font.caption
              }
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: { var m = ({}); m[arow.agent] = parent.modelData; arow.st.saveLook("shipKinds", m) }
            }
          }
        }
      }
      ColorRow {
        width: parent.width - Style.space(28)
        st: arow.st; part: "ships"; field: arow.agent; label: arow.st.tr("studio.agent.color"); clearable: true
      }
    }
  }

  // A card to choose an engine: its name, what it does, and whether it can
  // run on this computer.
  component EngineCard: Rectangle {
    id: ecard
    required property var st
    property bool selected: false
    property bool ok: false
    property string title: ""
    property string body: ""
    property string status: ""
    signal picked()
    height: ecol.implicitHeight + Style.spacing.md * 2
    radius: Style.cornerRadius
    color: selected ? Qt.rgba(st.accent.r, st.accent.g, st.accent.b, 0.16)
      : (emouse.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.03))
    border.width: selected ? 2 : 1
    border.color: selected ? st.accent : Qt.rgba(1, 1, 1, 0.12)
    Column {
      id: ecol
      x: Style.spacing.md; y: Style.spacing.md
      width: parent.width - Style.spacing.md * 2
      spacing: Style.spacing.xxs
      Text {
        width: parent.width; wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: ecard.title
        color: ecard.selected ? ecard.st.accent : Commons.Color.menu.text
        font.family: Style.font.family; font.pixelSize: Style.font.body; font.bold: true
      }
      Text {
        width: parent.width; wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: ecard.body
        color: Commons.Color.menu.text; opacity: 0.6
        font.family: Style.font.family; font.pixelSize: Style.font.caption
      }
      Text {
        visible: ecard.status !== ""
        width: parent.width; wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: (ecard.ok ? "● " : "○ ") + ecard.status
        color: ecard.ok ? "#5dff9d" : Commons.Color.menu.text
        opacity: ecard.ok ? 0.9 : 0.5
        font.family: Style.font.family; font.pixelSize: Style.font.caption
      }
    }
    MouseArea {
      id: emouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: ecard.picked()
    }
  }

  // A labelled one-line text field that saves on Enter or when it loses focus.
  component TextRow: Column {
    id: trow
    required property var st
    property string label: ""
    property string hint: ""
    property string value: ""
    property string placeholder: ""
    signal commit(string v)
    width: parent ? parent.width : 0
    spacing: Style.spacing.sm
    Text {
      textFormat: Text.PlainText
      text: trow.label
      color: Commons.Color.menu.text
      font.family: Style.font.family; font.pixelSize: Style.font.body
    }
    Text {
      visible: trow.hint !== ""
      width: parent.width; wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: trow.hint
      color: Commons.Color.menu.text; opacity: 0.55
      font.family: Style.font.family; font.pixelSize: Style.font.caption
    }
    TextField {
      id: field
      width: parent.width
      text: trow.value
      placeholderText: trow.placeholder
      maximumLength: 200
      function send() { var v = text.trim(); if (v !== trow.value) trow.commit(v) }
      onAccepted: send()
      onActiveFocusChanged: if (!activeFocus) send()
    }
  }

  // A labelled slider that saves when let go; the number follows the knob.
  component SliderRow: Column {
    id: srow
    required property var st
    property string label: ""
    property string valueText: ""
    property alias minimum: sl.minimum
    property alias maximum: sl.maximum
    property alias step: sl.step
    property real value: 0
    readonly property real liveValue: sl.liveValue
    signal commit(real v)
    width: parent ? parent.width : 0
    spacing: Style.spacing.sm
    Item {
      width: parent.width; height: t1.implicitHeight
      Text {
        id: t1
        textFormat: Text.PlainText
        text: srow.label
        color: Commons.Color.menu.text
        font.family: Style.font.family; font.pixelSize: Style.font.body
      }
      Text {
        anchors.right: parent.right
        textFormat: Text.PlainText
        text: srow.valueText
        color: Commons.Color.accent
        font.family: Style.font.family; font.pixelSize: Style.font.body; font.bold: true
      }
    }
    PanelSlider {
      id: sl
      width: parent.width
      height: Math.round(Style.spacing.controlHeight * 0.7)
      value: srow.value
      integer: true
      fillColor: Commons.Color.accent
      knobColor: Commons.Color.menu.text
      trackColor: Qt.rgba(1, 1, 1, 0.12)
      onReleased: function(v) { srow.commit(v) }
    }
  }

  // One choice out of a few, as a row of buttons.
  component ChoiceRow: Column {
    id: crow
    required property var st
    property string label: ""
    property string hint: ""
    property string value: ""
    property var options: []
    signal picked(string v)
    width: parent ? parent.width : 0
    spacing: Style.spacing.sm
    Text {
      visible: crow.label !== ""
      textFormat: Text.PlainText
      text: crow.label
      color: Commons.Color.menu.text
      font.family: Style.font.family; font.pixelSize: Style.font.body
    }
    Text {
      visible: crow.hint !== ""
      width: parent.width; wrapMode: Text.WordWrap
      textFormat: Text.PlainText
      text: crow.hint
      color: Commons.Color.menu.text; opacity: 0.55
      font.family: Style.font.family; font.pixelSize: Style.font.caption
    }
    ButtonGroup {
      value: crow.value
      options: crow.options
      onChanged: function(v) { crow.picked(v) }
    }
  }

  // A colour for one part of one character: swatches, or any #rrggbb.
  component ColorRow: Column {
    id: colrow
    required property var st
    property string part: ""
    property string field: ""
    property string label: ""
    property bool clearable: false
    readonly property string current: st.look[part] ? String(st.look[part][field] || "") : ""
    function pick(c) { var v = ({}); v[field] = c; st.saveLook(part, v) }
    width: parent ? parent.width : 0
    spacing: Style.spacing.sm
    Row {
      spacing: Style.spacing.md
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14); height: width; radius: Style.space(3)
        color: colrow.current || "transparent"
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: colrow.label
        color: Commons.Color.menu.text
        font.family: Style.font.family; font.pixelSize: Style.font.body
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: colrow.current || colrow.st.autoLabel
        color: Commons.Color.menu.text; opacity: 0.45
        font.family: Style.font.family; font.pixelSize: Style.font.caption
      }
      // Back to the automatic colour (ships follow their agent's colour).
      Text {
        visible: colrow.clearable && colrow.current !== ""
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "↺ " + colrow.st.useAutoLabel
        color: Commons.Color.accent
        font.family: Style.font.family; font.pixelSize: Style.font.caption; font.underline: autoMouse.containsMouse
        MouseArea {
          id: autoMouse
          anchors.fill: parent
          anchors.margins: -Style.space(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: colrow.pick("")
        }
      }
    }
    Flow {
      width: parent.width
      spacing: Style.space(6)
      Repeater {
        model: colrow.st.swatches
        Rectangle {
          required property string modelData
          width: Style.space(22); height: width; radius: width / 2
          color: modelData
          border.width: colrow.current === modelData ? Style.space(3) : 1
          border.color: colrow.current === modelData ? Commons.Color.accent : Qt.rgba(1, 1, 1, 0.25)
          scale: swatchMouse.containsMouse ? 1.15 : 1
          MouseArea {
            id: swatchMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: colrow.pick(parent.modelData)
          }
        }
      }
      TextField {
        width: Style.space(96)
        height: Style.space(22)
        topPadding: 0; bottomPadding: 0
        placeholderText: "#rrggbb"
        maximumLength: 7
        font.pixelSize: Style.font.caption
        onAccepted: {
          var v = text.trim()
          if (v.charAt(0) !== "#") v = "#" + v
          if (/^#[0-9a-fA-F]{6}$/.test(v)) { colrow.pick(v.toLowerCase()); text = "" }
        }
      }
    }
  }
}
