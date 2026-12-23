pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../services"

// La section « Raccourcis » des réglages (widgets/Settings.qml) : tous les
// raccourcis clavier (services/Shortcuts.qml), par groupe. Un champ les
// cherche (ce qu'ils font, leurs touches) ; chaque groupe se déplie
// (Entrée ou Espace sur sa ligne, au clavier). Une recherche déplie tout ce
// qu'elle trouve.
//
//   RACCOURCIS
//   ╭──────────────────────────────────────╮
//   │ [ Chercher un raccourci            ] │
//   │ ⌨ Bureau (Hyprland)     58 raccourcis › │
//   │   Ouvrir kitty          [Super][Entrée] │
//   ╰──────────────────────────────────────╯
SettingsSection {
    id: root

    title: I18n.tr("shortcuts.title")

    // Les groupes dépliés, par titre.
    property var expanded: ({})
    function toggle(t) {
        var e = Object.assign({}, root.expanded);
        e[t] = !e[t];
        root.expanded = e;
    }

    readonly property string query: search.text.trim().toLowerCase()
    function matches(group, item) {
        if (root.query === "")
            return true;
        var hay = [item.desc || "", item.where || "", group.title, Shortcuts.keysText(item.keys)]
            .join(" ").toLowerCase();
        return root.query.split(/\s+/).every(w => hay.indexOf(w) >= 0);
    }
    // Les groupes, réduits à ce que la recherche trouve.
    readonly property var shown: Shortcuts.groups
        .map(g => ({ title: g.title, items: g.items.filter(it => root.matches(g, it)) }))
        .filter(g => g.items.length > 0)

    // ── La recherche ──
    Item {
        Layout.fillWidth: true
        implicitHeight: 50

        Rectangle {
            x: 10
            y: 8
            width: parent.width - 20
            height: 34
            radius: Theme.radiusSmall
            color: Qt.alpha(Theme.textPrimary, search.activeFocus ? 0.09 : 0.05)
            border.color: search.activeFocus ? Qt.alpha(Theme.glow(0), 0.5) : Theme.dividerColor
            border.width: 1

            TextInput {
                id: search
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                color: Theme.textPrimary
                selectByMouse: true
                activeFocusOnTab: true
                clip: true
                Keys.onEscapePressed: (event) => {
                    event.accepted = search.text !== "";
                    search.text = "";
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    visible: search.text === ""
                    text: I18n.tr("shortcuts.search")
                    elide: Text.ElideRight
                    font: search.font
                    color: Theme.textDim
                }
            }
        }
    }

    // ── Les groupes ──
    Repeater {
        model: root.shown

        ColumnLayout {
            id: group
            required property var modelData
            readonly property bool open: root.query !== "" || root.expanded[group.modelData.title] === true
            Layout.fillWidth: true
            spacing: 0

            SettingsRow {
                icon: "keyboard.svg"
                title: group.modelData.title
                subtitle: I18n.trn("shortcuts.count", group.modelData.items.length)
                clickable: true
                onClicked: root.toggle(group.modelData.title)

                NixIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 16
                    source: "../assets/ui/chevron-right.svg"
                    color: Theme.iconColor
                    rotation: group.open ? 90 : 0
                    Behavior on rotation { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
            }

            Repeater {
                model: group.open ? group.modelData.items : []

                Item {
                    id: line
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: Math.max(30, Math.max(texts.implicitHeight, caps.implicitHeight) + 10)

                    Column {
                        id: texts
                        anchors.left: parent.left
                        anchors.leftMargin: 42
                        anchors.right: caps.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            width: parent.width
                            text: line.modelData.desc || ""
                            wrapMode: Text.Wrap
                            font.family: "Inter"
                            font.pixelSize: Theme.fontBody
                            color: Theme.textPrimary
                        }
                        Text {
                            width: parent.width
                            visible: (line.modelData.where || "") !== ""
                            text: line.modelData.where || ""
                            elide: Text.ElideRight
                            font.family: "Inter"
                            font.pixelSize: Theme.fontLabel
                            color: Theme.textDim
                        }
                    }

                    // Les touches : les combinaisons possibles, séparées
                    // d'un « ou » ; dans une suite (Ctrl+Maj+P puis N),
                    // « then » s'écrit « puis ».
                    Row {
                        id: caps
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Repeater {
                            model: line.modelData.keys || []

                            Row {
                                id: combo
                                required property var modelData
                                required property int index
                                spacing: 3

                                Text {
                                    visible: combo.index > 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: I18n.tr("shortcuts.or")
                                    font.family: "Inter"
                                    font.pixelSize: Theme.fontLabel
                                    color: Theme.textDim
                                    rightPadding: 1
                                }
                                Repeater {
                                    model: combo.modelData

                                    Rectangle {
                                        id: cap
                                        required property var modelData
                                        readonly property bool word: cap.modelData === "then"
                                        width: cap.word ? capText.implicitWidth : Math.max(22, capText.implicitWidth + 12)
                                        height: 22
                                        radius: Theme.radiusTiny
                                        color: cap.word ? "transparent" : Qt.alpha(Theme.textPrimary, 0.07)
                                        border.width: cap.word ? 0 : 1
                                        border.color: Theme.dividerColor

                                        Text {
                                            id: capText
                                            anchors.centerIn: parent
                                            text: Shortcuts.label(cap.modelData)
                                            font.family: "Inter"
                                            font.pixelSize: cap.word ? Theme.fontLabel : Theme.fontSmall
                                            font.weight: cap.word ? Font.Normal : Font.Medium
                                            color: cap.word ? Theme.textDim : Theme.textPrimary
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Rien de trouvé.
    Text {
        Layout.fillWidth: true
        Layout.margins: 12
        visible: root.shown.length === 0
        text: I18n.tr("shortcuts.none")
        horizontalAlignment: Text.AlignHCenter
        font.family: "Inter"
        font.pixelSize: Theme.fontBody
        color: Theme.textDim
    }
}
