pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Le compte Garmin et les mesures de la montre, pour l'onglet Santé
// (widgets/HealthView.qml). Tout passe par `anna garmin …`
// (anna/src/garmin/) :
//
//   status       l'état du compte, relu au démarrage et après chaque
//                connexion ou déconnexion
//   login        la connexion : l'adresse et le mot de passe lui sont
//                écrits sur son entrée standard (jamais sur sa ligne de
//                commande, que `ps` montre), puis le code à deux facteurs
//                si Garmin le demande ; anna ne garde que le jeton
//   health <j>   les mesures du jour j : relues à l'ouverture de l'onglet,
//                au plus toutes les dix minutes (l'API n'est pas officielle :
//                Garmin bloque un compte qui la sollicite trop)
//   disconnect   oublie les jetons
//
// La connexion vit ici, dans un singleton, et non dans l'onglet : on peut
// fermer le panneau le temps d'aller chercher le code sans la perdre.
Singleton {
    id: garmin

    readonly property string anna: Quickshell.env("KARENINE_ANNA") || "anna"

    property bool known: false
    property bool connected: false
    property string name: ""
    // anna ne répond pas, ou ne connaît pas encore `garmin`.
    property string problem: ""

    // La connexion : "" (aucune), "busy" (anna parle à Garmin), "mfa" (le
    // code est attendu) ou "error".
    property string loginState: ""
    property string loginError: ""

    // Les dernières mesures (la réponse de `anna garmin health`), null
    // avant la première ; `error` : pourquoi la dernière lecture a échoué.
    property var data: null
    property bool loading: false
    property string error: ""
    property date updated: new Date(0)

    readonly property int maxAge: 10 * 60 * 1000

    // L'activité ouverte dans l'onglet (sa page de courbes) : son id, ""
    // pour le tableau de bord ; sa réponse (`anna garmin activity`), gardée
    // par id le temps de la session.
    property string activityId: ""
    property var activity: null
    property bool activityLoading: false
    property string activityError: ""
    property var _activities: ({})

    // Ouvre une activité (depuis la liste de l'onglet ou l'Agenda).
    function openActivity(id) {
        id = String(id);
        garmin.activityId = id;
        garmin.activityError = "";
        garmin.activity = garmin._activities[id] || null;
        if (garmin.activity || activityProc.running && activityProc.want === id)
            return;
        activityProc.want = id;
        garmin.activityLoading = true;
        if (activityProc.running) {
            activityProc.again = true;
            return;
        }
        activityProc.command = [garmin.anna, "garmin", "activity", id];
        activityProc.running = true;
    }

    function closeActivity() {
        garmin.activityId = "";
    }

    function dayKey(d) {
        function two(n) { return (n < 10 ? "0" : "") + n; }
        return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate());
    }

    function refreshStatus() {
        if (!status.running)
            status.running = true;
    }

    // Les mesures du jour, si les dernières datent ou sont d'un autre jour ;
    // `force` : tout de suite (le bouton Actualiser).
    function load(force) {
        if (!garmin.connected || health.running)
            return;
        var today = garmin.dayKey(new Date());
        var fresh = garmin.data && garmin.data.day === today
                    && Date.now() - garmin.updated.getTime() < garmin.maxAge;
        if (fresh && !force)
            return;
        garmin.loading = true;
        health.command = [garmin.anna, "garmin", "health", today];
        health.running = true;
    }

    function login(email, password) {
        if (loginProc.running)
            return;
        garmin.loginState = "busy";
        garmin.loginError = "";
        loginProc._creds = JSON.stringify({ email: email.trim(), password: password }) + "\n";
        loginProc.running = true;
    }

    function sendCode(code) {
        if (!loginProc.running)
            return;
        garmin.loginState = "busy";
        loginProc.write(JSON.stringify({ code: code.trim() }) + "\n");
    }

    function cancelLogin() {
        if (loginProc.running)
            loginProc.signal(15);
        garmin.loginState = "";
    }

    function disconnect() {
        once.command = [garmin.anna, "garmin", "disconnect"];
        once.running = true;
        garmin.data = null;
        garmin.activityId = "";
        garmin.activity = null;
        garmin._activities = ({});
    }

    Process {
        id: status
        command: [garmin.anna, "garmin", "status"]
        stdout: StdioCollector { id: statusOut }
        onRunningChanged: {
            if (running)
                return;
            try {
                var r = JSON.parse(statusOut.text);
                if (!r.ok)
                    throw r.error;
                garmin.problem = "";
                garmin.connected = r.connected;
                garmin.name = r.name || "";
            } catch (e) {
                garmin.problem = I18n.tr("garmin.annaOutdated");
            }
            garmin.known = true;
            if (garmin.connected && !garmin.data)
                cached.running = true;
        }
    }

    // Les dernières mesures lues (même session) : l'onglet s'ouvre plein,
    // la lecture fraîche arrive ensuite.
    Process {
        id: cached
        command: [garmin.anna, "garmin", "health", "cached"]
        stdout: StdioCollector { id: cachedOut }
        onRunningChanged: {
            if (running)
                return;
            try {
                var r = JSON.parse(cachedOut.text);
                if (r.ok && !garmin.data)
                    garmin.data = r;
            } catch (e) {}
        }
    }

    Process {
        id: health
        stdout: StdioCollector { id: healthOut }
        onRunningChanged: {
            if (running)
                return;
            garmin.loading = false;
            try {
                var r = JSON.parse(healthOut.text);
                if (!r.ok)
                    throw r.error;
                garmin.data = r;
                garmin.error = "";
                garmin.updated = new Date();
            } catch (e) {
                garmin.error = typeof e === "string" ? e : I18n.tr("anna.noAnswer");
            }
        }
    }

    Process {
        id: loginProc
        property string _creds: ""
        command: [garmin.anna, "garmin", "login"]
        stdinEnabled: true
        onStarted: {
            loginProc.write(loginProc._creds);
            loginProc._creds = "";
        }
        stdout: SplitParser {
            onRead: (line) => {
                var r;
                try {
                    r = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (r.state === "mfa") {
                    garmin.loginState = "mfa";
                } else if (r.ok === true) {
                    garmin.loginState = "";
                    garmin.data = null;
                    garmin.refreshStatus();
                } else if (r.ok === false) {
                    garmin.loginState = "error";
                    garmin.loginError = r.error || I18n.tr("common.failedSentence");
                }
            }
        }
        onRunningChanged: {
            // Arrêté sans réponse (tué, anna trop ancien) : plus d'attente.
            if (!running && (garmin.loginState === "busy" || garmin.loginState === "mfa"))
                garmin.loginState = "";
        }
    }

    Process {
        id: activityProc
        property string want: ""
        property bool again: false
        stdout: StdioCollector { id: activityOut }
        onRunningChanged: {
            if (running)
                return;
            var asked = activityProc.command[3];
            try {
                var r = JSON.parse(activityOut.text);
                if (!r.ok)
                    throw r.error;
                var cache = Object.assign({}, garmin._activities);
                cache[asked] = r;
                garmin._activities = cache;
                if (asked === garmin.activityId)
                    garmin.activity = r;
            } catch (e) {
                if (asked === garmin.activityId)
                    garmin.activityError = typeof e === "string" ? e : I18n.tr("anna.noAnswer");
            }
            // Une autre activité demandée pendant la lecture.
            if (activityProc.again && activityProc.want !== asked) {
                activityProc.again = false;
                activityProc.command = [garmin.anna, "garmin", "activity", activityProc.want];
                activityProc.running = true;
                return;
            }
            activityProc.again = false;
            garmin.activityLoading = false;
        }
    }

    Process {
        id: once
        onRunningChanged: if (!running) garmin.refreshStatus()
    }

    // Connecté : la première lecture.
    onConnectedChanged: if (garmin.connected) garmin.load(true)

    Component.onCompleted: garmin.refreshStatus()
}
