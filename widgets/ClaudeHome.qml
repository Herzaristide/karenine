pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../services"

// L'accueil de l'onglet Claude : une nouvelle session, pas encore écrite
// (ClaudeChat.isNew), posée sur la conversation vide. On choisit le
// dossier, puis on écrit dans le champ de la conversation, dessous : le
// premier message démarre la session. Les sessions existantes sont dans
// la barre des sessions, au bord droit de l'écran (SessionBar).
//
//                     ✦
//            Que veux-tu faire ?
//
//   DANS
//   (karenine) (gpoc) (anna) (dotfiles) (Autre dossier…)
//
//          Ouvrir dans un terminal ›_
//
//   RÉCENTES
//   Treemap des disques                         ›_   un clic la rouvre ici
//   karenine · main · 3 h
Item {
    id: home

    readonly property string cwd: ClaudeChat.session.cwd || ""
    // Les dossiers récents, et celui qui est choisi s'il n'en est pas.
    readonly property var dirs: {
        var list = Places.projects.slice(0, 8);
        if (home.cwd !== "" && !list.some(p => p.dir === home.cwd))
            list = Places.named([home.cwd]).concat(list);
        return list;
    }

    // Alt+← / Alt+→ (ClaudeConversation.stepPane) : le dossier d'à côté,
    // en boucle ; le champ garde le clavier.
    function stepDir(d) {
        var list = home.dirs;
        if (list.length === 0)
            return;
        var i = list.findIndex(p => p.dir === home.cwd);
        var next = i < 0 ? (d > 0 ? 0 : list.length - 1) : (i + d + list.length) % list.length;
        ClaudeChat.homeIn(list[next].dir);
    }

    // Les dernières sessions terminées, la plus récente d'abord.
    readonly property var recent: ClaudeSessions.recent.slice()
        .sort((a, b) => (b.updated || 0) - (a.updated || 0))
        .slice(0, 6)

    // « 2 min », « 3 h », « 21 nov. ».
    property int tick: 0
    Timer {
        interval: 30000
        running: home.visible
        repeat: true
        onTriggered: home.tick++
    }
    function ago(ms) {
        if (!ms)
            return "";
        var sec = Math.max(0, (Date.now() - ms) / 1000);
        if (sec < 60)
            return I18n.tr("claude.state.now");
        if (sec < 3600)
            return I18n.tr("time.minutes", { n: Math.round(sec / 60) });
        if (sec < 86400)
            return I18n.tr("time.hours", { n: Math.round(sec / 3600) });
        return I18n.locale.toString(new Date(ms), "d MMM");
    }

    // Centré tant qu'il tient ; plus haut que la place, il défile.
    Flickable {
        anchors.fill: parent
        contentHeight: Math.max(height, homeCol.implicitHeight + 32)
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: homeCol
            x: (parent.width - width) / 2
            y: Math.max(16, (Math.max(parent.height, 0) - implicitHeight) / 2)
            width: Math.min(home.width - 32, 460)
            spacing: 14

            NixIcon {
                Layout.alignment: Qt.AlignHCenter
                iconSize: 28
                source: "../assets/ui/sparkles.svg"
                color: Theme.accentColor
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: I18n.tr("claude.home.title")
                font.family: "Inter"
                font.pixelSize: 20
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }

            Text {
                Layout.topMargin: 12
                text: I18n.tr("claude.home.in")
                font.family: "Inter"
                font.pixelSize: Theme.fontLabel
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                font.capitalization: Font.AllUppercase
                color: Theme.textDim
            }
            Flow {
                Layout.fillWidth: true
                spacing: 6

                Repeater {
                    model: home.dirs

                    Chip {
                        required property var modelData
                        label: modelData.name
                        active: modelData.dir === home.cwd
                        onPicked: ClaudeChat.homeIn(modelData.dir)
                    }
                }
                Chip {
                    label: I18n.tr("claude.home.other")
                    dim: true
                    onPicked: ClaudeChat.newSessionElsewhere("panel")
                }
            }

            // Le même dossier, dans un terminal plutôt qu'ici.
            Text {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 8
                visible: home.cwd !== ""
                text: I18n.tr("claude.home.terminal") + "  ›_"
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                color: termMa.containsMouse ? Theme.accentColor : Theme.textSecondary
                MouseArea {
                    id: termMa
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Places.visit(home.cwd);
                        ClaudeSessions.startInTerminal(home.cwd);
                    }
                }
            }

            // ── Les sessions récentes ─────────────────────────────────
            // Un clic en rouvre une ici ; ›_ la reprend dans un terminal.
            Text {
                Layout.topMargin: 18
                visible: home.recent.length > 0
                text: I18n.tr("claude.home.recent")
                font.family: "Inter"
                font.pixelSize: Theme.fontLabel
                font.weight: Font.DemiBold
                font.letterSpacing: 0.8
                font.capitalization: Font.AllUppercase
                color: Theme.textDim
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: home.recent.length > 0
                spacing: 2

                Repeater {
                    model: home.recent

                    Rectangle {
                        id: recentRow
                        required property var modelData
                        readonly property bool hovered: rowMa.containsMouse || resumeMa.containsMouse
                        Layout.fillWidth: true
                        implicitHeight: 42
                        radius: Theme.radiusSmall
                        color: recentRow.hovered ? Theme.hoverOverlay : "transparent"
                        Behavior on color { ColorAnimation { duration: 140 } }

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ClaudeSessions.openInPanel(recentRow.modelData)
                        }

                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.right: resumeBtn.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                width: parent.width
                                text: recentRow.modelData.title || recentRow.modelData.project || "—"
                                elide: Text.ElideRight
                                font.family: "Inter"
                                font.pixelSize: Theme.fontBody
                                color: Theme.textPrimary
                            }
                            Text {
                                width: parent.width
                                text: [recentRow.modelData.project || "", recentRow.modelData.branch || "",
                                       home.tick >= 0 ? home.ago(recentRow.modelData.updated) : ""]
                                      .filter(x => x !== "").join(" · ")
                                elide: Text.ElideRight
                                font.family: "Inter"
                                font.pixelSize: Theme.fontLabel
                                color: Theme.textDim
                            }
                        }

                        // La reprendre dans un terminal plutôt qu'ici.
                        Rectangle {
                            id: resumeBtn
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 24
                            height: 24
                            radius: Theme.radiusSmall
                            opacity: recentRow.hovered ? 1 : 0
                            color: resumeMa.containsMouse ? Theme.selectedFill : "transparent"
                            Behavior on opacity { NumberAnimation { duration: 140 } }
                            NixIcon {
                                anchors.centerIn: parent
                                iconSize: 13
                                source: "../assets/icons/terminal.svg"
                                color: resumeMa.containsMouse ? Theme.accentColor : Theme.textSecondary
                            }
                            MouseArea {
                                id: resumeMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ClaudeSessions.resume(recentRow.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    component Chip: Rectangle {
        id: chip
        property string label
        property bool active: false
        property bool dim: false
        signal picked()

        implicitWidth: chipText.implicitWidth + 22
        implicitHeight: 28
        radius: height / 2
        color: chip.active ? Theme.selectedFill : chipMa.containsMouse ? Theme.hoverOverlay : Theme.bgElevated
        border.width: chip.active ? 1 : 0
        border.color: Qt.alpha(Theme.accentColor, 0.6)
        Behavior on color { ColorAnimation { duration: 140 } }

        Text {
            id: chipText
            anchors.centerIn: parent
            text: chip.label
            font.family: "Inter"
            font.pixelSize: Theme.fontBody
            font.weight: chip.active ? Font.DemiBold : Font.Normal
            color: chip.active ? Theme.accentColor : chip.dim ? Theme.textSecondary : Theme.textPrimary
        }
        MouseArea {
            id: chipMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.picked()
        }
    }
}
