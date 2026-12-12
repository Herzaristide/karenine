pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../services"

// L'onglet « Réglages » du panneau de droite : un seul fil, par sections
// (SettingsSection), chacune une carte de lignes (SettingsRow).
//
//   APPARENCE    le thème, la couleur d'accent (teintes ou n'importe laquelle)
//   VOIX         le mot d'éveil, la langue parlée
//   ÉCRAN        celui qui porte l'interface
//   LANGUE       celle de l'interface
//   VIDÉO        la webcam (DeviceSettings), s'il y en a une
//   ASSISTANT    le modèle du pilote (AssistantSettings)
//   TAILSCALE    le nœud allumé ou coupé, le compte (services/Tailscale.qml)
//   DISQUES      ceux de cette machine, leur santé SMART (DiskHealth)
//   COMPTE       Google, pour l'agenda (GoogleAccount)
//   RACCOURCIS   tous les raccourcis clavier, à chercher (ShortcutsSettings)
//
// Le son et le Wi-Fi se règlent dans leurs volets de la barre du bas. Tout
// s'applique tout de suite : anna l'enregistre.
//
// Au clavier : ↑ / ↓ passent d'un réglage à l'autre, ← / → choisissent
// (les selects horizontaux, SettingsSelect ; ← éteint et → allume un
// interrupteur), Entrée actionne un bouton.
Item {
    id: root

    // Gardé pour les appelants : l'onglet n'a pas d'en-tête.
    property bool showInternalHeader: false

    // ── Le clavier ────────────────────────────────────────────────
    // ↑ / ↓ (ou Tab) passent d'un réglage à l'autre, sans sortir de
    // l'onglet ; ce qui prend le clavier défile en vue.
    function within(it) {
        for (var p = it; p; p = p.parent)
            if (p === flick.contentItem)
                return true;
        return false;
    }
    function stepFocus(d) {
        var it = Window.activeFocusItem;
        if (!it || !root.within(it)) {
            root.takeKeyboard();
            return;
        }
        var next = it.nextItemInFocusChain(d > 0);
        if (next && next !== it && root.within(next))
            next.forceActiveFocus(d > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason);
    }
    // Le panneau ouvert au clavier (SidePanel.focusView) : le premier réglage.
    function takeKeyboard() {
        var first = flick.contentItem.nextItemInFocusChain(true);
        if (first && root.within(first))
            first.forceActiveFocus(Qt.TabFocusReason);
        else
            root.forceActiveFocus();
    }
    Keys.onPressed: (event) => {
        if (event.modifiers & (Qt.AltModifier | Qt.ControlModifier | Qt.ShiftModifier | Qt.MetaModifier))
            return;
        if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
            root.stepFocus(event.key === Qt.Key_Up ? -1 : 1);
            event.accepted = true;
        }
    }

    readonly property Item keyboardItem: Window.activeFocusItem
    onKeyboardItemChanged: {
        var it = root.keyboardItem;
        var p = it;
        while (p && p !== flick.contentItem)
            p = p.parent;
        if (!p)
            return;
        var y = it.mapToItem(flick.contentItem, 0, 0).y;
        if (y < flick.contentY)
            flick.contentY = Math.max(0, y - 8);
        else if (y + it.height > flick.contentY + flick.height)
            flick.contentY = Math.min(flick.contentHeight - flick.height, y + it.height - flick.height + 8);
    }

    // La couleur d'accent à une teinte donnée : saturation et luminosité ne
    // bougent pas (plancher 0,35, qu'elle reste une couleur).
    function accentAt(h) {
        var c = Theme.accentColor;
        return Qt.hsva(h, Math.max(0.35, c.hsvSaturation), Math.max(0.35, c.hsvValue), 1);
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: col
            width: flick.width - 12
            spacing: 22

            // ── Apparence ────────────────────────────────────────
            SettingsSection {
                Layout.fillWidth: true
                title: I18n.tr("settings.appearance")

                SettingsRow {
                    icon: "theme.svg"
                    title: I18n.tr("setting.theme")
                    steps: true
                    // ← sombre, → clair : l'ordre des options.
                    onStepped: (d) => {
                        if (Theme.darkMode !== (d < 0))
                            Theme.toggleTheme();
                    }
                    Segmented {
                        implicitWidth: 168
                        options: [{ label: I18n.tr("settings.theme.dark"), value: true },
                                  { label: I18n.tr("settings.theme.light"), value: false }]
                        current: Theme.darkMode
                        onPicked: Theme.toggleTheme()
                    }
                }

                SettingsRow {
                    icon: "palette.svg"
                    title: I18n.tr("setting.accent")
                    subtitle: Theme.accentHex.toUpperCase()
                    Text {
                        id: resetBtn
                        anchors.verticalCenter: parent.verticalCenter
                        activeFocusOnTab: true
                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                Theme.resetToDefaults();
                                event.accepted = true;
                            }
                        }
                        FocusRing { gap: 5 }
                        text: I18n.tr("settings.reset")
                        font.family: "Inter"
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: resetMa.containsMouse || resetBtn.activeFocus ? Theme.textPrimary : Theme.textSecondary
                        Behavior on color { ColorAnimation { duration: 160 } }
                        MouseArea {
                            id: resetMa
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Theme.resetToDefaults()
                        }
                    }
                }

                // Les teintes, puis n'importe laquelle de l'arc-en-ciel.
                Item {
                    Layout.fillWidth: true
                    implicitHeight: accentBox.implicitHeight + 18

                    ColumnLayout {
                        id: accentBox
                        x: 12
                        width: parent.width - 24
                        spacing: 14

                        // ← / → : la teinte d'à côté.
                        Item {
                            id: presetRow
                            Layout.fillWidth: true
                            implicitHeight: swatches.implicitHeight
                            activeFocusOnTab: true
                            Keys.onLeftPressed: presetRow.step(-1)
                            Keys.onRightPressed: presetRow.step(1)
                            FocusRing { gap: 6; radius: 19 }
                            function step(d) {
                                var list = Theme.presets;
                                var i = list.findIndex(c => c.toLowerCase() === Theme.accentHex.toLowerCase());
                                var next = i < 0 ? (d > 0 ? 0 : list.length - 1) : Math.max(0, Math.min(list.length - 1, i + d));
                                if (next !== i)
                                    Theme.setAccentColor(list[next]);
                            }

                            Row {
                                id: swatches
                                spacing: 10
                                Repeater {
                                    model: Theme.presets

                                    Rectangle {
                                        id: swatch
                                        required property string modelData
                                        readonly property bool active: Theme.accentHex.toLowerCase() === swatch.modelData.toLowerCase()
                                        width: 26
                                        height: 26
                                        radius: 13
                                        color: swatch.modelData
                                        scale: swatchMa.pressed ? 0.88 : swatchMa.containsMouse ? 1.08 : 1
                                        Behavior on scale { SpringAnimation { spring: 5; damping: 0.35; epsilon: 0.002 } }

                                        // L'anneau autour de la teinte choisie.
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: parent.width + 8
                                            height: parent.height + 8
                                            radius: width / 2
                                            color: "transparent"
                                            border.width: 2
                                            border.color: swatch.modelData
                                            opacity: swatch.active ? 1 : 0
                                            scale: swatch.active ? 1 : 0.7
                                            Behavior on opacity { NumberAnimation { duration: 180 } }
                                            Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2 } }
                                        }
                                        MouseArea {
                                            id: swatchMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Theme.setAccentColor(swatch.modelData)
                                        }
                                    }
                                }
                            }
                        }

                        // N'importe quelle teinte : elle ne part à anna qu'au
                        // lâcher, chaque changement d'accent rechargeant Hyprland.
                        // Au clavier, ← / → la déplacent d'un 36ᵉ de tour ; elle
                        // part à anna une fois les touches lâchées.
                        Item {
                            id: hues
                            Layout.fillWidth: true
                            implicitHeight: 18
                            activeFocusOnTab: true
                            Keys.onLeftPressed: hues.nudge(-1)
                            Keys.onRightPressed: hues.nudge(1)
                            function nudge(d) {
                                hues.dragValue = Math.max(0, Math.min(0.999, hues.shown + d / 36));
                                hueCommit.restart();
                            }
                            Timer {
                                id: hueCommit
                                interval: 600
                                onTriggered: {
                                    Theme.setAccentColor(root.accentAt(hues.dragValue).toString());
                                    hues.dragValue = -1;
                                }
                            }
                            FocusRing { gap: 6; radius: 12 }
                            property real dragValue: -1
                            readonly property real hue: Theme.accentColor.hsvHue < 0 ? 0 : Theme.accentColor.hsvHue
                            readonly property real shown: hues.dragValue >= 0 ? hues.dragValue : hues.hue

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: 6
                                radius: 3
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0 / 6; color: root.accentAt(0 / 6) }
                                    GradientStop { position: 1 / 6; color: root.accentAt(1 / 6) }
                                    GradientStop { position: 2 / 6; color: root.accentAt(2 / 6) }
                                    GradientStop { position: 3 / 6; color: root.accentAt(3 / 6) }
                                    GradientStop { position: 4 / 6; color: root.accentAt(4 / 6) }
                                    GradientStop { position: 5 / 6; color: root.accentAt(5 / 6) }
                                    GradientStop { position: 6 / 6; color: root.accentAt(0.999) }
                                }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: hues.shown * (hues.width - width)
                                width: 16
                                height: 16
                                radius: 8
                                color: root.accentAt(hues.shown)
                                border.width: 3
                                border.color: Theme.bgDeep
                                scale: hueMa.pressed ? 1.2 : 1
                                Behavior on scale { SpringAnimation { spring: 5; damping: 0.35; epsilon: 0.002 } }
                            }
                            MouseArea {
                                id: hueMa
                                anchors.fill: parent
                                anchors.topMargin: -8
                                anchors.bottomMargin: -8
                                preventStealing: true
                                cursorShape: Qt.PointingHandCursor
                                function follow(mx) {
                                    hues.dragValue = Math.max(0, Math.min(0.999, (mx - 8) / Math.max(1, hues.width - 16)));
                                }
                                onPressed: (mouse) => follow(mouse.x)
                                onPositionChanged: (mouse) => follow(mouse.x)
                                onReleased: {
                                    Theme.setAccentColor(root.accentAt(hues.dragValue).toString());
                                    hues.dragValue = -1;
                                }
                            }
                        }
                    }
                }
            }

            // ── Voix ─────────────────────────────────────────────
            // Le mot d'éveil (anna/src/claude/wake.rs), et la langue des
            // réponses du pilote, à part de celle de l'interface.
            SettingsSection {
                Layout.fillWidth: true
                title: I18n.tr("settings.voice")

                SettingsRow {
                    icon: "mic.svg"
                    title: I18n.tr("settings.voice.wake", { word: Pilot.voiceWakeWord })
                    // Si le micro ou les modèles manquent, anna l'éteint et
                    // dit pourquoi.
                    subtitle: !Pilot.voiceWake && Pilot.voiceError ? Pilot.voiceError
                            : Pilot.voiceWake ? I18n.tr("settings.voice.listening") : I18n.tr("common.off")
                    clickable: true
                    onClicked: Pilot.voiceWakeToggle()
                    steps: true
                    onStepped: (d) => {
                        if (Pilot.voiceWake !== (d > 0))
                            Pilot.voiceWakeToggle();
                    }
                    SettingsSwitch {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: Pilot.voiceWake
                        onToggled: Pilot.voiceWakeToggle()
                    }
                }

                SettingsSelect {
                    icon: "chat.svg"
                    title: I18n.tr("settings.voice.language")
                    options: I18n.voiceChoices.map(c => ({ label: c.name, value: c.code }))
                    current: I18n.voice
                    onPicked: (v) => I18n.setVoice(v)
                }
            }

            // ── Écran ────────────────────────────────────────────
            // « Auto » en tête : la valeur de la config Nix, puis le premier
            // écran branché si elle ne correspond à rien. Le point : celui
            // qui porte l'interface en ce moment.
            SettingsSection {
                Layout.fillWidth: true
                title: I18n.tr("settings.screen")

                // Le sous-titre : celui qui porte l'interface en ce moment.
                SettingsSelect {
                    icon: "monitor.svg"
                    title: I18n.tr("settings.screen")
                    subtitle: Display.preferred === ""
                              ? I18n.tr("settings.screen.default", { name: Display.defaultName || "—" })
                              : Display.primary ? "● " + Display.primary.name + "  ·  " + Display.primary.width + "×" + Display.primary.height : ""
                    options: [{ label: I18n.tr("settings.screen.auto"), value: "" }]
                             .concat(Quickshell.screens.map(s => ({ label: s.model || s.name, value: Display.screenKey(s) })))
                    current: Display.preferred
                    onPicked: (v) => Display.setPreferred(v)
                }
            }

            // ── Langue ───────────────────────────────────────────
            // Une ligne par fichier de i18n/ : une langue ajoutée là apparaît
            // ici d'elle-même.
            SettingsSection {
                Layout.fillWidth: true
                title: I18n.tr("settings.language")

                SettingsSelect {
                    icon: "globe.svg"
                    title: I18n.tr("settings.language")
                    options: I18n.available.map(l => ({ label: l.name, value: l.code }))
                    current: I18n.lang
                    onPicked: (v) => I18n.setLang(v)
                }
            }

            // ── Vidéo ────────────────────────────────────────────
            DeviceSettings {
                Layout.fillWidth: true
            }

            // ── Assistant ────────────────────────────────────────
            SettingsSection {
                Layout.fillWidth: true
                title: I18n.tr("settings.assistant")

                Item {
                    Layout.fillWidth: true
                    implicitHeight: assistant.implicitHeight + 24
                    AssistantSettings {
                        id: assistant
                        x: 12
                        y: 12
                        width: parent.width - 24
                    }
                }
            }

            // ── Tailscale ────────────────────────────────────────
            // Le nœud de cette machine (services/Tailscale.qml) : allumé ou
            // coupé, et le compte qui l'a autorisé. Se connecter ouvre la page
            // d'autorisation de Tailscale dans le navigateur.
            SettingsSection {
                id: tsSection
                Layout.fillWidth: true
                title: "Tailscale"

                readonly property bool watching: root.visible
                onWatchingChanged: Tailscale.watchers += tsSection.watching ? 1 : -1
                Component.onCompleted: if (tsSection.watching) Tailscale.watchers++
                Component.onDestruction: if (tsSection.watching) Tailscale.watchers--

                SettingsRow {
                    icon: "lock.svg"
                    title: I18n.tr("tailscale.vpn")
                    subtitle: !Tailscale.known ? I18n.tr("common.loading")
                            : Tailscale.missing ? I18n.tr("tailscale.missing")
                            : Tailscale.stateText
                    clickable: Tailscale.loggedIn && Tailscale.busy === ""
                    onClicked: Tailscale.toggle()
                    steps: Tailscale.loggedIn
                    onStepped: (d) => {
                        var on = Tailscale.running || Tailscale.backend === "Starting";
                        if (Tailscale.busy === "" && on !== (d > 0))
                            Tailscale.toggle();
                    }
                    SettingsSwitch {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: Tailscale.loggedIn
                        checked: Tailscale.running || Tailscale.backend === "Starting"
                        onToggled: if (Tailscale.busy === "") Tailscale.toggle()
                    }
                }

                SettingsRow {
                    visible: Tailscale.known && !Tailscale.missing
                    icon: "globe.svg"
                    title: Tailscale.loggedIn && Tailscale.login !== "" ? Tailscale.login
                         : Tailscale.pendingLogin ? I18n.tr("tailscale.pending")
                         : I18n.tr("tailscale.loggedOut")
                    subtitle: Tailscale.loggedIn
                              ? [Tailscale.tailnet,
                                 Tailscale.running ? I18n.trn("tailscale.peers", Tailscale.peersOnline) : ""]
                                .filter(s => s !== "").join("  ·  ")
                              : I18n.tr("tailscale.connectHint")

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        GlassButton {
                            visible: !Tailscale.loggedIn && !Tailscale.pendingLogin
                            accent: true
                            fontSize: 11
                            text: I18n.tr("tailscale.connect")
                            onClicked: Tailscale.connect()
                        }
                        GlassButton {
                            visible: Tailscale.pendingLogin && Tailscale.authUrl !== ""
                            fontSize: 11
                            text: I18n.tr("google.reopen")
                            onClicked: Tailscale.reopen()
                        }
                        GlassButton {
                            visible: Tailscale.pendingLogin
                            fontSize: 11
                            text: I18n.tr("common.cancel")
                            onClicked: Tailscale.cancelLogin()
                        }
                        GlassButton {
                            visible: Tailscale.loggedIn && !Tailscale.pendingLogin
                            danger: true
                            fontSize: 11
                            enabled: Tailscale.busy === ""
                            text: I18n.tr("google.disconnect")
                            onClicked: Tailscale.disconnect()
                        }
                    }
                }

                // L'erreur du CLI ; sans droits sur le démon, la commande qui
                // les donne (sélectionnable, pour la copier).
                Item {
                    Layout.fillWidth: true
                    visible: Tailscale.error !== ""
                    implicitHeight: tsError.implicitHeight + 16
                    TextEdit {
                        id: tsError
                        x: 12
                        y: 8
                        width: parent.width - 24
                        readOnly: true
                        selectByMouse: true
                        text: Tailscale.denied ? I18n.tr("tailscale.denied", { cmd: Tailscale.operatorCommand }) : Tailscale.error
                        font.family: "Inter"
                        font.pixelSize: 11
                        color: Theme.colorDanger
                        wrapMode: Text.Wrap
                    }
                }
            }

            // ── Disques ──────────────────────────────────────────
            // Ceux de cette machine et leur santé SMART (DiskHealth).
            DiskHealth {
                Layout.fillWidth: true
            }

            // ── Compte ───────────────────────────────────────────
            // Google : l'onglet Agenda y lit les agendas et les tâches.
            SettingsSection {
                Layout.fillWidth: true
                title: I18n.tr("settings.account")

                Item {
                    Layout.fillWidth: true
                    implicitHeight: account.implicitHeight + 24
                    GoogleAccount {
                        id: account
                        x: 12
                        y: 12
                        width: parent.width - 24
                    }
                }
            }

            // ── Raccourcis ───────────────────────────────────────
            // Ceux de karenine et du bureau (services/Shortcuts.qml).
            ShortcutsSettings {
                Layout.fillWidth: true
            }
        }
    }
}
