pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

// Les notifications, dépliées sous la cloche de la barre du haut (TopIsland) :
// celles qu'on n'a pas encore fermées, la plus récente en haut
// (services/Notifications.qml). En tête, leur nombre et de quoi tout effacer.
//
//   3 notifications                                      (Tout effacer)
//   ╭ [ic] Firefox · 14:02 ─────────────────────────────────────── ✕ ╮
//   │      Téléchargement terminé                                    │
//   ╰────────────────────────────────────────────────────────────────╯
Item {
    id: root

    readonly property int count: Notifications.all.length
    // Juste ce qu'il faut pour la liste ; le menu la borne, et elle défile.
    implicitHeight: header.implicitHeight + 10 + Math.max(60, list.contentHeight)

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            id: header
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: root.count > 0 ? I18n.trn("notifications.count", root.count) : ""
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
                color: Theme.textSecondary
            }

            GlassButton {
                implicitHeight: 28
                fontSize: Theme.fontSmall
                visible: root.count > 0
                text: I18n.tr("notifications.clear")
                onClicked: Notifications.clear()
            }
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: Notifications.all }

            delegate: NotificationCard {
                required property var modelData
                notification: modelData
                width: list.width
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: I18n.tr("notifications.none")
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                color: Theme.textSecondary
            }
        }
    }
}
