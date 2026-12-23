import QtQuick
import "../services"

// Un curseur fin, pour les réglages des suggestions de la barre (volume,
// accent : `rainbow`, la piste aux teintes de l'accent). `moved` pendant le
// geste, `committed` au lâcher.
Item {
    id: slider

    property real value: 0
    property color knobColor: Theme.accentColor
    property bool rainbow: false
    property real dragValue: -1
    readonly property real shown: dragValue >= 0 ? dragValue : Math.max(0, Math.min(1, value))
    signal moved(real v)
    signal committed(real v)

    // L'accent à une teinte donnée : saturation et luminosité gardées
    // (comme Bar.accentAt).
    function accentAt(h) {
        var c = Theme.accentColor;
        return Qt.hsva(h, Math.max(0.35, c.hsvSaturation), Math.max(0.35, c.hsvValue), 1);
    }

    implicitWidth: 170
    implicitHeight: 18

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: slider.rainbow ? 6 : 4
        radius: height / 2
        color: Qt.alpha(Theme.textPrimary, 0.18)
        gradient: slider.rainbow ? hues : null

        Gradient {
            id: hues
            orientation: Gradient.Horizontal
            GradientStop { position: 0 / 6; color: slider.accentAt(0 / 6) }
            GradientStop { position: 1 / 6; color: slider.accentAt(1 / 6) }
            GradientStop { position: 2 / 6; color: slider.accentAt(2 / 6) }
            GradientStop { position: 3 / 6; color: slider.accentAt(3 / 6) }
            GradientStop { position: 4 / 6; color: slider.accentAt(4 / 6) }
            GradientStop { position: 5 / 6; color: slider.accentAt(5 / 6) }
            GradientStop { position: 6 / 6; color: slider.accentAt(0.999) }
        }
    }
    Rectangle {
        visible: !slider.rainbow
        anchors.verticalCenter: parent.verticalCenter
        width: track.width * slider.shown
        height: track.height
        radius: track.radius
        color: slider.knobColor
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: slider.shown * (slider.width - width)
        width: 14
        height: 14
        radius: height / 2
        color: slider.knobColor
        border.width: 2
        border.color: Theme.bgDeep
    }
    MouseArea {
        anchors.fill: parent
        anchors.topMargin: -8
        anchors.bottomMargin: -8
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function follow(mx) {
            slider.dragValue = Math.max(0, Math.min(1, (mx - 7) / Math.max(1, slider.width - 14)));
            slider.moved(slider.dragValue);
        }
        onPressed: (mouse) => follow(mouse.x)
        onPositionChanged: (mouse) => follow(mouse.x)
        onReleased: {
            slider.committed(slider.dragValue);
            slider.dragValue = -1;
        }
    }
}
