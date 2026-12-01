pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../services"
import "../widgets"

// Le fond des bureaux vides : là où vont les fenêtres. Une surface sous
// elles (couche Bottom, au-dessus de la Surface), ancrée aux quatre bords
// mais sans zone exclusive à ignorer (zone 0, mode Normal) : Hyprland la
// range dans ce que laissent la barre et le panneau, comme une fenêtre, et
// la redimensionne quand le panneau s'ouvre ou se ferme. À l'intérieur, le
// même écart au bord que les fenêtres (gaps_out d'Hyprland, 18).
//
// Deux vues, au choix (Widgets.desktopView) : le géoïde (Globe) ou les
// machines (la flotte en grand, FleetView). Le sélecteur en haut à gauche
// passe de l'une à l'autre ; l'une s'efface pendant que l'autre paraît.
//
//   ╭ ◍ ▭ ╮                       le sélecteur
//   ╰─────╯
//          ╭ zola ╮ ╭ gary ╮ ╭ bernanos ╮
//          ╰──────╯ ╰──────╯ ╰──────────╯
//
// Elle n'existe que le temps où une vue se voit : cachée, elle ne prend
// pas les clics du bureau.
PanelWindow { // qmllint disable uncreatable-type
    id: layer

    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "quickshell-desktop"
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0

    anchors { // qmllint disable unqualified unresolved-type
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    visible: globe.shown || wall.shown

    // Le workspace actif de l'écran n'a aucune fenêtre.
    readonly property var monitor: layer.screen ? Hyprland.monitorFor(layer.screen) : null
    readonly property var workspace: layer.monitor ? layer.monitor.activeWorkspace : null
    readonly property bool empty: layer.workspace !== null
                                  && layer.workspace.toplevels.values.length === 0

    Globe {
        id: globe
        anchors.fill: parent
        anchors.margins: 18
        screen: layer.screen
        active: Widgets.desktopView === "globe"
    }

    // ── Les machines ─────────────────────────────────────────────
    // La flotte, cartes côte à côte, sous le sélecteur. Elle apparaît comme
    // le géoïde : un fondu et un léger grandissement depuis son centre.
    // FleetView n'est chargée que tant qu'elle se voit (sa sonde s'arrête).
    Item {
        id: wall
        anchors.fill: parent
        anchors.margins: 18

        readonly property bool on: layer.empty && Widgets.desktopView === "machines"
        property real appear: wall.on ? 1 : 0
        Behavior on appear {
            NumberAnimation { duration: 460; easing.type: Easing.OutCubic }
        }
        readonly property bool shown: wall.on || wall.appear > 0
        opacity: wall.appear
        visible: opacity > 0
        transform: Scale {
            origin.x: wall.width / 2
            origin.y: wall.height / 2
            xScale: 0.96 + 0.04 * wall.appear
            yScale: 0.96 + 0.04 * wall.appear
        }

        Loader {
            id: fleet
            anchors.fill: parent
            // Sous le sélecteur ; sur les côtés, un peu d'air pour que les
            // cartes ne collent pas au bord.
            anchors.topMargin: switcher.height + 22
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            active: wall.shown
            asynchronous: true
            sourceComponent: FleetView {
                cardMin: 400
            }
        }
    }

    // ── Le sélecteur ─────────────────────────────────────────────
    // En haut à gauche : une icône par vue, la pastille sous celle qui est
    // montrée. Il paraît avec le bureau vide.
    Rectangle {
        id: switcher
        x: 18
        y: 18
        width: switchRow.width + 8
        height: 38
        radius: Theme.radiusSmall + 3
        color: Theme.bgElevated
        opacity: layer.empty ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        readonly property var views: [
            { key: "globe", icon: "globe.svg", label: I18n.tr("desktop.globe") },
            { key: "machines", icon: "monitor.svg", label: I18n.tr("desktop.machines") }
        ]

        Rectangle {
            id: pill
            readonly property int index: Math.max(0, Widgets.desktopViews.indexOf(Widgets.desktopView))
            property real at: pill.index
            Behavior on at { NumberAnimation { duration: 380; easing.type: Easing.OutQuint } }
            x: switchRow.x + pill.at * (switchRow.unit + switchRow.spacing)
            y: switchRow.y
            width: switchRow.unit
            height: switchRow.height
            radius: Theme.radiusSmall
            color: Theme.bgDeep
        }

        Row {
            id: switchRow
            x: 4
            y: 4
            height: parent.height - 8
            spacing: 3
            readonly property real unit: 40

            Repeater {
                model: switcher.views

                Rectangle {
                    id: choice
                    required property var modelData
                    readonly property bool active: Widgets.desktopView === choice.modelData.key

                    width: switchRow.unit
                    height: switchRow.height
                    radius: Theme.radiusSmall
                    color: !choice.active && choiceMa.containsMouse ? Theme.hoverOverlay : "transparent"
                    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }

                    NixIcon {
                        anchors.centerIn: parent
                        iconSize: 16
                        source: "../assets/ui/" + choice.modelData.icon
                        color: choice.active ? Theme.accentColor : Theme.iconColor
                        opacity: choice.active || choiceMa.containsMouse ? 1 : 0.75
                        Behavior on color { ColorAnimation { duration: 260 } }
                        Behavior on opacity { NumberAnimation { duration: 200 } }
                    }

                    MouseArea {
                        id: choiceMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Widgets.setDesktopView(choice.modelData.key)
                        onContainsMouseChanged: {
                            if (choiceMa.containsMouse)
                                switcher.hoverLabel = choice.modelData.label;
                            else if (switcher.hoverLabel === choice.modelData.label)
                                switcher.hoverLabel = "";
                        }
                    }
                }
            }
        }

        // Le nom de la vue survolée, à droite du sélecteur.
        property string hoverLabel: ""
        Text {
            anchors.left: parent.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: switcher.hoverLabel
            opacity: switcher.hoverLabel !== "" ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            font.family: "Inter"
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.textSecondary
        }
    }
}
