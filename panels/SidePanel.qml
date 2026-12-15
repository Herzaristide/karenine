pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "../services"
import "../widgets"

// Le panneau de droite : la surface qui s'élargit sur le bord droit, de la
// même encre, au-dessus de la barre du bas, à gauche de la barre des
// sessions. Les boutons des onglets, en haut de la barre des sessions
// (SessionBar), le montrent sur un onglet ou le cachent (Widgets.panelOpen,
// Widgets.panelTab) ; il n'a plus de barre d'onglets à lui. Ouvert, il prend
// sa place aux fenêtres (exclusiveZone), qui se poussent.
//
//   ╭────────────────────────╮ ┃ ✦ ┃   les onglets, dans la barre des sessions
//   │                        │ ┃ ♫ ┃
//   │   la vue de l'onglet    │ ┃ ▭ ┃
//   │                        │ ┃ ▣ ┃
//   ┃ ← le bord gauche se tire pour l'élargir (Widgets.panelWidth)
//
// Une vue n'existe que tant qu'elle est affichée (Loader) : cachée, son
// widget ne fait plus tourner ses processus (sondes, lecteur, micro).
//
// Le mouvement : l'effet « génie » de macOS, vers la droite. Le panneau
// sort du bouton de son onglet, comme une fenêtre d'un Dock vertical :
// d'abord un filet qui sort de l'entonnoir posé sur le bouton, puis l'image
// s'élargit et son haut et son bas se redressent jusqu'au panneau entier.
// À la fermeture, il s'y engouffre, plus vite. Pendant le mouvement, c'est
// une image du panneau ouvert (ShaderEffectSource), déformée sur une grille
// par shaders/genie-side.vert ; une fois ouvert, le vrai panneau, net et
// vivant. Les fenêtres se poussent dès l'ouverture ; à la fermeture, elles
// ne reprennent la place qu'à la fin, quand le génie est presque rentré
// (`releaseAt`).
//
// La fenêtre du panneau reste là, vide et transparente, ne prenant pas la
// souris : rien n'est créé au moment d'ouvrir, et Hyprland n'y ajoute pas
// sa propre animation. Elle déborde de `lipR` à gauche du panneau, pour le
// coin creusé qui le raccorde à la barre.
//
// D'un onglet à l'autre, les vues se relaient : l'ancienne s'efface en
// glissant vers le haut ou le bas, la nouvelle arrive de l'autre côté selon
// l'ordre des onglets (empilés dans la barre des sessions), d'un léger zoom
// et d'un ressort à peine marqué.
PanelWindow { // qmllint disable uncreatable-type
    id: panel

    readonly property int minW: 340
    // Par défaut, 30 % de la largeur de l'écran ; on peut le tirer jusqu'à
    // la moitié (860 px au moins, sur un petit écran).
    readonly property int screenW: panel.screen ? panel.screen.width : 1920
    readonly property int defaultW: Math.round(panel.screenW * 0.3)
    readonly property int maxW: Math.max(860, Math.round(panel.screenW * 0.5))
    // Le même écart que celui des fenêtres au bord de l'écran (gaps_out
    // d'Hyprland) : le haut du panneau tombe sur le haut des fenêtres.
    readonly property int edge: 18
    // Le retrait du contenu sur le bord gauche (la poignée qui élargit le
    // panneau s'y tient) : laissé hors de la zone réservée, pour que l'écart
    // entre une fenêtre et le panneau soit le gaps_out d'Hyprland (18),
    // comme entre deux fenêtres.
    readonly property int inset: 6

    // La fenêtre de la barre existe (shell.qml) : le panneau n'est créé
    // qu'après elle, et se recrée après elle si elle est recréée.
    property bool barReady: true
    // Le bouton de l'onglet ouvert, dans la barre des sessions à droite :
    // son haut et son bas (SessionBar.tabTop), où le génie aboutit.
    property real buttonTop: 18
    property real buttonBottom: 48

    // La largeur du panneau, et le débord à gauche pour le coin creusé.
    readonly property int panelW: Math.max(panel.minW, Math.min(panel.maxW,
                                       Widgets.panelWidth > 0 ? Widgets.panelWidth : panel.defaultW))
    readonly property int lipR: Theme.radius

    // Le bord gauche qu'on tire : la largeur suit le pointeur (`dragW`),
    // mais ni la fenêtre ni la zone réservée ne bougent avant qu'on lâche.
    // Redimensionner la surface à chaque mouvement la faisait courir après
    // le pointeur (ses coordonnées glissent avec elle), et Hyprland
    // rejouait l'animation de toutes les fenêtres à chaque pixel.
    property bool resizing: false
    property int dragW: panel.panelW
    readonly property int shownW: panel.resizing ? panel.dragW : panel.panelW

    // Le génie. À l'ouverture, il jaillit (le début n'est qu'un filet
    // au-dessus du bouton : il ne doit pas s'y attarder) puis se pose en
    // douceur ; à la fermeture, il part aussitôt, plus vite encore, et
    // ralentit à peine en entrant dans le bouton.
    readonly property int openMs: 420
    readonly property int closeMs: 280

    // 0 : rentré dans le bouton ; 1 : ouvert.
    property real reveal: 0
    // Ouvert, ou en train de rentrer : les vues sont chargées.
    readonly property bool live: Widgets.panelOpen || panel.reveal > 0
    // Tout à fait ouvert : le vrai panneau, plus son image.
    readonly property bool settled: panel.reveal >= 1
    visible: panel.barReady
    // Seul le panneau ouvert prend la souris ; en mouvement ou rentré, rien.
    mask: Region { item: panel.settled ? panelArea : null } // qmllint disable unqualified

    Connections {
        target: Widgets
        function onPanelOpenChanged() {
            if (Widgets.panelOpen) {
                hideAnim.stop();
                showAnim.restart();
            } else {
                showAnim.stop();
                hideAnim.restart();
            }
        }
    }
    Component.onCompleted: if (Widgets.panelOpen) showAnim.restart()
    NumberAnimation {
        id: showAnim
        target: panel
        property: "reveal"
        to: 1
        duration: panel.openMs
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: hideAnim
        target: panel
        property: "reveal"
        to: 0
        duration: panel.closeMs
        easing.type: Easing.OutCubic
    }
    // Sur la couche Top, comme la barre : la barre, créée avant, garde
    // toute la largeur et le panneau se pose au-dessus d'elle. Les volets
    // de la barre, sur la couche Overlay, passent par-dessus.
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-panel"
    // Ouvert par un raccourci (Widgets.panelKeyboard) : il prend le clavier
    // tout de suite (Exclusive). Sinon, comme avant, au premier clic
    // (OnDemand). Le clavier rendu, un instant à personne : Hyprland le
    // redonne à la fenêtre d'avant (cf. Bar.dropFocus). Pas pendant un
    // glisser depuis l'explorateur (cf. Bar).
    WlrLayershell.keyboardFocus: panel.dropKeyboard ? WlrKeyboardFocus.None
                                 : panel.keyboard && !DragState.active
                                 ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand

    // ── Le clavier ───────────────────────────────────────────────
    readonly property bool keyboard: Widgets.panelKeyboard && Widgets.panelOpen

    property bool dropKeyboard: false
    Timer {
        id: dropTimer
        interval: 120
        onTriggered: panel.dropKeyboard = false
    }
    onKeyboardChanged: {
        if (panel.keyboard) {
            dropTimer.stop();
            panel.dropKeyboard = false;
            Qt.callLater(panel.focusView);
        } else {
            panel.dropKeyboard = true;
            dropTimer.restart();
        }
    }

    // La vue de devant prend le clavier : son élément principal si elle en
    // a un (`takeKeyboard()` : la grille de l'Explorer, le champ de Claude),
    // sinon elle-même — Tab mène alors à ses contrôles.
    function focusView() {
        if (!panel.keyboard)
            return;
        var pane = stage.frontA ? paneA : paneB;
        var item = pane.item as Item;
        if (!item || pane.status !== Loader.Ready)
            return; // ViewPane.arrive() rappelle, une fois chargée.
        // La vue sait où mettre le clavier (son champ, sa grille…).
        if (typeof item.takeKeyboard === "function") // qmllint disable missing-property
            item.takeKeyboard(); // qmllint disable missing-property
        else
            item.forceActiveFocus();
    }

    // Le panneau rend le clavier (il reste ouvert) : un autre bureau, un
    // autre écran, une fenêtre qui s'ouvre…
    function releaseKeyboard() {
        Widgets.panelKeyboard = false;
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (!panel.keyboard)
                return;
            switch (event.name) {
            case "workspacev2":
            case "focusedmonv2":
            case "activespecialv2":
            case "openwindow":
                panel.releaseKeyboard();
            }
        }
    }
    // … ou la souris qui s'en va : suivie tant qu'il tient le clavier (une
    // surface ne voit le pointeur que sur elle). Elle bouge de plus de 10 px
    // hors du panneau : on se sert d'autre chose (cf. Bar.cursorAt).
    property point cursorOrigin: Qt.point(0, 0)
    property bool cursorKnown: false
    Timer {
        interval: 80
        repeat: true
        triggeredOnStart: true
        running: panel.keyboard
        onRunningChanged: panel.cursorKnown = false
        onTriggered: if (!cursorProc.running) cursorProc.running = true
    }
    Process {
        id: cursorProc
        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector { id: cursorOut }
        onRunningChanged: if (!running) panel.cursorAt(cursorOut.text)
    }
    function cursorAt(text) {
        if (!panel.keyboard)
            return;
        var m = /(-?\d+)\s*,\s*(-?\d+)/.exec(text);
        if (!m)
            return;
        var p = Qt.point(Number(m[1]), Number(m[2]));
        if (!panel.cursorKnown || panelHover.hovered) {
            panel.cursorOrigin = p;
            panel.cursorKnown = true;
            return;
        }
        if (Math.abs(p.x - panel.cursorOrigin.x) + Math.abs(p.y - panel.cursorOrigin.y) > 10)
            panel.releaseKeyboard();
    }

    // Alt+↑ / Alt+↓ : la place d'au-dessus, d'en dessous, dans l'ordre de
    // la barre de droite (SessionBar) — les onglets, puis l'accueil Claude
    // (✦, sans session), puis chaque session —, en boucle. Le panneau doit
    // avoir le clavier ; celui d'arrivée le prend (focusView).
    function stepPlace(d) {
        var tabs = Widgets.tabOrder.filter(t => t !== "claude");
        var list = ClaudeSessions.ordered;
        var n = tabs.length + 1 + list.length;
        var here = tabs.length;
        if (Widgets.panelTab !== "claude")
            here = Math.max(0, tabs.indexOf(Widgets.panelTab));
        else if (ClaudeChat.open && !ClaudeChat.isNew)
            here = tabs.length + 1 + list.findIndex(s => s.id === ClaudeChat.sessionId);
        var next = (here + d + n) % n;
        if (next < tabs.length) {
            Widgets.show(tabs[next]);
        } else if (next === tabs.length) {
            ClaudeChat.goHome();
            Widgets.show("claude");
        } else {
            var s = list[next - tabs.length - 1];
            if (s.id === ClaudeChat.sessionId && ClaudeChat.agent !== "")
                ClaudeChat.close();  // d'un sous-agent, à sa session
            ClaudeSessions.openInPanel(s);
        }
    }
    Shortcut {
        sequences: ["Alt+Up"]
        enabled: Widgets.panelOpen
        onActivated: panel.stepPlace(-1)
    }
    Shortcut {
        sequences: ["Alt+Down"]
        enabled: Widgets.panelOpen
        onActivated: panel.stepPlace(1)
    }

    // Ctrl+Tab, Ctrl+Maj+Tab : l'onglet suivant, le précédent. Le panneau
    // doit avoir le clavier (un raccourci, ou un clic dedans).
    Shortcut {
        sequences: ["Ctrl+Tab"]
        enabled: Widgets.panelOpen
        onActivated: Widgets.stepTab(1)
    }
    Shortcut {
        sequences: ["Ctrl+Shift+Tab"]
        enabled: Widgets.panelOpen
        onActivated: Widgets.stepTab(-1)
        onActivatedAmbiguously: Widgets.stepTab(-1)
    }

    anchors { // qmllint disable unqualified unresolved-type
        top: true
        right: true
        bottom: true
    }
    // Toujours la largeur permise : la surface n'est jamais redimensionnée
    // (Hyprland la replace de façon asynchrone, et le panneau sautait). Le
    // panneau se tient contre le bord droit ; à sa gauche, rien de dessiné
    // et rien qui prenne la souris (mask).
    implicitWidth: panel.maxW + panel.lipR
    // Les fenêtres se poussent dès l'ouverture, et reviennent à la fin de la
    // fermeture.
    // À l'ouverture, aussitôt ; à la fermeture, la place reste réservée
    // jusqu'à ce que le génie soit presque rentré (Hyprland rend la place
    // aux fenêtres plus vite que le génie ne se referme : sans cela, elles
    // filent dessous avant qu'il ait disparu).
    readonly property real releaseAt: 0.1
    exclusiveZone: Widgets.panelOpen || panel.reveal > panel.releaseAt ? panel.panelW - panel.inset : 0
    color: "transparent"

    // Le rang d'un onglet ; un inconnu, après eux.
    function tabIndex(key) {
        for (var i = 0; i < panel.tabs.length; i++)
            if (panel.tabs[i].key === key)
                return i;
        return panel.tabs.length;
    }

    // L'ordre des onglets, celui de leurs boutons (SessionBar.tabs) : il
    // donne le sens dans lequel les vues se relaient.
    readonly property var tabs: [
        { key: "music" }, { key: "files" }, { key: "system" }, { key: "agenda" }, { key: "health" },
        { key: "settings" },
        { key: "claude" }
    ]

    // ── Le panneau tel qu'ouvert ─────────────────────────────────
    // La surface (celle des volets, raccordée à la barre par son coin
    // creusé ; celui de droite sort de l'écran) et son contenu. Pendant le
    // génie, il ne se montre que par son image.
    Item {
        id: sheet
        anchors.fill: parent
        visible: panel.live

        Lip {
            x: parent.width - panel.shownW
            width: panel.shownW
            height: parent.height
        }

        Item {
            id: panelArea
            x: parent.width - panel.shownW
            width: panel.shownW
            height: parent.height

            HoverHandler { id: panelHover }

            Item {
                id: body
                anchors.fill: parent
                // Échap que la vue n'a pas pris (rien de sélectionné, pas de
                // champ à vider) : ouvert au clavier, le panneau se referme.
                Keys.onEscapePressed: (event) => {
                    event.accepted = panel.keyboard;
                    if (panel.keyboard)
                        Widgets.panelOpen = false;
                }
                anchors.topMargin: panel.edge
                anchors.rightMargin: panel.edge
                anchors.leftMargin: panel.inset
                // Le bas du contenu tombe sur le bas des fenêtres : le panneau
                // s'arrête au bord de la zone réservée par la barre, les fenêtres
                // gaps_out (18) au-dessus.
                anchors.bottomMargin: panel.edge

                // ── La vue ───────────────────────────────────────────────
                // Deux emplacements qui alternent : celui qui reçoit le nouvel
                // onglet le charge, puis l'amène ; l'autre s'en va et se décharge.
                Item {
                    id: stage
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom

                    property bool frontA: true

                    Connections {
                        target: Widgets
                        function onPanelTabChanged() {
                            var incoming = stage.frontA ? paneB : paneA;
                            var outgoing = stage.frontA ? paneA : paneB;
                            // Vers la droite des onglets : la nouvelle vue vient de
                            // droite, l'ancienne part à gauche ; et inversement.
                            var dir = panel.tabIndex(Widgets.panelTab) >= panel.tabIndex(outgoing.key) ? 1 : -1;
                            outgoing.leave(-dir);
                            incoming.enter(Widgets.panelTab, dir);
                            stage.frontA = !stage.frontA;
                            // Au clavier, la nouvelle vue le prend (une fois chargée).
                            Qt.callLater(panel.focusView);
                        }
                    }

                    ViewPane { id: paneA; front: stage.frontA }
                    ViewPane { id: paneB; front: !stage.frontA }
                    Component.onCompleted: paneA.key = Widgets.panelTab
                }

                // Une vue : chargée tant qu'elle est devant ou qu'elle s'efface.
                // `t` va de 0 (absente, décalée vers `side`) à 1 (à sa place).
                component ViewPane: Loader {
                    id: pane
                    property string key: ""
                    property bool front: false
                    property real t: 0
                    property int side: 1

                    anchors.fill: parent
                    asynchronous: true
                    active: panel.live && pane.key !== "" && (pane.front || pane.t > 0)
                    sourceComponent: ({
                        "music": musicView, "files": filesView, "system": systemView,
                        "agenda": agendaView, "health": healthView, "claude": claudeView,
                        "settings": settingsView
                    })[pane.key] || musicView

                    // Les onglets sont empilés dans la barre des sessions : la vue
                    // arrive d'en bas (onglet plus bas) ou d'en haut, en se
                    // posant d'un léger zoom ; l'autre part à l'opposé.
                    opacity: Math.min(1, pane.t)
                    transform: [
                        Translate { y: (1 - pane.t) * pane.side * 44 },
                        Scale {
                            origin.x: pane.width / 2
                            origin.y: pane.height / 2
                            xScale: 0.955 + 0.045 * pane.t
                            yScale: 0.955 + 0.045 * pane.t
                        }
                    ]
                    // La vue qui part ne prend plus la souris.
                    enabled: pane.front

                    function enter(key, dir) {
                        outAnim.stop();
                        pane.side = dir;
                        pane.t = 0;
                        pane.key = key;
                        pane.arrive();
                    }
                    function leave(dir) {
                        inAnim.stop();
                        pane.side = dir;
                        outAnim.restart();
                    }
                    // Elle n'arrive qu'une fois chargée : pas de vide qui glisse.
                    function arrive() {
                        if (pane.front && pane.status === Loader.Ready)
                            Qt.callLater(panel.focusView);
                        if (pane.front && pane.status === Loader.Ready && pane.t < 1 && !inAnim.running)
                            inAnim.restart();
                    }
                    onStatusChanged: pane.arrive()
                    onFrontChanged: pane.arrive()
                    Component.onCompleted: pane.arrive()

                    SequentialAnimation {
                        id: inAnim
                        // Le temps que l'ancienne commence à partir.
                        PauseAnimation { duration: 60 }
                        // Un ressort à peine marqué : elle dépasse un rien et se pose.
                        NumberAnimation {
                            target: pane; property: "t"; to: 1; duration: 520
                            easing.type: Easing.OutBack; easing.overshoot: 0.7
                        }
                    }
                    NumberAnimation {
                        id: outAnim
                        target: pane
                        property: "t"
                        to: 0
                        duration: 180
                        easing.type: Easing.InQuad
                    }
                }

                Component { id: musicView; MusicView {} }
                // Ouvrir un fichier ne referme pas le panneau : il reste là.
                Component { id: filesView; FileExplorer {} }
                // Les machines du tailnet, leurs cartes et leurs disques.
                Component { id: systemView; FleetView {} }
                // Un onglet, où mène aussi la palette de la barre (« Tous les
                // réglages »).
                Component { id: settingsView; Settings { showInternalHeader: false } }
                Component { id: agendaView; CalendarWidget {} }
                // La montre Garmin (services/Garmin.qml).
                Component { id: healthView; HealthView {} }
                Component { id: claudeView; ClaudeView {} }
            }

        }
    }

    // ── Le génie ─────────────────────────────────────────────────
    // L'image du panneau ouvert, sur une grille fine en largeur (le haut et
    // le bas s'incurvent) : shaders/genie-side.vert la tire vers le bouton.
    // Seulement sur le panneau et son coin creusé, pas sur le vide à gauche.
    ShaderEffect {
        id: genie
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: panel.panelW + panel.lipR
        visible: panel.reveal > 0 && !panel.settled

        property real t: 1 - panel.reveal
        property real itemW: genie.width
        property real itemH: genie.height
        property real buttonT: panel.buttonTop
        property real buttonB: panel.buttonBottom
        property var source: ShaderEffectSource {
            sourceItem: sheet
            sourceRect: Qt.rect(sheet.width - genie.width, 0, genie.width, sheet.height)
            hideSource: genie.visible
            live: true
        }

        mesh: GridMesh { resolution: Qt.size(64, 8) }
        vertexShader: Qt.resolvedUrl("../shaders/genie-side.vert.qsb")
        fragmentShader: Qt.resolvedUrl("../shaders/genie.frag.qsb")
    }

    // ── Le bord gauche, qui se tire ──────────────────────────────
    // Rien ne le montre : le curseur change au survol. La fenêtre garde son
    // bord droit collé à l'écran ; tirer vers la gauche l'élargit.
    MouseArea {
        id: grip
        x: panelArea.x
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 8
        enabled: panel.settled
        hoverEnabled: true
        cursorShape: Qt.SizeHorCursor
        preventStealing: true

        // Où, dans la poignée, on l'a prise : le bord garde cet écart au
        // pointeur. Tout se compte depuis le bord droit de la fenêtre, collé
        // à l'écran, qui ne bouge pas.
        property real grab: 0
        function edgeAt(mouse) {
            return grip.mapToItem(null, mouse.x, 0).x;
        }
        onPressed: (mouse) => {
            grip.grab = grip.edgeAt(mouse) - panelArea.x;
            panel.dragW = panel.panelW;
            panel.resizing = true;
        }
        onPositionChanged: (mouse) => {
            if (!panel.resizing)
                return;
            var w = panel.width - (grip.edgeAt(mouse) - grip.grab);
            panel.dragW = Math.round(Math.max(panel.minW, Math.min(panel.maxW, w)));
        }
        function commit() {
            if (!panel.resizing)
                return;
            Widgets.panelWidth = panel.dragW;
            panel.resizing = false;
        }
        onReleased: grip.commit()
        onCanceled: grip.commit()
    }
}
