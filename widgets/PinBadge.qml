import QtQuick
import "../services"

// L'épingle d'une session épinglée, dans la barre des sessions (SessionBar) :
// une pastille d'accent, dans le coin bas gauche d'une icône de 30 px, en
// face du point d'état. Entièrement dedans : débordant, elle était rognée.
Rectangle {
    x: 1
    y: 30 - 12 - 1
    width: 12
    height: 12
    radius: height / 2
    color: Theme.accentColor
    border.width: 1.5
    border.color: Theme.bgDeep

    NixIcon {
        anchors.centerIn: parent
        iconSize: 7
        source: "../assets/icons/pin-fill.svg"
        color: Theme.bgDeep
    }
}
