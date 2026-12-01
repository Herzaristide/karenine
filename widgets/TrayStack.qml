pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Services.SystemTray
import "../services"

// Les applications en arrière-plan (StatusNotifierItem : Vesktop, Steam,
// Bluetooth…), au-dessus de leur bouton dans la barre du bas : une colonne
// de leurs icônes qui sort de la barre (BarStack), comme le téléphone.
// Clic, la fenêtre revient (ou le menu, si l'appli n'a que lui) ; clic
// droit, son menu ; clic du milieu, son action secondaire ; la molette lui
// est transmise.
BarStack {
    id: root

    // La fenêtre où s'ouvrent leurs menus.
    property var menuWindow: null
    // Une action faite : la colonne peut se refermer.
    signal dismissed()

    readonly property var items: SystemTray.items.values

    actions: root.items.map((item, i) => ({
        name: String(i),
        source: item.icon,
        attention: item.status === Status.NeedsAttention
    }))

    onPicked: (name, button, cell) => {
        var item = root.items[Number(name)];
        if (!item)
            return;
        if (button === Qt.MiddleButton) {
            item.secondaryActivate();
        } else if (button === Qt.RightButton || item.onlyMenu) {
            if (!item.hasMenu || !root.menuWindow)
                return;
            // Le menu, à côté de son icône.
            var p = cell.mapToItem(null, cell.width / 2, cell.height / 2);
            item.display(root.menuWindow, p.x, p.y);
            return;
        } else {
            item.activate();
        }
        root.dismissed();
    }
    onWheeled: (name, delta) => {
        var item = root.items[Number(name)];
        if (item)
            item.scroll(delta, false);
    }
}
