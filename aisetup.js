.pragma library

// The Studio's AI set-up, from what agents_detect.py found on this
// computer: which engine a planet would really be made with right now (the
// same order of fallbacks as planet_ai.py), why the others are skipped, and
// the settings to suggest when the user asks Cosmos to set itself up.

var ENGINES = ["auto", "hub", "ollama", "claude", "offline"]
var HUB_AGENTS = ["auto", "local", "claude", "codex", "copilot"]

function orderFor(engine) {
  return { auto: ["hub", "claude", "ollama", "offline"], hub: ["hub", "ollama", "offline"],
           claude: ["claude", "ollama", "offline"], ollama: ["ollama", "offline"], offline: ["offline"] }[engine]
    || ["offline"]
}

// What detection says about each engine: "" when it can run, else why not
// (a key for the Studio's strings: why.<code>).
function blocker(name, ai, d, inAuto) {
  d = d || {}
  var hub = d.hub || {}, ollama = d.ollama || {}, claude = d.claude || {}
  if (name === "hub") {
    if (inAuto && ai.hub !== true) return "hubOff"
    if (!hub.installed) return "hubMissing"
    if (!hub.configured) return "hubUnconfigured"
    if (!hub.online) return "hubOffline"
    var agent = ai.hubAgent || "auto"
    if (agent !== "auto" && agent !== "local" && (hub.agents || []).indexOf(agent) < 0) return "hubAgentMissing"
    var spaces = hub.workspaces || []
    if (!spaces.length) return "hubNoWorkspace"
    if (ai.hubWorkspace && spaces.indexOf(ai.hubWorkspace) < 0) return "hubWorkspaceMissing"
    return ""
  }
  if (name === "claude") {
    if (ai.claude !== true) return "claudeOff"
    if (!claude.key) return "claudeNoKey"
    if (!claude.sdk) return "claudeNoSdk"
    return ""
  }
  if (name === "ollama") {
    if (!ollama.online) return "ollamaOffline"
    var models = ollama.models || []
    if (!models.length) return "ollamaNoModel"
    if (ai.ollamaModel && models.indexOf(ai.ollamaModel) < 0) return "ollamaModelMissing"
    return ""
  }
  return ""
}

// { engine, detail, skipped: [{ engine, why }] } for the current settings.
// detail: the Hub agent, or the Ollama model that would answer.
function effective(ai, d) {
  ai = ai || {}
  var engine = ENGINES.indexOf(ai.engine) >= 0 ? ai.engine : "auto"
  var order = orderFor(engine)
  var skipped = []
  for (var i = 0; i < order.length; i++) {
    var name = order[i]
    var why = blocker(name, ai, d, engine === "auto")
    if (why) {
      // In auto, an engine that is simply off is not worth a warning.
      if (!(engine === "auto" && (why === "hubOff" || why === "claudeOff"))) skipped.push({ engine: name, why: why })
      continue
    }
    var detail = ""
    if (name === "hub") detail = ai.hubAgent && ai.hubAgent !== "auto" ? ai.hubAgent : ""
    if (name === "ollama") detail = ai.ollamaModel || ((d && d.ollama && d.ollama.models) || [])[0] || ""
    return { engine: name, detail: detail, skipped: skipped }
  }
  return { engine: "offline", detail: "", skipped: skipped }
}

// Whether an engine could run at all here (for the Studio's cards), with
// its own switch taken as on.
function available(name, ai, d) {
  if (name === "auto" || name === "offline") return ""
  var on = Object.assign({}, ai || {}, { hub: true, claude: true })
  return blocker(name, on, d, false)
}

// The settings to suggest from detection: the best engine that works here
// (your agents through the Hub, then a local model, then Claude's API, else
// the reader with no AI), the fleet on when there are agents, and the Hub's
// tasks read when the Hub is there. Returns { patch, notes } where patch is
// a config patch and notes are string keys describing it.
function recommend(d, current) {
  d = d || {}
  current = current || {}
  var ai = JSON.parse(JSON.stringify(current.ai || {}))
  var notes = []
  var hub = d.hub || {}, ollama = d.ollama || {}, claude = d.claude || {}
  if (hub.online && (hub.workspaces || []).length) {
    ai.engine = "hub"; ai.hub = true
    if (!ai.hubAgent || (ai.hubAgent !== "auto" && ai.hubAgent !== "local" && (hub.agents || []).indexOf(ai.hubAgent) < 0))
      ai.hubAgent = "auto"
    if (ai.hubWorkspace && hub.workspaces.indexOf(ai.hubWorkspace) < 0) ai.hubWorkspace = ""
    notes.push("engineHub")
  } else if (ollama.online && (ollama.models || []).length) {
    ai.engine = "ollama"
    if (ai.ollamaModel && ollama.models.indexOf(ai.ollamaModel) < 0) ai.ollamaModel = ""
    notes.push("engineOllama")
  } else if (claude.key && claude.sdk) {
    ai.engine = "claude"; ai.claude = true
    notes.push("engineClaude")
  } else {
    ai.engine = "offline"
    notes.push("engineOffline")
  }
  var patch = { ai: ai }
  var agents = (d.agents || []).filter(function(a) { return a.ready || a.cli })
  if (agents.length && current.fleet !== true) { patch.fleet = true; notes.push("fleetOn") }
  if (hub.installed && hub.configured && current.hub !== true) { patch.hub = true; notes.push("hubTasksOn") }
  return { patch: patch, notes: notes }
}

if (typeof module !== "undefined") {
  module.exports = { ENGINES: ENGINES, HUB_AGENTS: HUB_AGENTS, orderFor: orderFor, blocker: blocker, effective: effective,
    available: available, recommend: recommend }
}
