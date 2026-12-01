import QtQuick
import QtQuick.Shapes
import "../services"

// La batterie, dessinée : le corps, sa borne, et dedans le niveau, rempli
// à proportion (`percent`). Remplace assets/ui/battery.svg, dont le
// remplissage était fixe. En charge, l'éclair par-dessus ; le niveau vire au
// vert. Faible (`low`), il vire au rouge.
//
//   ╭────────────────╮
//   │████████░░░░░░░░│▌     52 %
//   ╰────────────────╯
Item {
    id: glyph

    property int percent: 100
    property bool charging: false
    property bool low: false
    property color color: Theme.iconColor
    // La taille de l'icône, comme les autres (BarIcon) : 18.
    property int iconSize: 18

    implicitWidth: glyph.iconSize + 4
    implicitHeight: glyph.iconSize

    readonly property real unit: glyph.iconSize / 24
    readonly property color fillColor: glyph.charging ? Theme.colorSuccess
                                     : glyph.low ? Theme.colorDanger : glyph.color

    // Le corps : 18 × 11 sur une grille de 24, comme l'ancienne icône.
    Rectangle {
        id: body
        x: 1 * glyph.unit
        anchors.verticalCenter: parent.verticalCenter
        width: 18 * glyph.unit
        height: 11 * glyph.unit
        radius: 3 * glyph.unit
        color: "transparent"
        border.width: Math.max(1, 1.7 * glyph.unit)
        border.color: glyph.low && !glyph.charging ? Theme.colorDanger : glyph.color

        // Le niveau : l'intérieur, moins un filet, rempli de gauche à droite.
        Rectangle {
            readonly property real inset: body.border.width + 1.2 * glyph.unit
            readonly property real full: body.width - 2 * inset
            x: inset
            y: inset
            height: body.height - 2 * inset
            width: glyph.percent <= 0 ? 0 : Math.max(1.5 * glyph.unit, full * Math.min(100, glyph.percent) / 100)
            radius: 1.2 * glyph.unit
            color: glyph.fillColor
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }
    // La borne.
    Rectangle {
        x: body.x + body.width + 1.2 * glyph.unit
        anchors.verticalCenter: parent.verticalCenter
        width: 1.8 * glyph.unit
        height: 4.5 * glyph.unit
        radius: 0.9 * glyph.unit
        color: body.border.color
    }
    // En charge : l'éclair, dans l'encre du fond sur le niveau, cerné de la
    // couleur du niveau pour se voir aussi sur la partie vide. Le tracé de
    // assets/ui/bolt.svg (grille de 24), aux 4/10, centré dans le corps.
    Shape {
        id: bolt
        visible: glyph.charging
        readonly property real k: 0.4 * glyph.unit
        x: body.x + body.width / 2 - 11.5 * k
        y: body.y + body.height / 2 - 12 * k
        width: 24 * k
        height: 24 * k
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: Theme.bgDeep
            strokeColor: glyph.fillColor
            strokeWidth: Math.max(1, 0.9 * glyph.unit)
            joinStyle: ShapePath.RoundJoin
            scale: Qt.size(bolt.k, bolt.k)
            PathPolyline {
                path: [Qt.point(13, 2), Qt.point(4, 14), Qt.point(11, 14), Qt.point(10, 22),
                       Qt.point(19, 10), Qt.point(12, 10), Qt.point(13, 2)]
            }
        }
    }
}
