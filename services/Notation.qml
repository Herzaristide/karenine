pragma Singleton
import QtQuick
import QtCore
import Quickshell
import Quickshell.Io

// La façon d'écrire les notes, persistée : à l'anglo-saxonne (C D E…) ou
// à la française (do ré mi…). L'harmonie et l'accordeur la lisent ; anna
// envoie toujours les noms anglo-saxons, traduits ici. Le choix se fait dans
// les Réglages ; il vit dans ~/.config/karenine/notation.json, partagé avec
// l'écran de verrouillage (un autre shell, qui montre aussi l'harmonie).
Singleton {
    id: notation

    // Do, ré, mi… plutôt que C, D, E…
    readonly property bool solfege: prefs.solfege // qmllint disable unqualified

    readonly property var letters: ({ "C": "Do", "D": "Ré", "E": "Mi", "F": "Fa", "G": "Sol", "A": "La", "B": "Si" })

    readonly property var sharpNames: ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    readonly property var flatNames:  ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]

    // Le nom d'une note (C, C#, Bb…) dans la notation choisie.
    function note(name) {
        if (!notation.solfege || !name)
            return name;
        var s = notation.letters[name.charAt(0)];
        return s ? s + name.slice(1) : name;
    }

    // Le nom d'une classe de hauteur (0 = do), en dièses ou en bémols.
    function pitch(pc, flats) {
        return notation.note((flats ? notation.flatNames : notation.sharpNames)[((pc % 12) + 12) % 12]);
    }

    // Un accord tel qu'anna l'écrit (Am, G7, Bb/D) : la fondamentale et la
    // basse traduites, la qualité gardée (Lam, Sol7, Sib/Ré).
    function chord(name) {
        if (!notation.solfege || !name)
            return name;
        var m = name.match(/^([A-G][#b]?)([^\/]*)(?:\/([A-G][#b]?))?$/);
        if (!m)
            return name;
        return notation.note(m[1]) + m[2] + (m[3] ? "/" + notation.note(m[3]) : "");
    }

    function setSolfege(v) {
        prefs.solfege = !!v; // qmllint disable unqualified
        mkdir.running = true;
    }

    readonly property string _dir: String(StandardPaths.writableLocation(StandardPaths.HomeLocation))
                                   .replace(/^file:\/\//, "") + "/.config/karenine"

    // Le dossier n'existe peut-être pas encore : on le crée, puis on écrit.
    Process {
        id: mkdir
        command: ["mkdir", "-p", notation._dir]
        onExited: prefsFile.writeAdapter() // qmllint disable signal-handler-parameters
    }

    FileView {
        id: prefsFile
        path: notation._dir + "/notation.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()

        JsonAdapter { // qmllint disable unresolved-type
            id: prefs
            property bool solfege: false
        }
    }
}
