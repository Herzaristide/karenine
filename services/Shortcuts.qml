pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Tous les raccourcis clavier, pour les réglages (widgets/ShortcutsSettings.qml) :
// ceux de karenine elle-même (`builtin`, traduits), puis ceux du reste du
// bureau, que la configuration du système décrit dans
// ~/.config/karenine/shortcuts.json (facultatif ; la config NixOS l'écrit
// depuis home/modules/shortcuts.nix) :
//
//   { "groups": [
//       { "title": "Bureau (Hyprland)",
//         "items": [ { "keys": [["super", "enter"]], "desc": "Ouvrir kitty", "where": "" } ] } ] }
//
// `keys` : les combinaisons qui font la même chose (« ou »), chacune une
// liste de touches. Chaque touche est un nom connu (`labels` : ctrl, shift,
// enter, left, volUp…, traduit) ou le texte de la touche elle-même (« A »,
// « & », « F1 ») ; « then » sépare les temps d'une suite (ctrl+shift+p
// puis n : ["ctrl","shift","P","then","N"]). `where` : le contexte,
// facultatif (Zed : « Editor », « Terminal »…).
Singleton {
    id: shortcuts

    // Les noms de touches, dans la langue de l'interface.
    readonly property var labels: ({
        ctrl: I18n.tr("key.ctrl"), shift: I18n.tr("key.shift"), alt: "Alt", super: "Super",
        enter: I18n.tr("key.enter"), esc: I18n.tr("key.esc"), tab: "Tab", space: I18n.tr("key.space"),
        backspace: "⌫", del: I18n.tr("key.del"), home: I18n.tr("key.home"), end: I18n.tr("key.end"),
        pgup: I18n.tr("key.pgup"), pgdn: I18n.tr("key.pgdn"), menu: "Menu",
        up: "↑", down: "↓", left: "←", right: "→",
        print: I18n.tr("key.print"), mouseLeft: I18n.tr("key.mouseLeft"), mouseRight: I18n.tr("key.mouseRight"),
        volUp: I18n.tr("key.volUp"), volDown: I18n.tr("key.volDown"), mute: I18n.tr("key.mute"),
        micMute: I18n.tr("key.micMute"), play: I18n.tr("key.play"), next: I18n.tr("key.next"),
        prev: I18n.tr("key.prev"), then: I18n.tr("key.then"), brightUp: I18n.tr("key.brightUp"), brightDown: I18n.tr("key.brightDown")
    })
    function label(key) {
        var l = shortcuts.labels[key];
        return l !== undefined ? l : key;
    }

    // Un raccourci de karenine : ses touches, ce qu'il fait.
    function k(keys, desc) {
        return { keys: keys, desc: desc, where: "" };
    }

    // Ceux de karenine, par endroit.
    readonly property var builtin: [
        { title: I18n.tr("shortcuts.group.bar"), items: [
            shortcuts.k([["up"]], I18n.tr("shortcuts.bar.up")),
            shortcuts.k([["down"]], I18n.tr("shortcuts.bar.down")),
            shortcuts.k([["left"], ["right"]], I18n.tr("shortcuts.bar.adjust")),
            shortcuts.k([["tab"], ["shift", "tab"]], I18n.tr("shortcuts.bar.tools")),
            shortcuts.k([["enter"]], I18n.tr("shortcuts.bar.enter")),
            shortcuts.k([["esc"]], I18n.tr("shortcuts.bar.esc"))
        ] },
        { title: I18n.tr("shortcuts.group.panel"), items: [
            shortcuts.k([["alt", "up"], ["alt", "down"]], I18n.tr("shortcuts.panel.places")),
            shortcuts.k([["ctrl", "tab"]], I18n.tr("shortcuts.panel.next")),
            shortcuts.k([["ctrl", "shift", "tab"]], I18n.tr("shortcuts.panel.prev")),
            shortcuts.k([["tab"], ["shift", "tab"]], I18n.tr("shortcuts.panel.tab")),
            shortcuts.k([["esc"]], I18n.tr("shortcuts.panel.esc"))
        ] },
        { title: I18n.tr("shortcuts.group.pops"), items: [
            shortcuts.k([["tab"], ["shift", "tab"]], I18n.tr("shortcuts.pops.tab")),
            shortcuts.k([["up"], ["down"]], I18n.tr("shortcuts.pops.stack")),
            shortcuts.k([["enter"], ["space"]], I18n.tr("shortcuts.pops.enter")),
            shortcuts.k([["esc"]], I18n.tr("shortcuts.pops.esc"))
        ] },
        { title: I18n.tr("shortcuts.group.explorer"), items: [
            shortcuts.k([["up"], ["down"], ["left"], ["right"]], I18n.tr("shortcuts.explorer.move")),
            shortcuts.k([["shift", "up"], ["shift", "down"]], I18n.tr("shortcuts.explorer.extend")),
            shortcuts.k([["home"], ["end"]], I18n.tr("shortcuts.explorer.ends")),
            shortcuts.k([["space"]], I18n.tr("shortcuts.explorer.toggle")),
            shortcuts.k([["ctrl", "A"]], I18n.tr("shortcuts.explorer.all")),
            shortcuts.k([["enter"]], I18n.tr("shortcuts.explorer.open")),
            shortcuts.k([["backspace"]], I18n.tr("shortcuts.explorer.parent")),
            shortcuts.k([["alt", "left"], ["alt", "right"]], I18n.tr("shortcuts.explorer.history")),
            shortcuts.k([["ctrl", "L"], ["F6"], ["/"], ["~"]], I18n.tr("shortcuts.explorer.path")),
            shortcuts.k([["ctrl", "F"]], I18n.tr("shortcuts.explorer.filter")),
            shortcuts.k([["ctrl", "H"]], I18n.tr("shortcuts.explorer.hidden")),
            shortcuts.k([["F2"]], I18n.tr("shortcuts.explorer.rename")),
            shortcuts.k([["del"]], I18n.tr("shortcuts.explorer.delete")),
            shortcuts.k([["menu"], ["shift", "F10"]], I18n.tr("shortcuts.explorer.menu")),
            shortcuts.k([["esc"]], I18n.tr("shortcuts.explorer.esc"))
        ] },
        { title: I18n.tr("shortcuts.group.claude"), items: [
            shortcuts.k([["enter"]], I18n.tr("shortcuts.claude.send")),
            shortcuts.k([["shift", "enter"]], I18n.tr("shortcuts.claude.newline")),
            shortcuts.k([["space"]], I18n.tr("shortcuts.claude.dictate")),
            shortcuts.k([["/"], ["tab"]], I18n.tr("shortcuts.claude.slash")),
            shortcuts.k([["esc"]], I18n.tr("shortcuts.claude.stop")),
            shortcuts.k([["alt", "left"], ["alt", "right"]], I18n.tr("shortcuts.claude.panes")),
            shortcuts.k([["alt", "left"], ["alt", "right"]], I18n.tr("shortcuts.claude.dirs"))
        ] },
        { title: I18n.tr("shortcuts.group.music"), items: [
            shortcuts.k([["left"], ["right"]], I18n.tr("shortcuts.music.seek")),
            shortcuts.k([["home"]], I18n.tr("shortcuts.music.start")),
            shortcuts.k([["up"], ["down"]], I18n.tr("shortcuts.music.tempo")),
            shortcuts.k([["shift", "up"], ["shift", "down"]], I18n.tr("shortcuts.music.tempo10"))
        ] },
        { title: I18n.tr("shortcuts.group.system"), items: [
            shortcuts.k([["ctrl", "E"]], I18n.tr("shortcuts.disks.eject"))
        ] },
        { title: I18n.tr("shortcuts.group.agenda"), items: [
            shortcuts.k([["left"], ["right"]], I18n.tr("shortcuts.agenda.day")),
            shortcuts.k([["up"], ["down"]], I18n.tr("shortcuts.agenda.week")),
            shortcuts.k([["enter"]], I18n.tr("shortcuts.agenda.open")),
            shortcuts.k([["alt", "left"], ["alt", "right"]], I18n.tr("shortcuts.agenda.mode"))
        ] },
        { title: I18n.tr("shortcuts.group.settings"), items: [
            shortcuts.k([["up"], ["down"]], I18n.tr("shortcuts.settings.move")),
            shortcuts.k([["left"], ["right"]], I18n.tr("shortcuts.settings.pick")),
            shortcuts.k([["enter"]], I18n.tr("shortcuts.settings.press"))
        ] }
    ]

    // Ceux du reste du bureau, lus dans shortcuts.json.
    property var external: []
    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/karenine/shortcuts.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var data = JSON.parse(file.text());
                shortcuts.external = (data.groups || []).filter(g => g && g.title && Array.isArray(g.items));
            } catch (e) {
                console.warn("shortcuts.json illisible :", e);
                shortcuts.external = [];
            }
        }
        onLoadFailed: (error) => shortcuts.external = []
    }

    // Tout : ceux du bureau d'abord (les raccourcis globaux), puis karenine.
    readonly property var groups: shortcuts.external.concat(shortcuts.builtin)

    // Le texte d'une combinaison suite, pour chercher.
    function keysText(keys) {
        return (keys || []).map(c => c.map(shortcuts.label).join(" ")).join(" ");
    }
}
