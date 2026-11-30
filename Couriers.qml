import QtQuick
import "travel.js" as Travel

// Ships on the way between places (travel.js): a supply shuttle from the
// station to the planet, a drop for the castaway, a rocket up from the
// planet, a visit from the island. Drawn on every screen, so they cross from
// one monitor to the next; on one screen they fly between the main place
// and its companions. A big planet moment sends the station's shuttle out.
Item {
  id: root

  property var sim: null
  property var viewRef: null

  readonly property real t: { sim.frame; return sim.t }
  readonly property var places: { sim.layoutVersion; return sim.attractors }
  readonly property var extra: sim.planetEvent
    ? [{ id: "rescue", from: "station", to: "planet", at: sim.planetEvent.at + 1.5, art: "shuttle" }] : []
  readonly property var trips: sim.cfg.couriers === false ? [] : Travel.flying(t, places, extra)

  visible: trips.length > 0

  Repeater {
    model: root.trips.length
    Item {
      id: ship
      required property int index
      readonly property var trip: root.trips[index] || null
      readonly property var pos: trip ? Travel.at(trip.route, trip.u) : ({ x: 0, y: 0, scale: 1, heading: 1 })
      readonly property string art: trip ? trip.run.art : "shuttle"
      readonly property bool goingRight: pos.heading > 0

      // Exhaust left along the way.
      Repeater {
        model: 7
        Rectangle {
          required property int index
          readonly property real back: (index + 1) * 0.012
          readonly property var p: ship.trip ? Travel.at(ship.trip.route, Math.max(0, ship.trip.u - back)) : ({ x: 0, y: 0, scale: 1 })
          visible: ship.trip && ship.trip.u - back > 0
          readonly property real s: Math.round((3 + index * 1.2) * p.scale) * 3 / 3
          width: Math.max(3, s); height: width
          x: root.viewRef.localX(p.x) - width / 2; y: p.y - height / 2
          color: index < 2 ? "#ffd27a" : "#b9bcd6"
          opacity: (0.55 - index * 0.07) * Math.min(1, ship.pos.scale * 1.5)
        }
      }

      PixelSprite {
        sprite: ship.art === "rocket" ? root.sim.sprites.rocket || null : root.sim.sprites.shuttle || null
        px: 3
        // The shuttle art faces left, the rocket right.
        mirrored: ship.art === "rocket" ? !ship.goingRight : ship.goingRight
        transformOrigin: Item.Center
        scale: ship.pos.scale
        x: root.viewRef.localX(ship.pos.x) - width / 2
        y: ship.pos.y - height / 2 + Math.sin(root.t * 2.2 + ship.index) * 2
      }
    }
  }
}
