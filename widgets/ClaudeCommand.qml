pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../services"

// Une commande shell de Claude (l'outil Bash), dans la conversation
// (ClaudeConversation) : un vrai bloc de terminal, toujours visible, pas une
// ligne à déplier. En tête, ce que Claude dit faire et l'état ; puis
// l'invite et la commande ; puis la sortie, à part, courte d'abord.
//
//   ╭──────────────────────────────────────────────────────╮
//   │ ›_ Lance les tests                         ✓ terminé │  l'en-tête
//   │ $ cargo test --workspace                          ⧉ │  la commande (copiable)
//   │ ┊ running 42 tests                                   │  la sortie, sur fond plus sombre
//   │ ┊ test result: ok. 42 passed                         │
//   │ ┊ Afficher les 120 lignes                            │
//   ╰──────────────────────────────────────────────────────╯
//
// En échec, le bord, l'état et la sortie virent au rouge, avec le code de
// sortie quand Claude Code le donne (« Exit code 1 » en tête de sortie).
// Les séquences ANSI (couleurs du terminal) sont ôtées.
Rectangle {
    id: cmd

    property var it: ({})
    readonly property string mono: "JetBrains Mono"

    readonly property var input: cmd.it.input || ({})
    readonly property string command: cmd.input.command || ""
    readonly property string description: cmd.input.description || ""
    readonly property bool running: !cmd.it.done
    readonly property bool failed: cmd.it.error === true
    readonly property bool background: cmd.input.run_in_background === true

    // La sortie, sans ANSI ni la ligne « Exit code N » (montrée en tête).
    readonly property string rawOutput: cmd.full !== "" ? cmd.full : (cmd.it.output || "")
    readonly property var exitMatch: /^Exit code (\d+)\s*\n?/.exec(cmd.rawOutput)
    readonly property string exitCode: cmd.exitMatch ? cmd.exitMatch[1] : ""
    readonly property string output: cmd.rawOutput
        .replace(/^Exit code \d+\s*\n?/, "")
        .replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "")
        .replace(/\s+$/, "")
    readonly property var lines: cmd.output === "" ? [] : cmd.output.split("\n")

    // Repliée : les premières lignes ; dépliée : jusqu'à `maxLines`, puis
    // la sortie complète sur demande (persistée par Claude Code ou coupée).
    readonly property int foldAt: 10
    readonly property int maxLines: 400
    property bool expanded: false
    property bool showAll: false
    property string full: ""
    readonly property bool truncated: (cmd.it.persisted || "") !== "" && cmd.full === ""

    implicitHeight: col.implicitHeight + 2
    radius: Theme.radius
    color: Theme.bgElevated
    border.width: 1
    border.color: cmd.failed ? Qt.alpha(Theme.colorDanger, 0.55)
                : cmd.running ? Qt.alpha(Theme.colorCyan, 0.4)
                : Qt.alpha(Theme.textPrimary, 0.08)
    clip: true

    ColumnLayout {
        id: col
        x: 1
        y: 1
        width: parent.width - 2
        spacing: 0

        // ── L'en-tête : ce que Claude fait, et l'état ────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.topMargin: 8
            Layout.bottomMargin: 4
            spacing: 8

            Text {
                text: "›_"
                font.family: cmd.mono
                font.pixelSize: Theme.fontSmall
                font.weight: Font.Bold
                color: Theme.accentColor
            }
            Text {
                Layout.fillWidth: true
                text: cmd.description !== "" ? cmd.description : I18n.tr("claude.cmd.title")
                elide: Text.ElideRight
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                font.weight: Font.Medium
                color: Theme.textSecondary
            }
            // L'état : en cours (un point qui bat), terminé, en échec.
            Row {
                spacing: 5
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: cmd.running
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.colorCyan
                    SequentialAnimation on opacity {
                        running: cmd.running && cmd.visible
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 600; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: cmd.running ? (cmd.background ? I18n.tr("claude.cmd.background") : I18n.tr("claude.chat.running"))
                        : cmd.failed ? (cmd.exitCode !== "" ? I18n.tr("claude.cmd.exit", { n: cmd.exitCode })
                                                            : I18n.tr("claude.cmd.failed"))
                        : "✓ " + I18n.tr("claude.cmd.done")
                    font.family: cmd.mono
                    font.pixelSize: Theme.fontLabel
                    font.weight: Font.DemiBold
                    color: cmd.running ? Theme.colorCyan : cmd.failed ? Theme.colorDanger : Theme.colorSuccess
                }
            }
        }

        // ── La commande ──────────────────────────────────────────
        Item {
            Layout.fillWidth: true
            implicitHeight: cmdText.implicitHeight + 12

            Text {
                id: prompt
                x: 12
                y: 5
                text: "$"
                font.family: cmd.mono
                font.pixelSize: Theme.fontBody
                font.weight: Font.Bold
                color: Theme.accentColor
            }
            TextEdit {
                id: cmdText
                anchors.left: prompt.right
                anchors.leftMargin: 8
                anchors.right: copyBtn.left
                anchors.rightMargin: 6
                y: 5
                text: cmd.command
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                font.family: cmd.mono
                font.pixelSize: Theme.fontBody
                // Sans ligatures : « -- » et « -> » tels qu'on les tape.
                font.features: { "liga": 0, "calt": 0 }
                color: Theme.textPrimary
                selectionColor: Qt.alpha(Theme.accentColor, 0.45)
            }
            // Copier la commande.
            Rectangle {
                id: copyBtn
                anchors.right: parent.right
                anchors.rightMargin: 8
                y: 2
                width: 22
                height: 22
                radius: Theme.radiusSmall
                opacity: cmdHover.hovered || copyMa.containsMouse ? 1 : 0
                color: copyMa.containsMouse ? Theme.hoverOverlay : "transparent"
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Text {
                    anchors.centerIn: parent
                    text: copyMa.copied ? "✓" : "⧉"
                    font.pixelSize: Theme.fontBody
                    color: copyMa.copied ? Theme.colorSuccess : Theme.textSecondary
                }
                MouseArea {
                    id: copyMa
                    property bool copied: false
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Quickshell.clipboardText = cmd.command;
                        copyMa.copied = true;
                        copiedReset.restart();
                    }
                    Timer {
                        id: copiedReset
                        interval: 1200
                        onTriggered: copyMa.copied = false
                    }
                }
            }
            HoverHandler { id: cmdHover }
        }

        // ── La sortie ────────────────────────────────────────────
        // Sur un fond plus sombre, comme la fenêtre d'un terminal ; un filet
        // à gauche, rouge en échec.
        Rectangle {
            Layout.fillWidth: true
            visible: cmd.lines.length > 0 || (!cmd.running && !cmd.background)
            implicitHeight: outCol.implicitHeight + 16
            // Le bas suit l'arrondi de la carte ; le haut reste droit.
            radius: cmd.radius - 1
            color: Theme.bgDeep

            Rectangle {
                width: parent.width
                height: parent.radius
                color: parent.color
            }
            Rectangle {
                x: 0
                width: 2
                height: parent.height - parent.radius
                color: cmd.failed ? Theme.colorDanger : Qt.alpha(Theme.textPrimary, 0.12)
            }

            Column {
                id: outCol
                x: 12
                y: 8
                width: parent.width - 24
                spacing: 6

                TextEdit {
                    width: parent.width
                    visible: cmd.lines.length > 0
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    text: {
                        var n = cmd.showAll ? cmd.lines.length : cmd.expanded ? cmd.maxLines : cmd.foldAt;
                        return cmd.lines.length > n ? cmd.lines.slice(0, n).join("\n") : cmd.output;
                    }
                    wrapMode: TextEdit.WrapAnywhere
                    font.family: cmd.mono
                    font.pixelSize: Theme.fontSmall
                    font.features: { "liga": 0, "calt": 0 }
                    color: cmd.failed ? Qt.lighter(Theme.colorDanger, Theme.darkMode ? 1.15 : 0.9) : Theme.textSecondary
                    selectionColor: Qt.alpha(Theme.accentColor, 0.45)
                }

                // Rien n'est sorti.
                Text {
                    visible: cmd.lines.length === 0
                    text: I18n.tr("claude.cmd.noOutput")
                    font.family: cmd.mono
                    font.pixelSize: Theme.fontSmall
                    font.italic: true
                    color: Theme.textDim
                }

                // Plus, ou moins ; la sortie complète si elle a été coupée.
                Row {
                    spacing: 14
                    Text {
                        visible: cmd.lines.length > cmd.foldAt
                        text: cmd.expanded ? I18n.tr("claude.cmd.less")
                                           : I18n.tr("claude.cmd.more", { n: cmd.lines.length })
                        font.family: "Inter"
                        font.pixelSize: Theme.fontSmall
                        font.weight: Font.Medium
                        color: moreMa.containsMouse ? Theme.accentColor : Theme.textSecondary
                        MouseArea {
                            id: moreMa
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                cmd.expanded = !cmd.expanded;
                                cmd.showAll = false;
                            }
                        }
                    }
                    Text {
                        visible: cmd.truncated || (cmd.expanded && !cmd.showAll && cmd.lines.length > cmd.maxLines)
                        text: I18n.tr("claude.chat.fullOutput")
                        font.family: "Inter"
                        font.pixelSize: Theme.fontSmall
                        font.weight: Font.Medium
                        color: fullMa.containsMouse ? Theme.accentColor : Theme.textSecondary
                        MouseArea {
                            id: fullMa
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if ((cmd.it.persisted || "") !== "")
                                    ClaudeChat.fetchOutput(cmd.it.persisted, (t) => cmd.full = t);
                                cmd.expanded = true;
                                cmd.showAll = true;
                            }
                        }
                    }
                }
            }
        }
    }
}
