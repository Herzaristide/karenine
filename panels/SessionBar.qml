pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "../services"
import "../widgets"

// La barre des sessions : le bord droit de l'écran, au-dessus de la barre
// du bas, toujours là, de la même épaisseur que la barre du bas est haute
// (48 px, dont 39 réservés : le vide côté fenêtres reste hors de la zone,
// pour que l'écart entre une fenêtre et les icônes soit le gaps_out
// d'Hyprland). shell.qml la crée après la barre du bas (qui garde toute la
// largeur) et avant le panneau, qui se range à sa gauche.
//
// En haut, les onglets du panneau de droite (Musique, Explorer, Système,
// Agenda, Réglages) : c'est d'ici seulement qu'on l'ouvre et qu'on passe
// d'un onglet à l'autre. Puis Claude (✦), au-dessus de ses sessions : il
// mène à l'accueil, d'où part une nouvelle session, et ne s'allume que
// là — une session ouverte, c'est son icône qui s'allume. Puis
// une icône par session Claude Code, par urgence (ClaudeSessions.
// sectionsFor), sans celles qui sont terminées sauf épinglées : les initiales de son
// projet et un point d'état. La survoler
// allonge l'icône vers la gauche, avec son titre, son projet, sa branche, son
// état et depuis quand (rien d'autre ne s'ouvre) ; un clic l'ouvre dans
// l'onglet Claude du panneau ; le clic droit l'épingle ou la désépingle.
//
//   ┃ ♫ ┃   Musique, Explorer, Système, Agenda, Réglages
//   ┃ ─ ┃
//   ┃ ✦ ┃   Claude : l'accueil (le nombre qui attend)
//   ┃KA●┃   attend : l'accent, qui pulse
//   ┃ ─ ┃
//   ┃GP●┃   travaille : cyan
//   ┃AN●┃   inactive, encore ouverte
PanelWindow { // qmllint disable uncreatable-type
    id: sidebar

    // Comme la barre du bas : 48 px, des icônes de 30, centrées.
    readonly property int barW: 48
    readonly property int pad: (sidebar.barW - 30) / 2
    // Le même écart que les fenêtres au bord de l'écran (gaps_out d'Hyprland).
    readonly property int edge: 18
    readonly property string uiFont: "Inter"

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-sessions"

    anchors { // qmllint disable unqualified unresolved-type
        top: true
        right: true
        bottom: true
    }
    implicitWidth: sidebar.barW
    exclusiveZone: sidebar.barW - sidebar.pad
    color: Theme.bgDeep

    // ── Les onglets du panneau ───────────────────────────────────
    // En haut de la bande, dans cet ordre ; le panneau n'a plus de barre
    // d'onglets à lui. Leur place est connue (tabTop), pour que le génie du
    // panneau entre dans le bouton de son onglet (SidePanel.buttonTop).
    readonly property var tabs: [
        { key: "music", icon: "music.svg", name: "widget.music" },
        { key: "files", icon: "folder.svg", name: "widget.explorer" },
        { key: "system", icon: "monitor.svg", name: "widget.stats" },
        { key: "agenda", icon: "calendar.svg", name: "widget.agenda" },
        { key: "health", icon: "heartbeat.svg", name: "widget.health" },
        { key: "settings", icon: "settings.svg", name: "widget.settings" }
    ]
    readonly property int tabGap: 8
    function tabTop(key) {
        // Claude : sous les onglets et leur trait (Column, tabGap entre chacun).
        if (key === "claude")
            return sidebar.edge + sidebar.tabs.length * (30 + sidebar.tabGap) + 1 + sidebar.tabGap;
        var i = sidebar.tabs.findIndex(t => t.key === key);
        return sidebar.edge + Math.max(0, i) * (30 + sidebar.tabGap);
    }

    // ── Les sessions ─────────────────────────────────────────────
    // L'heure avance : le partage aujourd'hui / avant se recalcule
    // (sectionsFor lit l'heure, que rien d'autre ne signale).
    property int tick: 0
    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: sidebar.tick++
    }

    // Les sessions ouvertes, et les épinglées : celles qui sont terminées
    // (« ended ») n'y restent que si on les a épinglées ; l'accueil de
    // l'onglet Claude les garde toutes.
    readonly property var stripSections: sidebar.tick >= 0
        ? ClaudeSessions.sectionsFor("", false)
            .map(g => ({ key: g.key,
                         items: g.key === "pinned" ? g.items : g.items.filter(s => s.state !== "ended") }))
            .filter(g => g.items.length > 0)
        : []
    // La session lue : seulement quand le panneau la montre.
    readonly property string currentId: Widgets.panelOpen && Widgets.panelTab === "claude" && ClaudeChat.open
                                        ? ClaudeChat.sessionId : ""

    // « KA » pour karenine, « GP » pour gpoc-api : deux lettres du projet.
    function initials(s) {
        var name = (s.project || s.title || "?").replace(/^[^A-Za-z0-9]+/, "");
        var parts = name.split(/[-_ .]+/).filter(p => p !== "");
        var out = parts.length > 1 ? parts[0][0] + parts[1][0] : name.substring(0, 2);
        return out.toUpperCase() || "?";
    }
    // Ce que porte l'icône : ces initiales, ou « N1 », « N2 » quand plusieurs
    // sessions de la bande auraient les mêmes. Rangées par identifiant, et non
    // par urgence, pour qu'un numéro ne change pas avec l'état.
    readonly property var labels: {
        var groups = {};
        var seen = {};
        sidebar.stripSections.forEach(g => g.items.forEach(s => {
            if (seen[s.id])
                return;
            seen[s.id] = true;
            var key = sidebar.initials(s);
            groups[key] = (groups[key] || []).concat(s.id);
        }));
        var out = {};
        Object.keys(groups).forEach(key => {
            var ids = groups[key].sort();
            ids.forEach((id, i) => out[id] = ids.length > 1 ? key[0] + (i + 1) : key);
        });
        return out;
    }
    function label(s) {
        return sidebar.labels[s.id] || sidebar.initials(s);
    }

    // ── La bande ─────────────────────────────────────────────────
    Rectangle {
        id: strip
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: sidebar.barW
        color: Theme.bgDeep

        Column {
            id: stripHead
            x: sidebar.pad
            y: sidebar.edge
            spacing: sidebar.tabGap

            // Les onglets du panneau : un clic l'ouvre sur l'onglet, un
            // second (le même) le referme.
            Repeater {
                model: sidebar.tabs

                Rectangle {
                    id: tabBtn
                    required property var modelData
                    readonly property bool active: Widgets.panelOpen && Widgets.panelTab === tabBtn.modelData.key
                    width: 30
                    height: 30
                    radius: Theme.radiusSmall
                    color: tabBtn.active ? Theme.selectedFill : tabMa.containsMouse ? Theme.hoverOverlay : "transparent"
                    Behavior on color { ColorAnimation { duration: 160 } }

                    NixIcon {
                        anchors.centerIn: parent
                        iconSize: 16
                        source: "../assets/ui/" + tabBtn.modelData.icon
                        color: tabBtn.active ? Theme.accentColor : tabMa.containsMouse ? Theme.textPrimary : Theme.iconColor
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }
                    MouseArea {
                        id: tabMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: Tips.dismiss()
                        onContainsMouseChanged: {
                            if (tabMa.containsMouse)
                                Tips.enter(tabBtn, I18n.tr(tabBtn.modelData.name), "rail");
                            else
                                Tips.leave(tabBtn);
                        }
                        onClicked: {
                            if (tabBtn.active)
                                Widgets.panelOpen = false;
                            else
                                Widgets.show(tabBtn.modelData.key);
                        }
                    }
                }
            }

            Rectangle {
                x: 7
                width: 16
                height: 1
                color: Theme.dividerColor
            }

            // Claude : l'accueil, d'où part une nouvelle session. Allumé sur
            // l'accueil seulement ; sur une session, c'est son icône. Un clic
            // y mène (en quittant la session lue), un second referme.
            Rectangle {
                id: claudeBtn
                readonly property bool active: Widgets.panelOpen && Widgets.panelTab === "claude"
                                               && ClaudeChat.agent === "" && (ClaudeChat.isNew || !ClaudeChat.open)
                width: 30
                height: 30
                radius: Theme.radiusSmall
                color: claudeBtn.active ? Theme.selectedFill : claudeMa.containsMouse ? Theme.hoverOverlay : "transparent"
                Behavior on color { ColorAnimation { duration: 160 } }

                NixIcon {
                    anchors.centerIn: parent
                    iconSize: 16
                    source: "../assets/ui/sparkles.svg"
                    color: claudeBtn.active ? Theme.accentColor : claudeMa.containsMouse ? Theme.textPrimary : Theme.iconColor
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
                // Le nombre de sessions qui attendent.
                Rectangle {
                    visible: ClaudeSessions.waiting > 0
                    x: parent.width - width + 3
                    y: -3
                    width: Math.max(14, waitText.implicitWidth + 6)
                    height: 14
                    radius: height / 2
                    color: Theme.accentColor
                    Text {
                        id: waitText
                        anchors.centerIn: parent
                        text: ClaudeSessions.waiting
                        font.family: sidebar.uiFont
                        font.pixelSize: Theme.fontLabel
                        font.weight: Font.Bold
                        color: Theme.bgDeep
                    }
                }
                MouseArea {
                    id: claudeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: Tips.dismiss()
                    onContainsMouseChanged: {
                        if (claudeMa.containsMouse)
                            Tips.enter(claudeBtn, I18n.tr("widget.claude"), "rail");
                        else
                            Tips.leave(claudeBtn);
                    }
                    onClicked: {
                        if (claudeBtn.active) {
                            Widgets.panelOpen = false;
                            return;
                        }
                        ClaudeChat.goHome();
                        Widgets.show("claude");
                    }
                }
            }
        }

        Flickable {
            anchors.top: stripHead.bottom
            anchors.topMargin: 8
            anchors.bottom: parent.bottom
            anchors.bottomMargin: sidebar.edge
            anchors.left: parent.left
            anchors.right: parent.right
            contentHeight: icons.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: icons
                width: parent.width
                spacing: 6

                Repeater {
                    model: sidebar.stripSections

                    Column {
                        id: iconGroup
                        required property var modelData
                        required property int index
                        width: parent.width
                        spacing: 6

                        // Entre deux sections, un court trait.
                        Item {
                            visible: iconGroup.index > 0
                            width: parent.width
                            height: 7
                            Rectangle {
                                x: sidebar.pad + 7
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 1
                                color: Theme.dividerColor
                            }
                        }
                        Repeater {
                            model: iconGroup.modelData.items
                            SessionIcon {}
                        }
                    }
                }
            }
        }
    }

    // Une session dans la bande : les initiales de son projet, un point
    // d'état ; celle qu'on lit, cerclée d'accent ; une épinglée porte une
    // épingle.
    component SessionIcon: Item {
        id: icon
        required property var modelData
        readonly property bool current: icon.modelData.id === sidebar.currentId
        readonly property bool isWaiting: icon.modelData.state === "waiting"
        readonly property bool isBusy: icon.modelData.state === "busy"
        readonly property bool isLive: ["waiting", "busy", "idle"].indexOf(icon.modelData.state) >= 0
        readonly property bool pinned: ClaudeSessions.pins.indexOf(icon.modelData.id) >= 0

        width: sidebar.barW
        height: 30

        Rectangle {
            x: sidebar.pad
            width: 30
            height: 30
            radius: Theme.radiusSmall
            color: icon.current ? Theme.selectedFill : iconMa.containsMouse ? Theme.hoverOverlay : Theme.bgElevated
            border.width: icon.current ? 1.5 : 0
            border.color: Theme.accentColor
            // Allongée (pill), elle s'efface : l'allongement la remplace.
            opacity: sidebar.hoverId === icon.modelData.id && pill.t > 0 ? 0
                   : icon.isLive || icon.current ? 1 : 0.55
            Behavior on color { ColorAnimation { duration: 140 } }

            Text {
                anchors.centerIn: parent
                text: sidebar.label(icon.modelData)
                font.family: sidebar.uiFont
                font.pixelSize: Theme.fontLabel
                font.weight: Font.DemiBold
                color: icon.current ? Theme.accentColor : Theme.textSecondary
            }
            Rectangle {
                x: parent.width - 6
                y: -2
                width: 8
                height: 8
                radius: height / 2
                visible: icon.isLive
                border.width: 1.5
                border.color: Theme.bgDeep
                color: icon.isWaiting ? Theme.accentColor : icon.isBusy ? Theme.colorCyan : Theme.textDim
                SequentialAnimation on opacity {
                    running: icon.isWaiting
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 800; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 800; easing.type: Easing.InOutSine }
                }
            }
            // Épinglée : une épingle dans le coin bas gauche, en face du point.
            PinBadge {
                visible: icon.pinned
            }
        }
        // Survolée, elle s'allonge (pill) ; un clic l'ouvre dans le panneau,
        // le clic droit l'épingle.
        MouseArea {
            id: iconMa
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: {
                if (iconMa.containsMouse)
                    sidebar.hoverIn(icon.modelData, icon);
                else
                    sidebar.hoverOut();
            }
            onClicked: (mouse) => sidebar.activate(icon.modelData, mouse.button)
        }
    }

    // ── L'icône survolée, allongée ───────────────────────────────
    // Survoler une session allonge son icône vers la gauche, par-dessus les
    // fenêtres, à sa hauteur : son titre, son projet et sa branche, son état
    // et depuis quand. Rien d'autre ne bouge ; la souris partie (de l'icône
    // et de l'allongement), elle se rétracte.
    //
    //   ╭ Refonte du globe                         ╮╭───╮
    //   ╰ karenine · main · travaille · 3 min      ╯│KA●│
    readonly property int pillMaxW: 320
    property string hoverId: ""
    property var hoverSnap: null
    property real hoverY: 0
    // La session survolée, à jour (l'état change pendant le survol).
    readonly property var hovered: {
        if (sidebar.hoverId === "")
            return null;
        var all = ClaudeSessions.live.concat(ClaudeSessions.recent);
        return all.find(x => x.id === sidebar.hoverId) || sidebar.hoverSnap;
    }

    function hoverIn(s, item) {
        leaveDelay.stop();
        sidebar.hoverSnap = s;
        sidebar.hoverY = item.mapToItem(sidebar.contentItem, 0, 0).y;
        if (sidebar.hoverId === "")
            enterDelay.restart();
        else
            sidebar.hoverId = s.id;
    }
    function hoverOut() {
        enterDelay.stop();
        leaveDelay.restart();
    }
    function activate(s, button) {
        if (button === Qt.RightButton) {
            ClaudeSessions.togglePin(s);
            return;
        }
        ClaudeSessions.openInPanel(s);
    }
    Timer {
        id: enterDelay
        interval: 120
        onTriggered: if (sidebar.hoverSnap) sidebar.hoverId = sidebar.hoverSnap.id
    }
    Timer {
        id: leaveDelay
        interval: 140
        onTriggered: if (!pillMa.containsMouse) sidebar.hoverId = ""
    }

    // « 2 min », « 3 h », « 21 nov. ».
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
    function stateText(s) {
        switch (s.state) {
        case "waiting": return I18n.tr("claude.state.waiting");
        case "busy": return I18n.tr("claude.state.busy");
        case "idle": return I18n.tr("claude.state.idle");
        default: return I18n.tr("claude.state.ended");
        }
    }

    // L'allongement vit dans sa propre fenêtre, sur la couche Overlay : au-dessus
    // du panneau de droite (couche Top, créé après cette barre), qu'il
    // chevauche quand il est ouvert. Elle ne réserve rien, couvre le bord
    // droit sur toute la hauteur, et ne prend la souris que sur lui.
    PanelWindow { // qmllint disable uncreatable-type
        id: pillWin

        screen: sidebar.screen
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-sessions-over"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        anchors { // qmllint disable unqualified unresolved-type
            top: true
            right: true
            bottom: true
        }
        exclusiveZone: 0
        implicitWidth: sidebar.barW + sidebar.pillMaxW
        color: "transparent"
        visible: pill.t > 0 || (Tips.shown && Tips.zone === "rail") || railTip.visible
        mask: Region { item: pill.visible ? pill : null } // qmllint disable unqualified

        // Le nom de l'onglet survolé.
        BarTip {
            id: railTip
            zone: "rail"
            origin: Qt.point(pillWin.width - sidebar.barW, 0)
        }

        Rectangle {
            id: pill
            readonly property var s: sidebar.hovered || sidebar.hoverSnap || ({})
            readonly property bool on: sidebar.hoverId !== ""
            readonly property bool isWaiting: pill.s.state === "waiting"
            readonly property bool isBusy: pill.s.state === "busy"
            readonly property bool isLive: ["waiting", "busy", "idle"].indexOf(pill.s.state) >= 0
            readonly property bool current: (pill.s.id || "") !== "" && pill.s.id === sidebar.currentId
            readonly property bool pinned: (pill.s.id || "") !== "" && ClaudeSessions.pins.indexOf(pill.s.id) >= 0
            // Ce qu'elle demande ou fait, en plus, si elle tourne.
            readonly property string doing: pill.isWaiting ? (pill.s.ask || "") : pill.isBusy ? (pill.s.activity || "") : ""
            readonly property string meta: [pill.s.project || "", pill.s.branch || "", sidebar.stateText(pill.s),
                                            sidebar.tick >= 0 ? sidebar.ago(pill.s.updated) : ""]
                                           .filter(x => x !== "").join(" · ")
            // La largeur que demande le texte, dans la limite.
            readonly property real wantW: Math.min(sidebar.pillMaxW,
                                                   30 + 12 + 10 + Math.max(titleText.implicitWidth, metaText.implicitWidth))
            property real t: pill.on ? 1 : 0
            Behavior on t { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            // Le bord droit sur celui de l'icône ; il s'allonge vers la gauche.
            x: pillWin.width - sidebar.barW + sidebar.pad + 30 - width
            y: sidebar.hoverY
            width: 30 + (pill.wantW - 30) * pill.t
            height: 30
            visible: pill.t > 0
            radius: Theme.radiusSmall
            color: pill.current ? Theme.selectedFill : Qt.lighter(Theme.bgElevated, Theme.darkMode ? 1.15 : 0.97)
            border.width: pill.current ? 1.5 : 1
            border.color: pill.current ? Theme.accentColor : Qt.alpha(Theme.textPrimary, 0.1)

            // Les infos, à gauche des initiales.
            Column {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                width: pill.width - 30 - 14
                spacing: 0
                opacity: pill.t
                clip: true
                Text {
                    id: titleText
                    width: parent.width
                    text: pill.s.title || pill.s.project || "—"
                    elide: Text.ElideRight
                    font.family: sidebar.uiFont
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }
                Text {
                    id: metaText
                    width: parent.width
                    text: pill.doing !== "" ? pill.meta + " — " + pill.doing : pill.meta
                    elide: Text.ElideRight
                    font.family: sidebar.uiFont
                    font.pixelSize: Theme.fontLabel
                    color: pill.isWaiting ? Theme.accentColor : pill.isBusy ? Theme.colorCyan : Theme.textSecondary
                }
            }

            // Les initiales et le point, à la place de l'icône.
            Text {
                anchors.right: parent.right
                width: 30
                height: 30
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: pill.s.project ? sidebar.label(pill.s) : "?"
                font.family: sidebar.uiFont
                font.pixelSize: Theme.fontLabel
                font.weight: Font.DemiBold
                color: pill.current ? Theme.accentColor : Theme.textSecondary
            }
            // Le point d'état, à la même place que sur l'icône.
            Rectangle {
                x: parent.width - 6
                y: -2
                width: 8
                height: 8
                radius: height / 2
                visible: pill.isLive
                border.width: 1.5
                border.color: Theme.bgDeep
                color: pill.isWaiting ? Theme.accentColor : pill.isBusy ? Theme.colorCyan : Theme.textDim
            }
            // L'épingle, à la même place que sur l'icône.
            PinBadge {
                x: parent.width - 30 + 1
                visible: pill.pinned
            }

            MouseArea {
                id: pillMa
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onContainsMouseChanged: {
                    if (pillMa.containsMouse)
                        leaveDelay.stop();
                    else
                        sidebar.hoverOut();
                }
                onClicked: (mouse) => {
                    if (pill.s.id)
                        sidebar.activate(pill.s, mouse.button);
                }
            }
        }
    }
}
