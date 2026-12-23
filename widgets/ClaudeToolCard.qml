pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../services"

// Un outil de Claude autre qu'une commande shell (Read, Edit, Write, Grep,
// Glob, WebFetch, un sous-agent, un outil MCP…), dans la conversation
// (ClaudeConversation) : un bloc dédié, toujours visible, du même dessin que
// celui des commandes (ClaudeCommand). En tête, l'outil, sur quoi il
// travaille et l'état ; dessous, ce qu'il change (le diff d'une édition) ou
// reçoit (ses arguments, pour les outils sans résumé), puis ce qu'il rend.
//
//   ╭──────────────────────────────────────────────────────╮
//   │ ✎ Edit  widgets/FileExplorer.qml      +3 −1  ✓ terminé │
//   │ ┊ - var x = 1                                        │  le diff
//   │ ┊ + var x = 2                                        │
//   │ ┊ Afficher les 48 lignes                             │  rogné : un bouton
//   ╰──────────────────────────────────────────────────────╯
//
// Trop long, un contenu est rogné à quelques lignes (`foldAt`) ; « Afficher
// les N lignes » le déplie (jusqu'à `maxLines`), « Sortie complète » va
// chercher ce que Claude Code a coupé.
Rectangle {
    id: card

    property var it: ({})
    // Le diff d'une édition, [{ sign, text }] (ClaudeConversation.diffLines).
    property var diff: []
    readonly property string mono: "JetBrains Mono"

    readonly property string tool: cmdName(card.it.tool || "")
    readonly property var input: card.it.input || ({})
    readonly property bool running: !card.it.done
    readonly property bool failed: card.it.error === true
    readonly property bool isEdit: card.diff.length > 0
    readonly property bool isAgent: (card.it.agent || "") !== "" || card.it.tool === "Task" || card.it.tool === "Agent"

    // « mcp__claude_ai_Gmail__search » → « Gmail › search ».
    function cmdName(t) {
        return t.replace(/^mcp__/, "").replace(/^claude_ai_/, "").replace(/__/, " › ");
    }

    // Un signe par famille d'outils.
    readonly property string glyph: {
        var t = card.it.tool || "";
        if (["Edit", "MultiEdit", "Write", "NotebookEdit"].indexOf(t) >= 0) return "✎";
        if (t === "Read" || t === "NotebookRead") return "▤";
        if (t === "Grep" || t === "Glob" || t === "LS") return "*";
        if (t === "WebFetch" || t === "WebSearch") return "↗";
        if (card.isAgent) return "✦";
        if (t === "TodoWrite") return "✓";
        if (t.indexOf("mcp__") === 0) return "◆";
        return "•";
    }

    // Les outils que leur résumé (le chemin, le motif, l'adresse) dit assez :
    // pas de bloc d'arguments.
    readonly property bool summarized: ["Read", "NotebookRead", "Edit", "MultiEdit", "Write", "NotebookEdit",
                                        "Grep", "Glob", "LS", "WebFetch", "WebSearch", "Task", "Agent",
                                        "TodoWrite"].indexOf(card.it.tool || "") >= 0
    // Les arguments, une ligne par clé ; les longues valeurs coupées.
    readonly property string args: {
        if (card.summarized)
            return "";
        var keys = Object.keys(card.input);
        return keys.map(k => {
            var v = card.input[k];
            var s = typeof v === "string" ? v : JSON.stringify(v);
            s = s.replace(/\s+/g, " ");
            return k + ": " + (s.length > 300 ? s.slice(0, 300) + "…" : s);
        }).join("\n");
    }

    // + et − d'une édition.
    readonly property int added: card.diff.filter(l => l.sign === "+").length
    readonly property int removed: card.diff.filter(l => l.sign === "-").length

    // Ce que l'outil rend, sans ANSI ; rien pour une édition réussie (le
    // diff dit tout).
    property string full: ""
    readonly property string output: {
        if (card.isEdit && !card.failed)
            return "";
        return (card.full !== "" ? card.full : (card.it.output || ""))
            .replace(/\x1b\[[0-9;?]*[A-Za-z]/g, "")
            .replace(/\s+$/, "");
    }

    implicitHeight: col.implicitHeight + 2
    radius: Theme.radius
    color: Theme.bgElevated
    border.width: 1
    border.color: card.failed ? Qt.alpha(Theme.colorDanger, 0.55)
                : card.running ? Qt.alpha(Theme.colorCyan, 0.4)
                : Qt.alpha(Theme.textPrimary, 0.08)

    ColumnLayout {
        id: col
        x: 1
        y: 1
        width: parent.width - 2
        spacing: 0

        // ── L'en-tête ────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.topMargin: 8
            Layout.bottomMargin: 8
            spacing: 8

            Text {
                text: card.glyph
                font.family: card.mono
                font.pixelSize: Theme.fontBody
                font.weight: Font.Bold
                color: Theme.accentColor
            }
            Text {
                text: card.tool
                font.family: card.mono
                font.pixelSize: Theme.fontSmall
                font.weight: Font.DemiBold
                font.features: { "liga": 0, "calt": 0 }
                color: card.failed ? Theme.colorDanger : Theme.textPrimary
            }
            Text {
                Layout.fillWidth: true
                text: card.it.summary || ""
                elide: Text.ElideMiddle
                font.family: card.mono
                font.pixelSize: Theme.fontSmall
                font.features: { "liga": 0, "calt": 0 }
                color: Theme.textSecondary
            }
            Text {
                visible: card.isEdit
                text: "+" + card.added + " −" + card.removed
                font.family: card.mono
                font.pixelSize: Theme.fontLabel
                color: Theme.textDim
            }
            Row {
                spacing: 5
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: card.running
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.colorCyan
                    SequentialAnimation on opacity {
                        running: card.running && card.visible
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.3; duration: 600; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1; duration: 600; easing.type: Easing.InOutSine }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.running ? I18n.tr("claude.chat.running")
                        : card.failed ? I18n.tr("claude.cmd.failed")
                        : "✓ " + I18n.tr("claude.cmd.done")
                    font.family: card.mono
                    font.pixelSize: Theme.fontLabel
                    font.weight: Font.DemiBold
                    color: card.running ? Theme.colorCyan : card.failed ? Theme.colorDanger : Theme.colorSuccess
                }
            }
        }

        // ── Le diff d'une édition ────────────────────────────────
        Section {
            visible: card.isEdit
            lines: card.diff
            foldAt: 12
        }

        // ── Les arguments ────────────────────────────────────────
        Section {
            visible: card.args !== ""
            lines: card.args === "" ? [] : card.args.split("\n").map(l => ({ sign: "", text: l }))
            foldAt: 6
            tone: Theme.colorCyan
        }

        // ── Ce que l'outil rend ──────────────────────────────────
        Section {
            visible: card.output !== ""
            lines: card.output === "" ? [] : card.output.split("\n").map(l => ({ sign: "", text: l }))
            foldAt: 10
            tone: card.failed ? Theme.colorDanger : Theme.textSecondary
            alert: card.failed
            persisted: card.it.persisted || ""
            onFullRequested: ClaudeChat.fetchOutput(card.it.persisted, (t) => card.full = t)
        }

        // ── Un sous-agent : sa propre conversation ───────────────
        Item {
            Layout.fillWidth: true
            visible: (card.it.agent || "") !== ""
            implicitHeight: 34
            Text {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("claude.pane.openAgent") + "  →"
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                font.weight: Font.Medium
                color: agentMa.containsMouse ? Theme.accentColor : Theme.textSecondary
                MouseArea {
                    id: agentMa
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ClaudeChat.openAgent(card.it.agent, card.input.description || "")
                }
            }
        }
    }

    // Une partie du bloc, sur le fond sombre : des lignes ([{ sign, text }],
    // `sign` « + », « - » ou « @ » pour un diff), rognées à `foldAt` avec
    // un bouton pour voir plus. La dernière partie suit l'arrondi du bloc.
    component Section: Rectangle {
        id: sec
        property var lines: []
        property int foldAt: 10
        property color tone: Theme.textSecondary
        property bool alert: false
        property string persisted: ""
        readonly property int maxLines: 400
        property bool expanded: false
        property bool showAll: false
        signal fullRequested()

        readonly property int shownCount: sec.showAll ? sec.lines.length
                                        : Math.min(sec.lines.length, sec.expanded ? sec.maxLines : sec.foldAt)
        readonly property bool cropped: sec.lines.length > sec.foldAt
        // La dernière partie visible du bloc arrondit son bas.
        readonly property bool last: {
            var kids = col.children;
            for (var i = kids.length - 1; i >= 0; i--)
                if (kids[i].visible)
                    return kids[i] === sec;
            return false;
        }

        Layout.fillWidth: true
        implicitHeight: secCol.implicitHeight + 16
        radius: sec.last ? card.radius - 1 : 0
        color: Theme.bgDeep

        // Le haut reste droit.
        Rectangle {
            visible: sec.last
            width: parent.width
            height: parent.radius
            color: parent.color
        }
        Rectangle {
            width: 2
            height: parent.height - (sec.last ? parent.radius : 0)
            color: sec.alert ? Theme.colorDanger : Qt.alpha(Theme.textPrimary, 0.12)
        }
        // Entre deux parties, un filet.
        Rectangle {
            width: parent.width
            height: 1
            color: Qt.alpha(Theme.textPrimary, 0.05)
        }

        Column {
            id: secCol
            x: 12
            y: 8
            width: parent.width - 24
            spacing: 6

            // Un diff : une ligne colorée par signe ; sinon un seul texte,
            // sélectionnable.
            Column {
                width: parent.width
                visible: sec.lines.length > 0 && sec.lines[0].sign !== ""
                Repeater {
                    model: sec.visible && sec.lines.length > 0 && sec.lines[0].sign !== ""
                           ? sec.lines.slice(0, sec.shownCount) : []
                    Text {
                        required property var modelData
                        width: secCol.width
                        text: (modelData.sign === "@" ? "" : modelData.sign + " ") + modelData.text
                        wrapMode: Text.WrapAnywhere
                        font.family: card.mono
                        font.pixelSize: Theme.fontSmall
                        font.features: { "liga": 0, "calt": 0 }
                        color: modelData.sign === "+" ? Theme.colorSuccess
                             : modelData.sign === "-" ? Theme.colorDanger : Theme.textDim
                    }
                }
            }
            TextEdit {
                width: parent.width
                visible: sec.lines.length > 0 && sec.lines[0].sign === ""
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                text: visible ? sec.lines.slice(0, sec.shownCount).map(l => l.text).join("\n") : ""
                wrapMode: TextEdit.WrapAnywhere
                font.family: card.mono
                font.pixelSize: Theme.fontSmall
                font.features: { "liga": 0, "calt": 0 }
                color: sec.tone
                selectionColor: Qt.alpha(Theme.accentColor, 0.45)
            }

            // Plus, ou moins ; la sortie complète si elle a été coupée.
            Row {
                visible: sec.cropped || sec.persisted !== ""
                spacing: 14
                Text {
                    visible: sec.cropped
                    text: sec.expanded ? I18n.tr("claude.cmd.less")
                                       : I18n.tr("claude.cmd.more", { n: sec.lines.length })
                    font.family: "Inter"
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.Medium
                    color: secMoreMa.containsMouse ? Theme.accentColor : Theme.textSecondary
                    MouseArea {
                        id: secMoreMa
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            sec.expanded = !sec.expanded;
                            sec.showAll = false;
                        }
                    }
                }
                Text {
                    visible: (sec.persisted !== "" && !sec.showAll)
                             || (sec.expanded && !sec.showAll && sec.lines.length > sec.maxLines)
                    text: I18n.tr("claude.chat.fullOutput")
                    font.family: "Inter"
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.Medium
                    color: secFullMa.containsMouse ? Theme.accentColor : Theme.textSecondary
                    MouseArea {
                        id: secFullMa
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (sec.persisted !== "")
                                sec.fullRequested();
                            sec.expanded = true;
                            sec.showAll = true;
                        }
                    }
                }
            }
        }
    }
}
