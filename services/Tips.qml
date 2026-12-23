pragma Singleton
import QtQuick

// Les infobulles des deux barres : le nom d'une icône, quand on s'y attarde.
// Le bouton survolé se déclare (enter, leave) ; la fenêtre qui flotte
// au-dessus de sa barre (`over` de Bar, `pillWin` de SessionBar) le montre
// (widgets/BarTip.qml), la barre elle-même étant trop étroite.
QtObject {
    id: tips

    // Le bouton survolé, son nom, et la barre où il est : "bar" ou "rail".
    property Item item: null
    property string text: ""
    property string zone: ""
    property bool shown: false

    function enter(item, text, zone) {
        if (text === "")
            return;
        lateHide.stop();
        tips.item = item;
        tips.text = text;
        tips.zone = zone;
        // D'une icône à sa voisine, sans attendre de nouveau.
        if (!tips.shown)
            delay.restart();
    }
    function leave(item) {
        if (tips.item !== item)
            return;
        delay.stop();
        lateHide.restart();
    }
    // Un clic : la bulle gênerait ce qui s'ouvre.
    function dismiss() {
        delay.stop();
        lateHide.stop();
        tips.shown = false;
    }

    property Timer delay: Timer {
        interval: 450
        onTriggered: tips.shown = tips.item !== null
    }
    property Timer lateHide: Timer {
        interval: 80
        onTriggered: tips.shown = false
    }
}
