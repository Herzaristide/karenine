pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../services"

// L'onglet Santé : ce que la montre Garmin a mesuré aujourd'hui
// (services/Garmin.qml, anna/src/garmin/).
//
//   SANTÉ · Aristide                      il y a 3 min  (↻)
//   ╭ BODY BATTERY ╮ ╭ SOMMEIL ──╮ ╭ VFC ──────╮
//   │ 64           │ │ 7 h 32    │ │ 58 ms     │
//   │ ━━━━━━──     │ │ score 82  │ │ équilibrée│
//   ╰──────────────╯ ╰───────────╯ ╰───────────╯
//   … FC au repos, stress, préparation, VO2 max, pas
//   FC AUJOURD'HUI     la courbe du jour, la FC au repos en pointillés
//   VO2 MAX · 3 MOIS   son évolution
//   PAS · 14 JOURS     ▂ ▅ ▇ ▃ ▆ █ ▄ …
//   ACTIVITÉS          Course · 10,2 km · 52 min · 148 bpm   ›
//   PRÉVU              sam. 14 · Fractionné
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
                    text: tile.value
                    font.family: "Inter"
                    font.pixelSize: 26
                    font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }
                Text {
                    Layout.alignment: Qt.AlignBaseline
                    visible: tile.unit !== "" && tile.value !== "—"
                    text: tile.unit
                    font.family: "Inter"
                    font.pixelSize: 12
                    color: Theme.textSecondary
                }
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: tile.detail
                font.family: "Inter"
                font.pixelSize: 11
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
        property bool clickable: false
        signal clicked()
        Layout.fillWidth: true
        implicitHeight: 30
        radius: Theme.radiusSmall
        color: lineMa.containsMouse && line.clickable ? Theme.hoverOverlay : "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 10
            Text {
                Layout.preferredWidth: 96
                text: line.when
                font.family: "Inter"
                font.pixelSize: 11
                color: Theme.textDim
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: line.what
                font.family: "Inter"
                font.pixelSize: 12
                font.weight: Font.Medium
                color: Theme.textPrimary
                elide: Text.ElideRight
            }
            Text {
                text: line.extra
                font.family: "Inter"
                font.pixelSize: 11
                color: Theme.textSecondary
            }
            Text {
                visible: line.clickable
                text: "›"
                font.family: "Inter"
                font.pixelSize: 13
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
                    font.pixelSize: 11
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
                font.pixelSize: 11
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
                    label: I18n.tr("health.bodyBattery")
                    tone: Theme.colorCyan
                    value: root.num(root.today ? root.today.bodyBattery : null)
                    fraction: root.today && root.has(root.today.bodyBattery) ? root.today.bodyBattery / 100 : -1
                    detail: root.today && root.has(root.today.bodyBatteryHigh)
                            ? I18n.tr("health.range", { low: root.num(root.today.bodyBatteryLow), high: root.num(root.today.bodyBatteryHigh) })
                            : ""
                }
                Tile {
                    label: I18n.tr("health.sleep")
                    tone: Theme.colorAltBlue
                    value: root.duration(root.d && root.d.sleep ? root.d.sleep.seconds : null)
                    detail: root.d && root.d.sleep && root.has(root.d.sleep.score)
                            ? I18n.tr("health.score", { n: root.d.sleep.score }) + " · " + root.word("health.quality", root.d.sleep.quality)
                            : ""
                    fraction: root.d && root.d.sleep && root.has(root.d.sleep.score) ? root.d.sleep.score / 100 : -1
                }
                Tile {
                    label: I18n.tr("health.hrv")
                    tone: Theme.colorSuccess
                    value: root.num(root.d && root.d.hrv ? root.d.hrv.lastNight : null)
                    unit: "ms"
                    detail: root.d && root.d.hrv
                            ? root.word("health.hrvStatus", root.d.hrv.status)
                              + (root.has(root.d.hrv.weekly) ? " · " + I18n.tr("health.week", { n: root.num(root.d.hrv.weekly) }) : "")
                            : ""
                }
                Tile {
                    label: I18n.tr("health.restingHr")
                    tone: Theme.colorCoral
                    value: root.num(root.today ? root.today.restingHr : null)
                    unit: "bpm"
                    detail: root.today && root.has(root.today.restingHr7)
                            ? I18n.tr("health.avg7", { n: root.num(root.today.restingHr7) }) : ""
                }
                Tile {
                    label: I18n.tr("health.stress")
                    tone: Theme.colorWarning
                    value: root.num(root.today ? root.today.stress : null)
                    fraction: root.today && root.has(root.today.stress) && root.today.stress >= 0 ? root.today.stress / 100 : -1
                }
                Tile {
                    label: I18n.tr("health.readiness")
                    tone: Theme.colorAmber
                    value: root.num(root.d && root.d.readiness ? root.d.readiness.score : null)
                    detail: root.d && root.d.readiness ? root.word("health.level", root.d.readiness.level) : ""
                    fraction: root.d && root.d.readiness && root.has(root.d.readiness.score) ? root.d.readiness.score / 100 : -1
                }
                Tile {
                    label: I18n.tr("health.vo2max")
                    tone: Theme.accentColor
                    value: root.num(root.d ? root.d.vo2max : null, root.d && root.d.vo2max % 1 ? 1 : 0)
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

            // ── La fréquence cardiaque du jour ────────────────────────
            SectionTitle {
                Layout.topMargin: 4
                visible: hrChart.visible
                text: root.d && root.d.heartRate && root.has(root.d.heartRate.min)
                      ? I18n.tr("health.hrToday", { min: root.num(root.d.heartRate.min), max: root.num(root.d.heartRate.max) })
                      : I18n.tr("health.hrTodayPlain")
            }
            LineChart {
                id: hrChart
                Layout.fillWidth: true
                Layout.preferredHeight: 120
                readonly property var hr: Garmin.connected && root.d ? root.d.heartRate : null
                visible: hrChart.hr !== null && hrChart.hr !== undefined
                values: hrChart.hr ? hrChart.hr.values : []
                lineColor: Theme.colorCoral
                // La FC au repos, en pointillés.
                reference: hrChart.hr && root.has(hrChart.hr.resting) ? hrChart.hr.resting : NaN
                leftLabel: hrChart.hr ? I18n.locale.toString(new Date(hrChart.hr.start), "HH:mm") : ""
                rightLabel: hrChart.hr ? I18n.locale.toString(new Date(hrChart.hr.end), "HH:mm") : ""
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
                readonly property var list: Garmin.connected && root.d ? root.d.vo2History || [] : []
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
                                font.pixelSize: 10
                                color: Theme.textDim
                            }
                        }
                    }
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
                    clickable: root.has(modelData.id)
                    onClicked: Garmin.openActivity(modelData.id)
                    when: root.dayLabel(modelData.start)
                    what: modelData.name || root.word("health.activity", modelData.type)
                    extra: [root.km(modelData.distance), root.duration(modelData.duration),
                            root.has(modelData.hr) ? root.num(modelData.hr) + " bpm" : ""]
                           .filter(s => s !== "" && s !== "—").join(" · ")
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

            // Les sections que Garmin n'a pas données (l'API n'est pas officielle :
            // un point d'accès peut changer sans prévenir).
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 6
                readonly property var errs: Garmin.connected && root.d && root.d.errors ? Object.keys(root.d.errors) : []
                visible: errs.length > 0
                text: I18n.tr("health.partial", { list: errs.map(k => root.word("health.section", k)).join(", ") })
                font.family: "Inter"
                font.pixelSize: 10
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
