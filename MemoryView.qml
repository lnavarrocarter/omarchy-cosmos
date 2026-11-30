pragma ComponentBehavior: Bound
import QtQuick
import "memory.js" as Memory
import "daycycle.js" as Day

// The shared memory on the real planet (data from memory_probe.py):
// - each project has a city on the planet's disc; its GB give the district's
//   extent and every shared document is a lit building; a beacon marks a
//   project someone is working on now;
// - the whole population changes the planet: a brighter halo and a busier
//   ring of traffic as documents and data grow (Memory.planetLevel);
// - capsules carry a new document from its project's moon to its city, and
//   rockets carry a recalled one from its city to the reader's moon.
// - day and night: a city lies where the hour's light (sim.planetLight) falls
//   on the planet; on the night side its windows light up, more the more
//   alive it is (Memory.cityLife);
// - the pointer over a city (or its moon) lifts its blocks, frames it and
//   shows its name (hoverId, from HitLayer's tooltip).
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
  // Each project's fixed spot on the map (memory.js cityMap).
  readonly property var cityPlaces: Memory.cityMap(cityList, planetR)
  readonly property int level: Memory.planetLevel(snapshot.planet)
  // The project under the pointer (HitLayer.hoverCityId).
  property string hoverId: ""
  readonly property var light: sim.planetLight
  // The planet's disc on screen: Sprites.planet(80) drawn at 3 px per pixel.
  readonly property real discR: 240
  // Names placed so they never overlap; the shown ones (documents or work)
  // first, by importance, then the rest, shown only under the pointer.
  readonly property var labelSpots: Memory.labelSpots(cityList.map(function(c, k) {
    var p = cityPlaces[k]
    var shown = c.docs >= 2 || c.working
    return { x: p.x, y: p.y, extent: Memory.cityExtent(c.gb), w: c.name.length * 6 + 8, h: 14,
             rank: (shown ? -1000 : 0) - c.importance }
  }))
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
    var p = cityPlaces[k]
    if (!p) return null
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
      readonly property var slot: root.cityPlaces[index] || ({ x: 0, y: 0 })
      readonly property real extent: Memory.cityExtent(modelData.gb)
      readonly property string tint: Memory.tint(modelData.language, modelData.status)
      readonly property int seed: Memory.hash(modelData.id)
      readonly property real life: Memory.cityLife(modelData)
      // 0 in full sun .. 1 deep on the night side.
      readonly property real bright: Day.lightAt(slot.x, slot.y, root.discR, root.light)
      readonly property real night: Math.max(0, Math.min(1, (0.55 - bright) / 0.4))
      readonly property bool hot: root.hoverId === modelData.id
      // Hover: 0..1, with a little overshoot as the blocks jump up.
      property real pop: hot ? 1 : 0
      Behavior on pop { NumberAnimation { duration: 280; easing.type: Easing.OutBack } }
      x: root.anchor ? Math.round(root.viewRef.localX(root.anchor.x + slot.x)) : 0
      y: root.anchor ? Math.round(root.anchor.y + slot.y) : 0
      z: hot ? 2 : 0

      // City glow on the night side, brighter the more alive.
      Rectangle {
        readonly property real r: city.extent * 1.5 + 6
        x: -r; y: -r * 0.7; width: 2 * r; height: 1.4 * r; radius: height / 2
        color: "#ffcf7a"
        opacity: city.night * city.life * 0.2 + city.pop * 0.1
      }

      // The city's ground: a dark pad edged in the project's colour, so it
      // reads as a settlement on any planet.
      Rectangle {
        readonly property real r: city.extent + 4
        x: -r; y: -r * 0.7; width: 2 * r; height: 1.4 * r; radius: height / 2
        color: "#100e1c"
        opacity: 0.7
        border.color: city.tint
        border.width: city.pop > 0.5 ? 2 : 1
      }

      // The district: blocks scattered by the project's seed, its size from
      // the project's data. At night some windows are lit.
      Repeater {
        model: Math.max(4, Math.round(city.extent / 1.6))
        Item {
          id: block
          required property int index
          readonly property real a: ((city.seed >> (index % 16)) % 360) * Math.PI / 180 + index * 1.7
          readonly property real d: city.extent * Math.sqrt(((city.seed + index * 97) % 100) / 100)
          readonly property bool lit: ((city.seed % 997) * (index + 3) * 7919) % 100 < city.life * 100
          width: 4 + index % 3; height: 4 + (index * 7) % 3
          x: Math.round(d * Math.cos(a) - width / 2)
          y: Math.round(d * Math.sin(a) * 0.7 - height / 2 - city.pop * (2 + index % 3))
          Rectangle {
            anchors.fill: parent
            color: Qt.darker("#3a3350", 1 + city.night * 0.6)
            border.color: city.pop > 0.5 ? city.tint : Qt.darker(city.tint, 2.2)
            border.width: 1
            opacity: 0.92
          }
          Rectangle {
            x: 1; y: 1; width: 2; height: 2
            color: "#ffd98a"
            opacity: block.lit ? city.night : 0
          }
        }
      }

      // Buildings: one per shared document, up to 16; by day in the
      // project's colour, at night with warm lit windows.
      Repeater {
        model: root.pendingWrite(city.modelData.id) ? Math.max(0, Math.min(16, city.modelData.docs) - 1)
                                                    : Math.min(16, city.modelData.docs)
        Rectangle {
          required property int index
          readonly property real a: index * 2.399963 + city.seed % 7
          readonly property real d: Math.min(city.extent, 3 + 2.4 * Math.sqrt(index))
          width: 4
          height: 5 + (city.seed + index * 13) % 6 + Math.round(city.pop * 3)
          x: Math.round(d * Math.cos(a) - width / 2)
          y: Math.round(d * Math.sin(a) * 0.7 - height - city.pop * (4 + index % 4))
          color: city.night > 0.05 ? Qt.tint(city.tint, Qt.rgba(1, 0.86, 0.55, 0.5 * city.night)) : city.tint
          opacity: 0.85 + city.night * 0.15 * Math.sin(root.t * 1.3 + index * 0.9 + city.seed)
          // A lit window on top at night; the whole roof shines on hover.
          Rectangle {
            x: 1; y: 1; width: 2; height: 1
            color: "#fff4d0"
            opacity: Math.min(1, city.night + city.pop)
          }
        }
      }

      // Someone is working here now.
      Rectangle {
        visible: city.modelData.working
        x: -3; y: Math.round(-city.extent * 0.7 - 14 - city.pop * 4)
        width: 6; height: 6; radius: 3
        color: "#ff6b6b"
        opacity: Math.floor(root.t * 2) % 2 ? 1 : 0.25
      }

      // Hover: four pixel corners close in around the city.
      Repeater {
        model: 4
        Item {
          required property int index
          readonly property int sx: index % 2 ? 1 : -1
          readonly property int sy: index < 2 ? -1 : 1
          readonly property real gap: city.extent + 6 + (1 - city.pop) * 12
          visible: city.pop > 0.02
          opacity: Math.min(1, city.pop)
          x: Math.round(sx * gap)
          y: Math.round(sy * gap * 0.75)
          Rectangle { x: parent.sx > 0 ? -6 : 0; y: parent.sy > 0 ? -2 : 0; width: 6; height: 2; color: city.tint }
          Rectangle { x: parent.sx > 0 ? -2 : 0; y: parent.sy > 0 ? -6 : 0; width: 2; height: 6; color: city.tint }
        }
      }

      // The name on a dark plate, readable over any planet.
      Rectangle {
        readonly property var spot: root.labelSpots[city.index] || { dx: 0, dy: 0 }
        readonly property bool shown: city.modelData.docs >= 2 || city.modelData.working
        visible: shown || city.pop > 0.05
        x: spot.dx + (cityName.width - width) / 2
        y: Math.round(spot.dy - city.pop * 2) - 1
        width: cityName.implicitWidth + 6; height: cityName.implicitHeight + 2
        color: "#0b0d1c"
        opacity: (city.hot ? 0.85 : 0.6) * cityName.opacity
      }
      Text {
        id: cityName
        readonly property var spot: root.labelSpots[city.index] || { dx: 0, dy: 0 }
        readonly property bool shown: city.modelData.docs >= 2 || city.modelData.working
        visible: shown || city.pop > 0.05
        x: spot.dx
        y: Math.round(spot.dy - city.pop * 2)
        textFormat: Text.PlainText
        font.family: "monospace"; font.pixelSize: 10; font.bold: city.hot
        color: city.night > 0.5 ? Qt.lighter(city.tint, 1.15) : city.tint
        style: Text.Outline
        styleColor: "#101221"
        opacity: city.hot ? 1 : shown ? 0.85 : Math.min(1, city.pop)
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
