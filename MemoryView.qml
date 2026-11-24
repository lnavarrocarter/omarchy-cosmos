pragma ComponentBehavior: Bound
import QtQuick
import "memory.js" as Memory

// The shared memory on the real planet (data from memory_probe.py):
// - each project has a city on the planet's disc; its GB give the district's
//   extent and every shared document is a lit building; a beacon marks a
//   project someone is working on now;
// - the whole population changes the planet: a brighter halo and a busier
//   ring of traffic as documents and data grow (Memory.planetLevel);
// - capsules carry a new document from its project's moon to its city, and
//   rockets carry a recalled one from its city to the reader's moon.
// Projects orbit as moons or satellites through Cosmos' own moons
// (Memory.memoryMoonPlan); the fleet carries the models as passengers.
Item {
  id: root
  required property var sim
  required property var viewRef
  readonly property var snapshot: sim.memoryData
  readonly property real t: sim.t
  readonly property var anchor: sim.attractors.find(function(body) { return body.kind === "planet" })
  readonly property real planetR: anchor ? (anchor.radius || 250) : 250
  readonly property bool active: sim.cfg.memoryScene && snapshot.projects.length > 0 && !!anchor
  readonly property var cityList: active ? Memory.cities(snapshot.projects) : []
  readonly property int level: Memory.planetLevel(snapshot.planet)
  visible: active

  function indexOf(rows, id) {
    return rows.findIndex(function(row) { return row.id === id })
  }

  function project(id) {
    return snapshot.projects[indexOf(snapshot.projects, id)] || null
  }

  // A project's city in world coordinates (null if it has none).
  function cityPoint(id) {
    var k = indexOf(cityList, id)
    if (k < 0 || !anchor) return null
    var p = Memory.citySlot(k, cityList.length, planetR)
    return { x: anchor.x + p.x, y: anchor.y + p.y }
  }

  // Where a project is in orbit now (its moon), or its city when it has no moon.
  function orbitPoint(id) {
    var t = root.t
    var moon = Memory.moonFor(project(id), sim.moonMap)
    if (moon) return { x: moon.x, y: moon.y }
    return cityPoint(id) || (anchor ? { x: anchor.x, y: anchor.y - planetR } : { x: 0, y: 0 })
  }

  function tintOf(id) {
    var p = project(id)
    return p ? Memory.tint(p.language, p.status) : "#c9d4ff"
  }

  function pendingWrite(projectId) {
    return sim.memoryFlights.some(function(flight) {
      var memory = root.snapshot.memories.find(function(m) { return m.id === flight.event.memory })
      return flight.event.kind === "write" && !flight.event.revision && memory &&
        memory.project === projectId && t - flight.at < 4
    })
  }

  // ------------------------------------------------- the planet changes
  Item {
    visible: root.active
    x: root.anchor ? root.viewRef.localX(root.anchor.x) : 0
    y: root.anchor ? root.anchor.y : 0

    // A halo that brightens with the population.
    Rectangle {
      readonly property real r: root.planetR + 6 + root.level * 3
      x: -r; y: -r; width: 2 * r; height: 2 * r; radius: r
      color: "transparent"
      border.color: "#8fd8ff"
      border.width: 2 + root.level
      opacity: 0.06 + 0.05 * root.level + 0.02 * Math.sin(root.t * 0.7)
    }

    // A ring of traffic: one light per shared document, up to 36.
    Repeater {
      model: root.active ? Math.min(36, root.snapshot.planet.docs) : 0
      Rectangle {
        required property int index
        readonly property real a: root.t * (0.12 + (index % 3) * 0.03) + index * 2 * Math.PI / Math.max(1, Math.min(36, root.snapshot.planet.docs))
        readonly property real rx: root.planetR + 22 + (index % 4) * 5
        readonly property real px: rx * Math.cos(a)
        readonly property real py: rx * 0.32 * Math.sin(a)
        // The far half of the ring is hidden where the planet covers it.
        visible: Math.sin(a) > 0 || Math.sqrt(px * px + py * py) > root.planetR
        x: px - 1.5
        y: py - 1.5
        width: 3; height: 3
        color: root.cityList.length ? root.tintOf(root.cityList[index % root.cityList.length].id) : "#ffd65a"
        opacity: Math.sin(a) > 0 ? 0.85 : 0.4
      }
    }
  }

  // ------------------------------------------------------------ cities
  Repeater {
    model: root.cityList
    Item {
      id: city
      required property var modelData
      required property int index
      readonly property var slot: Memory.citySlot(index, root.cityList.length, root.planetR)
      readonly property real extent: Memory.cityExtent(modelData.gb)
      readonly property string tint: Memory.tint(modelData.language, modelData.status)
      readonly property int seed: Memory.hash(modelData.id)
      x: root.anchor ? root.viewRef.localX(root.anchor.x + slot.x) : 0
      y: root.anchor ? root.anchor.y + slot.y : 0

      // The district: dark blocks scattered by the project's seed, its size
      // from the project's data.
      Repeater {
        model: Math.max(3, Math.round(city.extent / 2))
        Rectangle {
          required property int index
          readonly property real a: ((city.seed >> (index % 16)) % 360) * Math.PI / 180 + index * 1.7
          readonly property real d: city.extent * Math.sqrt(((city.seed + index * 97) % 100) / 100)
          x: d * Math.cos(a) - width / 2
          y: d * Math.sin(a) * 0.7 - height / 2
          width: 3 + index % 3; height: 3 + (index * 7) % 3
          color: "#262b3f"
          border.color: Qt.darker(city.tint, 2.2)
          border.width: 1
          opacity: 0.9
        }
      }

      // Lit buildings: one per shared document, up to 16.
      Repeater {
        model: root.pendingWrite(city.modelData.id) ? Math.max(0, Math.min(16, city.modelData.docs) - 1)
                                                    : Math.min(16, city.modelData.docs)
        Rectangle {
          required property int index
          readonly property real a: index * 2.399963 + city.seed % 7
          readonly property real d: Math.min(city.extent, 3 + 2.2 * Math.sqrt(index))
          x: d * Math.cos(a) - width / 2
          y: d * Math.sin(a) * 0.7 - height
          width: 3
          height: 4 + (city.seed + index * 13) % 5
          color: city.tint
          opacity: 0.7 + 0.3 * Math.sin(root.t * 1.3 + index * 0.9 + city.seed)
        }
      }

      // Someone is working here now.
      Rectangle {
        visible: city.modelData.working
        x: -3; y: -city.extent * 0.7 - 12
        width: 6; height: 6; radius: 3
        color: "#ff6b6b"
        opacity: Math.floor(root.t * 2) % 2 ? 1 : 0.25
      }

      Text {
        visible: city.modelData.docs >= 2 || city.modelData.working
        x: -implicitWidth / 2
        y: city.extent * 0.7 + 3
        textFormat: Text.PlainText
        font.family: "monospace"; font.pixelSize: 9
        color: city.tint
        style: Text.Outline
        styleColor: "#101221"
        opacity: 0.8
        text: city.modelData.name
      }
    }
  }

  // ---------------------------------------------- capsules and rockets
  Repeater {
    model: root.active ? root.sim.memoryFlights : []
    Item {
      id: transfer
      required property var modelData
      readonly property var event: modelData.event
      readonly property var memory: root.snapshot.memories.find(function(row) { return row.id === event.memory })
      readonly property real progress: (root.t - modelData.at) / 4
      visible: !!memory && progress >= 0 && progress < 1.35
      // Writes: the project's moon -> its city. Reads: the source city -> the reader's moon.
      readonly property var from: !memory ? { x: 0, y: 0 } : event.kind === "read"
        ? (root.cityPoint(memory.project) || root.orbitPoint(memory.project))
        : root.orbitPoint(event.project)
      readonly property var to: !memory ? { x: 0, y: 0 } : event.kind === "read"
        ? root.orbitPoint(event.project)
        : (root.cityPoint(memory.project) || root.orbitPoint(memory.project))
      readonly property string tint: memory ? root.tintOf(memory.project) : "#ffd65a"
      readonly property var pos: Memory.flight(from, to, progress, 55)
      readonly property var next: Memory.flight(from, to, progress + 0.02, 55)
      x: root.viewRef.localX(pos.x)
      y: pos.y

      Rectangle {
        readonly property real pulse: Math.max(0, 1 - transfer.progress * 3)
        visible: transfer.event.kind === "read" && pulse > 0
        width: 6 + (1 - pulse) * 20
        height: width
        x: root.viewRef.localX(transfer.from.x) - transfer.x - width / 2
        y: transfer.from.y - transfer.y - height / 2
        radius: width / 2
        color: "transparent"
        border.color: transfer.tint
        opacity: pulse
      }
      Rectangle {
        visible: transfer.progress >= 1
        width: 4 + (transfer.progress - 1) * 60
        height: width
        x: -width / 2
        y: -height / 2
        radius: width / 2
        color: "transparent"
        border.color: transfer.tint
        opacity: Math.max(0, 1 - (transfer.progress - 1) / 0.35)
      }
      Rectangle {
        visible: transfer.progress < 1
        readonly property var trail: Memory.flight(transfer.from, transfer.to, transfer.progress - 0.025, 55)
        width: 5
        height: 2
        x: trail.x - transfer.pos.x - width / 2
        y: trail.y - transfer.pos.y - height / 2
        color: "#ffbd76"
        opacity: 0.55
      }
      // A capsule (write) is a small lit pod; a rocket (read) uses the rocket art.
      Rectangle {
        visible: transfer.progress < 1 && transfer.event.kind === "write"
        width: 7; height: 7; radius: 3.5
        x: -3.5; y: -3.5
        color: transfer.tint
        border.color: "#f2f4ff"
        border.width: 1
      }
      PixelSprite {
        visible: transfer.progress < 1 && transfer.event.kind === "read"
        px: 2
        sprite: root.sim.sprites.rocket || null
        x: -width / 2
        y: -height / 2
        rotation: Math.atan2(transfer.next.y - transfer.pos.y, transfer.next.x - transfer.pos.x) * 180 / Math.PI
      }
    }
  }
}
