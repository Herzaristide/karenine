pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Les sessions Claude Code, telles qu'anna les suit (anna/src/claude/
// sessions.rs) : celles qui tournent — qui attend une réponse, qui
// travaille et à quoi — puis les dernières terminées. Toujours suivi, même
// panneau fermé : la barre des sessions (SessionBar) les montre toutes, et
// le nombre de celles qui attendent sur l'onglet Claude.
Singleton {
    id: root

    // [{ id, project, cwd, branch, title, state, activity, ask, asks, pid, updated }]
    // state : "waiting", "busy", "idle" ; "ended" pour les récentes.
    property var live: []
    property var recent: []
    property bool loaded: false

    readonly property int waiting: root.live.filter(s => s.state === "waiting").length

    // Le terminal de la session au premier plan.
    function focus(session) {
        if (session && session.pid > 0)
            Quickshell.execDetached(["anna", "claude", "focus", String(session.pid)]);
    }

    // La rouvrir dans un terminal, dans son dossier.
    function resume(session) {
        if (session)
            DefaultApps.runInTerminal(session.cwd, ["claude", "--resume", session.id]);
    }

    // Les demandes auxquelles on vient de répondre ({ "session/demande": true }) :
    // cachées sans attendre le prochain relevé d'anna.
    property var answered: ({})

    function asksOf(session) {
        return (session.asks || []).filter(a => !root.answered[session.id + "/" + a.id]);
    }

    // Répondre à une demande d'une session pilotée (session.asks).
    function answer(session, ask, action, values) {
        var key = session.id + "/" + ask;
        root._mark(key, true);
        ClaudeChat.answerFor(session.id, ask, action, values, (r) => {
            // Refusée : la demande, si elle tient toujours, se montre à nouveau.
            if (!r.ok)
                root._mark(key, false);
        });
    }

    function _mark(key, on) {
        var a = Object.assign({}, root.answered);
        if (on)
            a[key] = true;
        else
            delete a[key];
        root.answered = a;
    }

    // Les sessions épinglées (leurs ids), en tête de liste en permanence ;
    // gardées d'un démarrage à l'autre.
    readonly property var pins: pinPrefs.ids || [] // qmllint disable unqualified

    function isPinned(session) {
        return !!session && root.pins.indexOf(session.id) >= 0;
    }

    function togglePin(session) {
        if (!session || !session.id)
            return;
        var ids = root.pins.filter(id => id !== session.id);
        if (ids.length === root.pins.length)
            ids.unshift(session.id);
        pinPrefs.ids = ids; // qmllint disable unqualified
    }

    FileView {
        path: Quickshell.dataPath("claude-pins.json")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()

        JsonAdapter { // qmllint disable unresolved-type
            id: pinPrefs
            property var ids: []
        }
    }

    // ── Le tri ───────────────────────────────────────────────────
    // Les sessions par urgence, comme la barre des sessions les montre
    // (panels/SessionBar.qml) : [{ key, items }], les vides ôtés. key :
    // "pinned" (ouvertes puis terminées, la dernière épinglée d'abord),
    // "waiting", "busy", "idle", "today" (terminées du jour), "earlier"
    // (d'avant aujourd'hui, seulement si showOld). Les ouvertes sans rien
    // faire d'avant aujourd'hui ne se montrent qu'avec showOld aussi.
    // query filtre sur le titre, le projet et la branche.
    function midnight(ms) {
        var d = new Date(ms);
        return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
    }
    function isOld(s) {
        return s.updated > 0 && s.updated < root.midnight(Date.now());
    }
    function sectionsFor(query, showOld) {
        var q = (query || "").trim().toLowerCase();
        var match = s => q === "" || ((s.title || "") + " " + (s.project || "") + " " + (s.branch || ""))
            .toLowerCase().indexOf(q) >= 0;
        var live = root.live.filter(match);
        var recent = root.recent.filter(match);
        var pinned = live.filter(s => root.isPinned(s))
            .concat(recent.filter(s => root.isPinned(s))
                    .sort((a, b) => root.pins.indexOf(a.id) - root.pins.indexOf(b.id)));
        var ul = live.filter(s => !root.isPinned(s));
        var ur = recent.filter(s => !root.isPinned(s));
        return [
            { key: "pinned", items: pinned },
            { key: "waiting", items: ul.filter(s => s.state === "waiting") },
            { key: "busy", items: ul.filter(s => s.state === "busy") },
            { key: "idle", items: ul.filter(s => s.state === "idle" && (showOld || !root.isOld(s))) },
            { key: "today", items: ur.filter(s => !root.isOld(s)) },
            { key: "earlier", items: showOld ? ur.filter(s => root.isOld(s)) : [] }
        ].filter(g => g.items.length > 0);
    }
    // Toutes, dans l'ordre affiché par défaut : ce que parcourent Alt+↑ / Alt+↓.
    readonly property var ordered: root.sectionsFor("", false).reduce((acc, g) => acc.concat(g.items), [])

    // La session d'au-dessus (-1) ou d'en dessous (1) de celle qu'on lit.
    // L'accueil (sans session, le bouton ✦ de SessionBar) compte comme la
    // première place, au-dessus des sessions : Alt+↑ depuis la première
    // session y remonte, et c'est de là qu'on en démarre une nouvelle.
    function step(d) {
        var list = root.ordered;
        var n = list.length + 1;
        var here = ClaudeChat.open && !ClaudeChat.isNew
                   ? list.findIndex(s => s.id === ClaudeChat.sessionId) + 1 : 0;
        var next = (Math.max(here, 0) + d + n) % n;
        if (next === 0) {
            ClaudeChat.goHome();
            Widgets.show("claude");
        } else if (list[next - 1].id !== ClaudeChat.sessionId) {
            root.openInPanel(list[next - 1]);
        } else if (ClaudeChat.agent !== "") {
            ClaudeChat.close();  // d'un sous-agent, à sa session
        }
    }

    // Ouvrir une session dans l'onglet Claude du panneau.
    function openInPanel(session) {
        if (!session)
            return;
        if (session.id !== ClaudeChat.sessionId || !ClaudeChat.open)
            ClaudeChat.openSession(session);
        Widgets.show("claude");
    }

    // Une nouvelle session dans un terminal, dans ce dossier.
    function startInTerminal(cwd) {
        if (cwd)
            DefaultApps.runInTerminal(cwd, ["claude"]);
    }

    Socket {
        id: watchSock
        path: Anna.socketPath
        parser: SplitParser {
            onRead: (line) => {
                try {
                    var msg = JSON.parse(line);
                    if (msg.claude !== undefined) {
                        root.live = msg.claude.live || [];
                        root.recent = msg.claude.recent || [];
                        root.loaded = true;
                    }
                } catch (e) { /* ligne partielle */ }
            }
        }
        onConnectedChanged: {
            if (connected)
                write('{"cmd":"claude_watch"}\n');
        }
    }

    // anna redémarré, ou pas encore là : on se reconnecte.
    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!watchSock.connected) watchSock.connected = true
    }
}
