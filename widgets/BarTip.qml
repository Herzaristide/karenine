import QtQuick
import "../services"

// L'infobulle d'une barre (services/Tips.qml) : au-dessus du bouton survolé
// dans celle du bas, à sa gauche dans celle des sessions. À poser dans une
// fenêtre qui a le même bord que la barre ; `origin` y donne le coin haut
// gauche de cette barre.
Rectangle {
    id: tip

    property string zone
    property point origin: Qt.point(0, 0)
    readonly property bool on: Tips.shown && Tips.zone === tip.zone
    // Où est le bouton, relu à chaque nouvelle bulle.
    property rect at: Qt.rect(0, 0, 0, 0)
    function place() {
        if (!tip.on || !Tips.item)
            return;
        var p = Tips.item.mapToItem(null, 0, 0);
        tip.at = Qt.rect(tip.origin.x + p.x, tip.origin.y + p.y, Tips.item.width, Tips.item.height);
    }
    onOnChanged: tip.place()
    Connections {
        target: Tips
        function onItemChanged() { tip.place(); }
    }

    width: label.implicitWidth + 18
    height: 26
    x: tip.zone === "rail" ? tip.at.x - width - 12
       : Math.max(6, Math.min((parent ? parent.width : 0) - width - 6, tip.at.x + (tip.at.width - width) / 2))
    y: tip.zone === "rail" ? tip.at.y + (tip.at.height - height) / 2 : tip.at.y - height - 12
    radius: Theme.radiusSmall
    color: Theme.bgElevated
    border.width: 1
    border.color: Qt.alpha(Theme.textPrimary, 0.12)
    opacity: tip.on ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 120 } }

    Text {
        id: label
        anchors.centerIn: parent
        text: Tips.text
        font.family: "Inter"
        font.pixelSize: Theme.fontSmall
        font.weight: Font.Medium
        color: Theme.textPrimary
    }
}
