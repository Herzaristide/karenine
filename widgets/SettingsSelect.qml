pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../services"

// Un réglage à choix, en select horizontal : son titre, puis ses options
// côte à côte en pastilles, la choisie allumée. Au clavier, ↑ / ↓ arrivent
// sur la ligne (Settings.stepFocus), ← / → choisissent l'option d'à côté ;
// la bande défile pour la montrer. Un filet la sépare de la précédente.
//
//   ◉ Langue                                   Français
//   ( Auto ) (( Français )) ( English )
//
//   options : [{ label, value }] ; `current` : la valeur choisie.
Item {
    id: sel

    property string icon: ""
    property string title
    property string subtitle: ""
    property var options: []
    property var current
    signal picked(var value)

    readonly property int index: sel.options.findIndex(o => o.value === sel.current)

    function step(d) {
        var n = sel.options.length;
        if (n === 0)
            return;
        var i = sel.index < 0 ? (d > 0 ? 0 : n - 1) : Math.max(0, Math.min(n - 1, sel.index + d));
        if (i !== sel.index)
            sel.picked(sel.options[i].value);
    }

    Layout.fillWidth: true
    implicitHeight: head.implicitHeight + strip.height + 26

    activeFocusOnTab: true
    Keys.onLeftPressed: sel.step(-1)
    Keys.onRightPressed: sel.step(1)

    // Le filet, sauf pour la première ligne de la carte.
    Rectangle {
        visible: sel.y > 0
        x: 12
        width: parent.width - 24
        height: 1
        color: Theme.dividerColor
    }

    // Le clavier sur la ligne.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: Theme.radiusSmall
        color: Theme.hoverOverlay
        opacity: sel.activeFocus ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    FocusRing { radius: Theme.radiusSmall }

    RowLayout {
        id: head
        x: 12
        y: 10
        width: parent.width - 24
        spacing: 12

        NixIcon {
            visible: sel.icon !== ""
            iconSize: 18
            source: sel.icon !== "" ? "../assets/ui/" + sel.icon : ""
            color: Theme.iconColor
        }
        Text {
            Layout.fillWidth: true
            text: sel.title
            font.family: "Inter"
            font.pixelSize: Theme.fontTitle
            font.weight: Font.Medium
            color: Theme.textPrimary
            elide: Text.ElideRight
        }
        Text {
            visible: sel.subtitle !== ""
            Layout.maximumWidth: head.width * 0.5
            text: sel.subtitle
            font.family: "Inter"
            font.pixelSize: Theme.fontSmall
            color: Theme.textSecondary
            elide: Text.ElideRight
        }
    }

    // Les options, côte à côte ; plus larges que la ligne, elles défilent.
    Flickable {
        id: strip
        x: 12
        y: head.y + head.implicitHeight + 8
        width: parent.width - 24
        height: 28
        contentWidth: pills.implicitWidth
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Behavior on contentX { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

        // La choisie reste en vue.
        function reveal() {
            var it = pillRepeater.itemAt(sel.index);
            if (!it || strip.contentWidth <= strip.width)
                return;
            if (it.x < strip.contentX)
                strip.contentX = Math.max(0, it.x - 12);
            else if (it.x + it.width > strip.contentX + strip.width)
                strip.contentX = Math.min(strip.contentWidth - strip.width, it.x + it.width - strip.width + 12);
        }

        Row {
            id: pills
            spacing: 6

            Repeater {
                id: pillRepeater
                model: sel.options

                Rectangle {
                    id: pill
                    required property var modelData
                    required property int index
                    readonly property bool chosen: pill.index === sel.index
                    width: pillLabel.implicitWidth + 22
                    height: 28
                    radius: height / 2
                    color: pill.chosen ? Theme.selectedFill
                                       : Qt.alpha(Theme.textPrimary, pillMa.containsMouse ? 0.09 : 0.04)
                    border.width: pill.chosen ? 0 : 1
                    border.color: Theme.dividerColor
                    Behavior on color { ColorAnimation { duration: 140 } }

                    Text {
                        id: pillLabel
                        anchors.centerIn: parent
                        text: pill.modelData.label
                        font.family: "Inter"
                        font.pixelSize: Theme.fontSmall
                        font.weight: pill.chosen ? Font.DemiBold : Font.Medium
                        color: pill.chosen ? Theme.accentColor : Theme.textSecondary
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                    MouseArea {
                        id: pillMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (!pill.chosen) sel.picked(pill.modelData.value)
                    }
                }
            }
        }
    }

    onIndexChanged: Qt.callLater(strip.reveal)
    Component.onCompleted: Qt.callLater(strip.reveal)
}
