pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../services"

// L'onglet Santé, tourné vers l'entraînement : ce que la montre Garmin en
// dit (services/Garmin.qml, anna/src/garmin/health.rs).
//
//   ENTRAÎNEMENT · Aristide                il y a 3 min  (↻)
//   ╭ STATUT ──────╮ ╭ CHARGE 7 J ╮ ╭ SEMAINE ──╮ ╭ VO2 MAX ╮ ╭ PAS ──╮
//   │ Productif    │ │ 244        │ │ 22,7 km   │ │ 51,8     │ │ 8 412 │
//   │ ratio 1,1 …  │ │ 4 sem. 219 │ │ 2 séances │ │ +0,4 …   │ │ ━━━── │
//   ╰──────────────╯ ╰────────────╯ ╰───────────╯ ╰──────────╯ ╰───────╯
//   PRÉVU              sam. 14 · Fractionné
//   VOLUME · 8 SEMAINES  ▂ ▅ ▇ ▃ ▆ █ ▄ ▁  (km par semaine)
//   ÉQUILIBRE DE CHARGE  aérobie léger / intense, anaérobie, et leurs cibles
//   ACTIVITÉS          Course · 10,6 km · 1 h 06 · 6:12 /km · charge 127  ›
//   VO2 MAX · 3 MOIS   son évolution
//   PAS · 14 JOURS     ▂ ▅ ▇ ▃ ▆ █ ▄ …
//
// Une activité cliquée (ici ou dans l'Agenda) ouvre sa page de courbes
// (ActivityView) à la place du tableau de bord. Tant qu'aucun compte n'est
// connecté, l'onglet montre le formulaire de connexion.
Flickable {
    id: root

    contentHeight: column.implicitHeight + 8
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    readonly property var d: Garmin.data
    readonly property var today: root.d ? root.d.today : null
    readonly property var training: root.d ? root.d.training || null : null
    readonly property var weeks: Garmin.connected && root.d ? root.d.weeks || [] : []
    readonly property var thisWeek: root.weeks.length ? root.weeks[root.weeks.length - 1] : null
    readonly property var lastWeek: root.weeks.length > 1 ? root.weeks[root.weeks.length - 2] : null
    // Le volume en kilomètres ; sans aucune distance (renforcement…), en heures.
    readonly property bool byDistance: root.weeks.some(w => w.distance > 0)
    function volume(w) {
        return !w ? "—" : root.byDistance ? I18n.tr("health.km", { n: root.num(w.distance / 1000, 1) }) : root.duration(w.duration);
    }
    readonly property var vo2List: Garmin.connected && root.d ? root.d.vo2History || [] : []
    // Les tuiles côte à côte, d'au moins 150 px.
    readonly property int columns: Math.max(2, Math.min(4, Math.floor((root.width + 10) / 160)))

    // L'heure de la dernière lecture, relue chaque minute.
    property int tick: 0
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: { root.tick++; Garmin.load(false); }
    }

    // Une activité qui s'ouvre (ou se ferme) : en haut de sa page.
    Connections {
        target: Garmin
        function onActivityIdChanged() { root.contentY = 0; }
    }

    Component.onCompleted: {
        Garmin.refreshStatus();
        Garmin.load(false);
    }

    // ── Mise en forme ────────────────────────────────────────────
    function has(v) { return v !== null && v !== undefined && v === v; }
    function num(v, digits) {
        return root.has(v) ? Number(v).toLocaleString(I18n.locale, "f", digits || 0) : "—";
    }
    function duration(seconds) {
        if (!root.has(seconds))
            return "—";
        var m = Math.round(seconds / 60);
        var h = Math.floor(m / 60);
        return h > 0 ? I18n.tr("health.hm", { h: h, m: (m % 60 < 10 ? "0" : "") + m % 60 })
                     : I18n.tr("health.min", { m: m });
    }
    function km(metres) {
        return root.has(metres) && metres > 0 ? I18n.tr("health.km", { n: root.num(metres / 1000, 1) }) : "";
    }
    // m/s → « 5:13 /km ».
    function pace(speed) {
        if (!root.has(speed) || speed <= 0)
            return "";
        var s = Math.round(1000 / speed);
        return I18n.tr("health.pace", { p: Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + s % 60 });
    }
    // Une allure a un sens à pied ; sinon, la FC moyenne.
    function onFoot(type) {
        return /running|walking|hiking/.test(type || "");
    }
    function signed(v) {
        return (v > 0 ? "+" : v < 0 ? "−" : "±") + root.num(Math.abs(v), 1);
    }
    function ago() {
        void root.tick;
        if (Garmin.updated.getTime() <= 0)
            return "";
        var min = Math.floor((Date.now() - Garmin.updated.getTime()) / 60000);
        return min < 1 ? I18n.tr("health.justNow") : I18n.tr("health.ago", { n: min });
    }
    // `2026-12-14` → « sam. 14 déc. » ; `2026-12-12 08:01:22` → « 12 déc. 08:01 ».
    function dayLabel(text) {
        var p = (text || "").split(/[- :]/);
        if (p.length < 3)
            return text || "";
        var date = new Date(+p[0], +p[1] - 1, +p[2], +(p[3] || 0), +(p[4] || 0));
        return I18n.locale.toString(date, p.length >= 5 ? "d MMM HH:mm" : "ddd d MMM");
    }
    function word(prefix, key) {
        if (!key)
            return "";
        var k = prefix + "." + String(key).toLowerCase();
        var t = I18n.tr(k);
        return t === k ? String(key).toLowerCase().replace(/_/g, " ") : t;
    }

    // ── Une tuile ────────────────────────────────────────────────
    component Tile: Rectangle {
        id: tile
        property string label: ""
        property string value: "—"
        property string unit: ""
        property string detail: ""
        // 0..1, ou -1 : pas de jauge.
        property real fraction: -1
        property color tone: Theme.accentColor
        // Un mot (le statut) plutôt qu'un nombre : plus petit.
        property int valueSize: 26

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 104
        radius: Theme.radius
        color: Qt.alpha(Theme.textPrimary, 0.05)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 2

            RowLayout {
                spacing: 6
                Rectangle {
                    implicitWidth: 6; implicitHeight: 6; radius: 3
                    color: tile.tone
                }
                SectionTitle {
                    Layout.fillWidth: true
                    text: tile.label
                }
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                spacing: 4
                Text {
                    Layout.fillWidth: tile.unit === ""
                    text: tile.value
                    elide: Text.ElideRight
                    font.family: "Inter"
                    font.pixelSize: tile.valueSize
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }
                Text {
                    Layout.alignment: Qt.AlignBaseline
                    visible: tile.unit !== "" && tile.value !== "—"
                    text: tile.unit
                    font.family: "Inter"
                    font.pixelSize: Theme.fontBody
                    color: Theme.textSecondary
                }
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: tile.detail
                font.family: "Inter"
                font.pixelSize: Theme.fontSmall
                color: Theme.textDim
                elide: Text.ElideRight
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 4
                visible: tile.fraction >= 0
                Layout.preferredHeight: 4
                radius: 2
                color: Qt.alpha(Theme.textPrimary, 0.08)
                Rectangle {
                    width: parent.width * Math.max(0, Math.min(1, tile.fraction))
                    height: parent.height
                    radius: 2
                    color: tile.tone
                    Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    // Une ligne de liste (activité, séance prévue) ; `clickable` : elle
    // s'ouvre d'un clic (une activité, sur sa page de courbes).
    component Line: Rectangle {
        id: line
        property string when: ""
        property string what: ""
        property string extra: ""
        // Le type d'effet de la séance (Seuil, VO2 max…), discret.
        property string tag: ""
        // Sur deux lignes : `extra` passe sous le nom (une activité, dont
        // les chiffres prendraient toute la place du nom).
        property bool stacked: false
        property bool clickable: false
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: line.stacked ? 44 : 30
        radius: Theme.radiusSmall
        color: lineMa.containsMouse && line.clickable ? Theme.hoverOverlay : "transparent"

        RowLayout {
            visible: line.stacked
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Text {
                        Layout.fillWidth: true
                        text: line.what
                        font.family: "Inter"
                        font.pixelSize: Theme.fontBody
                        font.weight: Font.Medium
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: line.tag !== ""
                        text: line.tag
                        font.family: "Inter"
                        font.pixelSize: Theme.fontSmall
                        color: Theme.accentColor
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: [line.when, line.extra].filter(t => t !== "").join(" · ")
                    font.family: "Inter"
                    font.pixelSize: Theme.fontSmall
                    color: Theme.textSecondary
                    elide: Text.ElideRight
                }
            }
            Text {
                visible: line.clickable
                text: "›"
                font.family: "Inter"
                font.pixelSize: Theme.fontTitle
                color: Theme.textDim
            }
        }

        RowLayout {
            visible: !line.stacked
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 10
            Text {
                Layout.preferredWidth: 96
                text: line.when
                font.family: "Inter"
                font.pixelSize: Theme.fontSmall
                color: Theme.textDim
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: line.what
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                font.weight: Font.Medium
                color: Theme.textPrimary
                elide: Text.ElideRight
            }
            Text {
                text: line.extra
                font.family: "Inter"
                font.pixelSize: Theme.fontSmall
                color: Theme.textSecondary
            }
            Text {
                visible: line.clickable
                text: "›"
                font.family: "Inter"
                font.pixelSize: Theme.fontTitle
                color: Theme.textDim
            }
        }
        MouseArea {
            id: lineMa
            anchors.fill: parent
            enabled: line.clickable
            hoverEnabled: true
            cursorShape: line.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: line.clicked()
        }
    }

    // Une part de l'équilibre de charge : sa charge sur quatre semaines,
    // la cible en bande claire derrière.
    //   Aérobie intense   ░░░░██████████░░░░░        411
    component Balance: RowLayout {
        id: part
        property string label: ""
        property var load: null
        property real scale: 1
        property color tone: Theme.accentColor
        readonly property real value: part.load && root.has(part.load.value) ? part.load.value : 0
        readonly property bool inTarget: part.load && root.has(part.load.min) && root.has(part.load.max)
                                         && part.value >= part.load.min && part.value <= part.load.max
        Layout.fillWidth: true
        spacing: 10
        Text {
            Layout.preferredWidth: 104
            text: part.label
            font.family: "Inter"
            font.pixelSize: Theme.fontSmall
            color: Theme.textSecondary
            elide: Text.ElideRight
        }
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 10
            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Qt.alpha(Theme.textPrimary, 0.06)
            }
            // La cible.
            Rectangle {
                visible: part.load && root.has(part.load.min) && root.has(part.load.max)
                x: visible ? parent.width * part.load.min / part.scale : 0
                width: visible ? parent.width * (part.load.max - part.load.min) / part.scale : 0
                height: parent.height
                radius: 3
                color: Qt.alpha(part.tone, 0.22)
            }
            Rectangle {
                width: Math.max(part.value > 0 ? 3 : 0, parent.width * part.value / part.scale)
                height: parent.height
                radius: 3
                color: part.tone
                Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
            }
        }
        Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: root.num(part.value)
            font.family: "Inter"
            font.pixelSize: Theme.fontSmall
            font.weight: part.inTarget ? Font.Normal : Font.DemiBold
            color: part.inTarget ? Theme.textSecondary : Theme.textPrimary
        }
    }

    ColumnLayout {
        id: column
        width: root.width
        spacing: 14

        // Une activité ouverte : sa page, à la place du tableau de bord.
        ActivityView {
            Layout.fillWidth: true
            visible: Garmin.connected && Garmin.activityId !== ""
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 14
            visible: !Garmin.connected || Garmin.activityId === ""

            // ── En-tête ──────────────────────────────────────────────
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8
                visible: Garmin.connected

                Text {
                    Layout.fillWidth: true
                    text: Garmin.name !== "" ? I18n.tr("health.titleOf", { name: Garmin.name }) : I18n.tr("widget.health")
                    font.family: "Inter"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                }
                Text {
                    text: Garmin.loading ? I18n.tr("health.loading") : root.ago()
                    font.family: "Inter"
                    font.pixelSize: Theme.fontSmall
                    color: Theme.textDim
                }
                GlassButton {
                    icon: Qt.resolvedUrl("../assets/icons/refresh.svg")
                    enabled: !Garmin.loading
                    onClicked: Garmin.load(true)
                }
            }

            Text {
                Layout.fillWidth: true
                visible: Garmin.connected && Garmin.error !== ""
                text: Garmin.error
                font.family: "Inter"
                font.pixelSize: Theme.fontSmall
                color: Theme.colorDanger
                wrapMode: Text.Wrap
            }

            // ── Les tuiles ───────────────────────────────────────────
            GridLayout {
                Layout.fillWidth: true
                visible: Garmin.connected && root.d !== null
                columns: root.columns
                columnSpacing: 10
                rowSpacing: 10

                Tile {
                    label: I18n.tr("health.trainingStatus")
                    tone: Theme.accentColor
                    // En tête, sur deux colonnes : les quatre autres vont par paires.
                    Layout.columnSpan: root.columns % 2 === 0 ? 2 : 1
                    valueSize: 20
                    value: root.training && root.training.status ? root.word("health.status", root.training.status) : "—"
                    detail: root.training && root.has(root.training.ratio)
                            ? I18n.tr("health.ratio", { n: root.num(root.training.ratio, 1) })
                              + (root.training.ratioStatus ? " · " + root.word("health.acwr", root.training.ratioStatus) : "")
                            : ""
                }
                Tile {
                    label: I18n.tr("health.acuteLoad")
                    tone: Theme.colorCoral
                    value: root.num(root.training ? root.training.acute : null)
                    detail: root.training && root.has(root.training.chronic)
                            ? I18n.tr("health.chronic", { n: root.num(root.training.chronic) })
                              + (root.has(root.training.chronicMin) && root.has(root.training.chronicMax)
                                 ? " · " + I18n.tr("health.target", { low: root.num(root.training.chronicMin), high: root.num(root.training.chronicMax) })
                                 : "")
                            : ""
                    // Le ratio aiguë / chronique : 1, c'est la charge habituelle ; 1,5, le haut de la zone.
                    fraction: root.training && root.has(root.training.ratio) ? root.training.ratio / 2 : -1
                }
                Tile {
                    label: I18n.tr("health.thisWeek")
                    tone: Theme.colorAmber
                    value: !root.thisWeek ? "—"
                           : root.byDistance ? root.num(root.thisWeek.distance / 1000, root.thisWeek.distance > 0 ? 1 : 0)
                           : root.duration(root.thisWeek.duration)
                    unit: root.byDistance ? "km" : ""
                    detail: root.thisWeek
                            ? [I18n.trn("health.sessions", root.thisWeek.count),
                               root.thisWeek.load > 0 ? I18n.tr("health.loadN", { n: root.num(root.thisWeek.load) }) : "",
                               root.lastWeek ? I18n.tr("health.lastWeek", { v: root.volume(root.lastWeek) }) : ""]
                              .filter(s => s !== "").join(" · ")
                            : ""
                }
                Tile {
                    label: I18n.tr("health.vo2max")
                    tone: Theme.accentColor
                    value: root.num(root.d ? root.d.vo2max : null, root.d && root.d.vo2max % 1 ? 1 : 0)
                    detail: root.vo2List.length > 1
                            ? I18n.tr("health.vo2Trend", { d: root.signed(root.vo2List[root.vo2List.length - 1].value - root.vo2List[0].value) })
                            : ""
                }
                Tile {
                    label: I18n.tr("health.steps")
                    tone: Theme.colorSuccess
                    value: root.num(root.today ? root.today.steps : null)
                    detail: root.today ? [root.km(root.today.distance),
                                          root.has(root.today.stepGoal) ? I18n.tr("health.goal", { n: root.num(root.today.stepGoal) }) : ""]
                                         .filter(s => s !== "").join(" · ") : ""
                    fraction: root.today && root.today.stepGoal > 0 ? root.today.steps / root.today.stepGoal : -1
                }
            }

            // ── Prévu (le calendrier Garmin) ─────────────────────────
            SectionTitle {
                Layout.topMargin: 4
                visible: planned.count > 0
                text: I18n.tr("health.planned")
            }
            Repeater {
                id: planned
                model: Garmin.connected && root.d ? root.d.planned || [] : []
                delegate: Line {
                    required property var modelData
                    when: root.dayLabel(modelData.day)
                    what: modelData.title || root.word("health.kind", modelData.kind)
                    extra: root.word("health.kind", modelData.kind)
                }
            }

            // ── Le volume des huit dernières semaines ────────────────
            SectionTitle {
                Layout.topMargin: 4
                visible: weekBars.count > 0
                text: I18n.tr("health.weeks8")
            }
            Item {
                id: weeksBox
                Layout.fillWidth: true
                Layout.preferredHeight: 92
                visible: weekBars.count > 0
                function amount(w) { return root.byDistance ? w.distance / 1000 : w.duration / 3600; }
                readonly property real peak: Math.max(0.1, ...root.weeks.map(w => weeksBox.amount(w)))
                Row {
                    anchors.fill: parent
                    spacing: 6
                    Repeater {
                        id: weekBars
                        model: root.weeks
                        delegate: Item {
                            id: wbar
                            required property var modelData
                            required property int index
                            readonly property real amount: weeksBox.amount(wbar.modelData)
                            readonly property bool current: wbar.index === weekBars.count - 1
                            width: (weeksBox.width - 6 * (weekBars.count - 1)) / Math.max(1, weekBars.count)
                            height: weeksBox.height
                            Text {
                                anchors.bottom: wrect.top
                                anchors.bottomMargin: 2
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: wbar.amount > 0
                                text: root.num(wbar.amount, wbar.amount < 10 ? 1 : 0)
                                font.family: "Inter"
                                font.pixelSize: Theme.fontLabel
                                color: wbar.current ? Theme.textPrimary : Theme.textSecondary
                            }
                            Rectangle {
                                id: wrect
                                anchors.bottom: wday.top
                                anchors.bottomMargin: 4
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(30, parent.width)
                                height: Math.max(2, (wbar.height - 34) * wbar.amount / weeksBox.peak)
                                radius: 3
                                color: wbar.current ? Theme.colorAmber : Qt.alpha(Theme.colorAmber, 0.5)
                            }
                            Text {
                                id: wday
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                // Le lundi de la semaine : « 14/12 ».
                                text: {
                                    var p = (wbar.modelData.start || "").split("-");
                                    return p.length === 3 ? +p[2] + "/" + +p[1] : "";
                                }
                                font.family: "Inter"
                                font.pixelSize: Theme.fontLabel
                                color: Theme.textDim
                            }
                        }
                    }
                }
            }

            // ── L'équilibre de charge sur quatre semaines ────────────
            SectionTitle {
                Layout.topMargin: 4
                visible: balanceBox.visible
                text: I18n.tr("health.balance")
            }
            ColumnLayout {
                id: balanceBox
                Layout.fillWidth: true
                spacing: 8
                readonly property var b: root.training ? root.training.balance || null : null
                visible: Garmin.connected && balanceBox.b !== null
                readonly property real scale: balanceBox.b
                    ? 1.1 * Math.max(1, ...["aerobicLow", "aerobicHigh", "anaerobic"].map(k => {
                          var p = balanceBox.b[k] || {};
                          return Math.max(p.value || 0, p.max || 0);
                      }))
                    : 1
                Balance {
                    label: I18n.tr("health.part.anaerobic")
                    load: balanceBox.b ? balanceBox.b.anaerobic : null
                    scale: balanceBox.scale
                    tone: Theme.colorAltBlue
                }
                Balance {
                    label: I18n.tr("health.part.aerobicHigh")
                    load: balanceBox.b ? balanceBox.b.aerobicHigh : null
                    scale: balanceBox.scale
                    tone: Theme.colorCoral
                }
                Balance {
                    label: I18n.tr("health.part.aerobicLow")
                    load: balanceBox.b ? balanceBox.b.aerobicLow : null
                    scale: balanceBox.scale
                    tone: Theme.colorCyan
                }
                Text {
                    Layout.fillWidth: true
                    visible: balanceBox.b && balanceBox.b.feedback
                    text: balanceBox.b ? root.word("health.feedback", balanceBox.b.feedback) : ""
                    font.family: "Inter"
                    font.pixelSize: Theme.fontSmall
                    color: Theme.textDim
                    wrapMode: Text.Wrap
                }
            }

            // ── Activités ────────────────────────────────────────────
            SectionTitle {
                Layout.topMargin: 4
                visible: acts.count > 0
                text: I18n.tr("health.activities")
            }
            Repeater {
                id: acts
                model: Garmin.connected && root.d ? root.d.activities || [] : []
                delegate: Line {
                    required property var modelData
                    stacked: true
                    clickable: root.has(modelData.id)
                    onClicked: Garmin.openActivity(modelData.id)
                    when: root.dayLabel(modelData.start)
                    what: modelData.name || root.word("health.activity", modelData.type)
                    tag: root.word("health.effect", modelData.label)
                    extra: [root.km(modelData.distance), root.duration(modelData.duration),
                            root.onFoot(modelData.type) && modelData.distance > 0 ? root.pace(modelData.speed)
                            : root.has(modelData.hr) ? root.num(modelData.hr) + " bpm" : "",
                            root.has(modelData.load) ? I18n.tr("health.loadN", { n: root.num(modelData.load) }) : ""]
                           .filter(s => s !== "" && s !== "—").join(" · ")
                }
            }

            // ── La VO2 max sur trois mois ─────────────────────────────
            SectionTitle {
                Layout.topMargin: 4
                visible: vo2Chart.visible
                text: I18n.tr("health.vo2History")
            }
            LineChart {
                id: vo2Chart
                Layout.fillWidth: true
                Layout.preferredHeight: 90
                readonly property var list: root.vo2List
                visible: vo2Chart.list.length > 1
                values: vo2Chart.list.map(p => p.value)
                lineColor: Theme.accentColor
                format: (v) => Number(v).toLocaleString(I18n.locale, "f", 1)
                leftLabel: vo2Chart.list.length ? root.dayLabel(vo2Chart.list[0].day) : ""
                rightLabel: vo2Chart.list.length ? root.dayLabel(vo2Chart.list[vo2Chart.list.length - 1].day) : ""
            }

            // ── Les pas des deux dernières semaines ───────────────────
            SectionTitle {
                Layout.topMargin: 4
                visible: steps.count > 0
                text: I18n.tr("health.steps14")
            }
            Item {
                id: stepsBox
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                visible: steps.count > 0
                readonly property var days: Garmin.connected && root.d ? root.d.steps || [] : []
                readonly property real peak: Math.max(1, ...stepsBox.days.map(s => Math.max(s.steps || 0, s.goal || 0)))
                Row {
                    anchors.fill: parent
                    spacing: 4
                    Repeater {
                        id: steps
                        model: stepsBox.days
                        delegate: Item {
                            id: bar
                            required property var modelData
                            width: (stepsBox.width - 4 * (steps.count - 1)) / Math.max(1, steps.count)
                            height: stepsBox.height
                            Rectangle {
                                anchors.bottom: dayText.top
                                anchors.bottomMargin: 4
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(28, parent.width)
                                height: Math.max(2, (bar.height - 18) * (bar.modelData.steps || 0) / stepsBox.peak)
                                radius: 3
                                color: bar.modelData.goal > 0 && bar.modelData.steps >= bar.modelData.goal
                                       ? Theme.colorSuccess : Qt.alpha(Theme.colorSuccess, 0.45)
                            }
                            Text {
                                id: dayText
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: {
                                    var p = (bar.modelData.day || "").split("-");
                                    // Le numéro du jour (quatorze jours : les noms se répéteraient).
                                    return p.length === 3 ? String(+p[2]) : "";
                                }
                                font.family: "Inter"
                                font.pixelSize: Theme.fontLabel
                                color: Theme.textDim
                            }
                        }
                    }
                }
            }

            // Les sections que Garmin n'a pas données (l'API n'est pas officielle :
            // un point d'accès peut changer sans prévenir).
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 6
                readonly property var errs: Garmin.connected && root.d && root.d.errors ? Object.keys(root.d.errors) : []
                visible: errs.length > 0
                text: I18n.tr("health.partial", { list: errs.map(k => root.word("health.section", k)).join(", ") })
                font.family: "Inter"
                font.pixelSize: Theme.fontLabel
                color: Theme.textDim
                wrapMode: Text.Wrap
            }

            // ── Pas de compte ────────────────────────────────────────
            GarminAccount {
                Layout.fillWidth: true
                Layout.topMargin: 4
                visible: !Garmin.connected
            }

            // Le compte, en bas, une fois connecté.
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 10
                visible: Garmin.connected
                Item { Layout.fillWidth: true }
                GlassButton {
                    danger: true
                    text: I18n.tr("garmin.disconnect")
                    onClicked: Garmin.disconnect()
                }
            }
        }
    }
}
