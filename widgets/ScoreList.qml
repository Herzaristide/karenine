pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../services"

// Les partitions du panneau Musique : les PDF du dossier `violon` des
// Documents (XDG_DOCUMENTS_DIR), sous-dossiers compris. Un clic ouvre la
// partition dans la visionneuse par défaut (xdg-open) ; le dossier, lui,
// s'ouvre depuis le titre. Pas de base, pas de métadonnées : le nom du
// fichier fait le titre, nettoyé de son préfixe IMSLP et de ses _.
//
//   PARTITIONS                                  (↻)(📁)
//   ╭──────────╮ ╭──────────╮ ╭──────────╮
//   │ ▤        │ │ ▤        │ │ ▤        │   une ligne de tuiles,
//   │ Rieding  │ │ violon   │ │ Kreutzer │   qui défile à la molette
//   │ op. 21   │ │ partit…4 │ │ 2        │
//   ╰──────────╯ ╰──────────╯ ╰──────────╯
//
// La liste est relue à l'ouverture de la vue et au bouton ↻.
ColumnLayout {
    id: scores

    // [{ path, name, sub }], triés par nom.
    property var items: []
    // Le dossier lu, absolu ; vide s'il n'existe pas.
    property string dir: ""
    // Une tuile par partition.
    readonly property int tileW: 140
    readonly property int tileH: 96

    spacing: 8

    function refresh() {
        if (!lister.running)
            lister.running = true;
    }

    // « IMSLP379721-PMLP174709-ORieding_Hungarian_Concerto,_Op.21_violinpart.pdf »
    // → « ORieding Hungarian Concerto, Op.21 violinpart » ; les tirets
    // restent (« Rieding - Concertino op. 21 »).
    function title(file) {
        return file.replace(/\.pdf$/i, "")
                   .replace(/^IMSLP\d+-PMLP\d+-/, "")
                   .replace(/_+/g, " ")
                   .replace(/\s+/g, " ")
                   .trim();
    }

    Component.onCompleted: refresh()
    onVisibleChanged: if (visible) refresh()

    // La première ligne est le dossier, les suivantes les PDF relatifs.
    Process {
        id: lister
        property var lines: []
        command: ["sh", "-c",
            '. "${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs" 2>/dev/null; '
            + 'd="${XDG_DOCUMENTS_DIR:-$HOME/Documents}/violon"; echo "$d"; '
            + '[ -d "$d" ] && find -L "$d" -type f -iname "*.pdf" -printf "%P\\n"']
        stdout: SplitParser {
            onRead: (line) => lister.lines.push(line)
        }
        onRunningChanged: {
            if (running) {
                lines = [];
                return;
            }
            var all = lines;
            lines = [];
            if (all.length === 0)
                return;
            scores.dir = all[0];
            var out = [];
            for (var i = 1; i < all.length; i++) {
                var rel = all[i];
                if (rel === "")
                    continue;
                var slash = rel.lastIndexOf("/");
                out.push({
                    path: scores.dir + "/" + rel,
                    name: scores.title(slash >= 0 ? rel.substring(slash + 1) : rel),
                    sub: slash >= 0 ? rel.substring(0, slash) : ""
                });
            }
            out.sort(function (a, b) { return a.name.localeCompare(b.name); });
            scores.items = out;
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        SectionTitle {
            Layout.fillWidth: true
            text: I18n.tr("scores.title")
        }
        GlassButton {
            implicitWidth: 26
            implicitHeight: 26
            icon: Qt.resolvedUrl("../assets/icons/refresh.svg")
            onClicked: scores.refresh()
        }
        GlassButton {
            implicitWidth: 26
            implicitHeight: 26
            enabled: scores.dir !== ""
            icon: Qt.resolvedUrl("../assets/icons/folder.svg")
            onClicked: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && xdg-open "$1"', "--", scores.dir])
        }
    }

    // En ligne, de gauche à droite : la molette fait défiler la ligne.
    ListView {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: scores.tileH
        orientation: ListView.Horizontal
        clip: true
        spacing: 8
        boundsBehavior: Flickable.StopAtBounds
        model: scores.items

        // La molette verticale fait défiler la ligne.
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: (event) => {
                var d = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y;
                var max = Math.max(0, list.contentWidth - list.width);
                list.contentX = Math.max(0, Math.min(max, list.contentX - d));
            }
        }

        delegate: Rectangle {
            id: row
            required property var modelData

            width: scores.tileW
            height: list.height
            radius: Theme.radiusSmall
            color: Qt.alpha(Theme.textPrimary, rowMa.containsMouse || row.activeFocus ? 0.09 : 0.04)
            Behavior on color { ColorAnimation { duration: 160; easing.type: Easing.OutCubic } }

            function open() {
                Quickshell.execDetached(["xdg-open", row.modelData.path]);
            }

            activeFocusOnTab: true
            Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    row.open();
                    event.accepted = true;
                }
            }

            // L'icône, le nom sur deux lignes, le sous-dossier.
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                NixIcon {
                    source: Qt.resolvedUrl("../assets/icons/file-pdf.svg")
                    iconSize: 18
                    color: Theme.iconColor
                }
                Text {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    text: row.modelData.name
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    font.family: "Inter"
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.Medium
                    color: Theme.textPrimary
                }
                Text {
                    Layout.fillWidth: true
                    visible: row.modelData.sub !== ""
                    text: row.modelData.sub
                    elide: Text.ElideLeft
                    font.family: "Inter"
                    font.pixelSize: Theme.fontLabel
                    color: Theme.textDim
                }
            }

            MouseArea {
                id: rowMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: row.open()
            }

            FocusRing {}
        }

        Text {
            anchors.centerIn: parent
            width: parent.width - 16
            visible: scores.items.length === 0 && !lister.running
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: I18n.tr("scores.empty")
            font.family: "Inter"
            font.pixelSize: Theme.fontSmall
            color: Theme.textDim
        }
    }
}
