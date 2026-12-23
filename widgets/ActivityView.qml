pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../services"

// Une activité Garmin en détail, dans l'onglet Santé (Garmin.activity,
// `anna garmin activity <id>`) : ouverte d'un clic sur une activité récente
// ou sur son bloc dans l'Agenda.
//
//   ‹  Rennes Course                      sam. 12 déc. 08:01 · course
//   10,2 km   52:05   5:06 /km   148 bpm   +84 m   712 kcal
//   PARCOURS              ╭─╮ le tracé GPS, coloré lent → rapide
//   FRÉQUENCE CARDIAQUE   ╭─╮╭──────╮   (moyenne en pointillés)
//   ALLURE                ──╯╰─        (rapide en haut)
//   ALTITUDE / CADENCE / PUISSANCE     (s'il y en a)
//   ZONES CARDIAQUES      Z1 ▬  Z2 ▬▬▬  Z3 ▬▬▬▬▬ …
//   TOURS                 1  1,00 km  5:02  151 bpm
ColumnLayout {
    id: page

    spacing: 14

    readonly property var a: Garmin.activity
    readonly property var s: page.a ? page.a.summary || {} : ({})
    readonly property var curves: page.a ? page.a.series || {} : ({})
    // Une allure (min/km) plutôt qu'une vitesse pour ce qui se court ou se marche.
    readonly property bool onFoot: page.a ? /run|walk|hik|trail|treadmill/.test(page.a.type || "") : false

    function has(v) { return v !== null && v !== undefined && v === v; }
    function num(v, digits) {
        return page.has(v) ? Number(v).toLocaleString(I18n.locale, "f", digits || 0) : "—";
    }
    // 3125 → « 52:05 », 4000 → « 1:06:40 ».
    function clock(seconds) {
        if (!page.has(seconds))
            return "—";
        var t = Math.round(seconds), h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, sec = t % 60;
        function two(n) { return (n < 10 ? "0" : "") + n; }
        return h > 0 ? h + ":" + two(m) + ":" + two(sec) : m + ":" + two(sec);
    }
    // m/s → « 5:06 » (min/km).
    function pace(speed) {
        return page.has(speed) && speed > 0.3 ? page.clock(1000 / speed) : "—";
    }
    function speedText(speed) {
        if (!page.has(speed))
            return "—";
        return page.onFoot ? I18n.tr("activity.pace", { v: page.pace(speed) })
                           : I18n.tr("activity.speed", { v: page.num(speed * 3.6, 1) });
    }
    function startLabel() {
        var p = (page.a && page.a.start || "").split(/[- :.]/);
        if (p.length < 5)
            return "";
        return I18n.locale.toString(new Date(+p[0], +p[1] - 1, +p[2], +p[3], +p[4]), "ddd d MMM HH:mm");
    }
    function typeLabel(key) {
        var k = "health.activity." + String(key || "").toLowerCase();
        var t = I18n.tr(k);
        return t === k ? String(key || "").replace(/_/g, " ") : t;
    }
    readonly property real total: {
        var t = page.curves.time;
        return t && t.length ? t[t.length - 1] || 0 : (page.s.duration || 0);
    }

    // ── En-tête ──────────────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: 8

        GlassButton {
            implicitWidth: 28
            implicitHeight: 28
            fontSize: 15
            text: "‹"
            onClicked: Garmin.closeActivity()
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                Layout.fillWidth: true
                text: page.a ? page.a.name || page.typeLabel(page.a.type) : I18n.tr("health.loading")
                font.family: "Inter"
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: Theme.textPrimary
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                visible: page.a !== null
                text: [page.startLabel(), page.a ? page.typeLabel(page.a.type) : "", page.a ? page.a.location : ""]
                      .filter(x => x).join(" · ")
                font.family: "Inter"
                font.pixelSize: Theme.fontSmall
                color: Theme.textDim
                elide: Text.ElideRight
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: Garmin.activityError !== ""
        text: Garmin.activityError
        font.family: "Inter"
        font.pixelSize: Theme.fontSmall
        color: Theme.colorDanger
        wrapMode: Text.Wrap
    }

    // ── Les chiffres ─────────────────────────────────────────────
    component Stat: ColumnLayout {
        id: stat
        property string label: ""
        property string value: "—"
        spacing: 0
        visible: stat.value !== "—" && stat.value !== ""
        Text {
            text: stat.value
            font.family: "Inter"
            font.pixelSize: 17
            font.weight: Font.DemiBold
            color: Theme.textPrimary
        }
        SectionTitle { text: stat.label }
    }

    Flow {
        Layout.fillWidth: true
        visible: page.a !== null
        spacing: 18

        Stat { label: I18n.tr("activity.distance"); value: page.has(page.s.distance) && page.s.distance > 0 ? page.num(page.s.distance / 1000, 2) + " km" : "—" }
        Stat { label: I18n.tr("activity.duration"); value: page.clock(page.s.duration) }
        Stat { label: page.onFoot ? I18n.tr("activity.avgPace") : I18n.tr("activity.avgSpeed"); value: page.speedText(page.s.speed) }
        Stat { label: I18n.tr("activity.avgHr"); value: page.has(page.s.hr) ? page.num(page.s.hr) + " bpm" : "—" }
        Stat { label: I18n.tr("activity.maxHr"); value: page.has(page.s.maxHr) ? page.num(page.s.maxHr) + " bpm" : "—" }
        Stat { label: I18n.tr("activity.elevation"); value: page.has(page.s.elevationGain) ? "+" + page.num(page.s.elevationGain) + " m" : "—" }
        Stat { label: I18n.tr("activity.calories"); value: page.has(page.s.calories) ? page.num(page.s.calories) + " kcal" : "—" }
        Stat { label: I18n.tr("activity.cadence"); value: page.has(page.s.cadence) ? page.num(page.s.cadence) : "—" }
        Stat { label: I18n.tr("activity.power"); value: page.has(page.s.power) ? page.num(page.s.power) + " W" : "—" }
        Stat { label: I18n.tr("activity.effect"); value: page.has(page.s.aerobic) ? page.num(page.s.aerobic, 1) : "—" }
    }

    // ── Le parcours (s'il y a du GPS) ────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: route.usable
        RowLayout {
            Layout.fillWidth: true
            SectionTitle { text: I18n.tr("activity.route") }
            Item { Layout.fillWidth: true }
            Text {
                visible: (page.curves.speed || []).length > 0
                text: I18n.tr("activity.routeLegend")
                font.family: "Inter"
                font.pixelSize: Theme.fontLabel
                color: Theme.textDim
            }
        }
        RouteMap {
            id: route
            Layout.fillWidth: true
            Layout.preferredHeight: 200
            lat: page.curves.lat || []
            lon: page.curves.lon || []
            speed: page.curves.speed || []
        }
    }

    // ── Les courbes ──────────────────────────────────────────────
    component Curve: ColumnLayout {
        id: curve
        property string title: ""
        property var values: []
        property color tone: Theme.accentColor
        property bool invert: false
        property real reference: NaN
        property var format: (v) => Math.round(v).toString()
        Layout.fillWidth: true
        spacing: 6
        visible: (curve.values || []).some(v => v !== null && v !== undefined)
        SectionTitle { text: curve.title }
        LineChart {
            Layout.fillWidth: true
            Layout.preferredHeight: 110
            values: curve.values
            lineColor: curve.tone
            invert: curve.invert
            reference: curve.reference
            format: curve.format
            leftLabel: "0:00"
            rightLabel: page.clock(page.total)
        }
    }

    Curve {
        title: I18n.tr("activity.hrCurve")
        values: page.curves.hr || []
        tone: Theme.colorCoral
        reference: page.has(page.s.hr) ? page.s.hr : NaN
    }
    Curve {
        title: page.onFoot ? I18n.tr("activity.paceCurve") : I18n.tr("activity.speedCurve")
        // Allure en secondes au km (rapide en haut) ; vitesse en km/h.
        values: (page.curves.speed || []).map(v => v === null || v === undefined ? null
                                               : page.onFoot ? (v > 0.5 ? 1000 / v : null) : v * 3.6)
        invert: page.onFoot
        tone: Theme.colorCyan
        format: page.onFoot ? (v) => page.clock(v) : (v) => Math.round(v).toString()
    }
    Curve {
        title: I18n.tr("activity.elevationCurve")
        values: page.curves.elevation || []
        tone: Theme.colorSuccess
    }
    Curve {
        title: I18n.tr("activity.cadenceCurve")
        values: page.curves.cadence || []
        tone: Theme.colorAltBlue
    }
    Curve {
        title: I18n.tr("activity.powerCurve")
        values: page.curves.power || []
        tone: Theme.colorAmber
    }

    // ── Zones cardiaques ─────────────────────────────────────────
    SectionTitle {
        visible: zones.count > 0
        text: I18n.tr("activity.zones")
    }
    Repeater {
        id: zones
        model: page.a ? (page.a.zones || []).filter(z => z.seconds > 0 || z.zone > 0) : []
        readonly property real most: Math.max(1, ...(page.a ? (page.a.zones || []).map(z => z.seconds || 0) : [1]))
        delegate: RowLayout {
            id: zoneRow
            required property var modelData
            Layout.fillWidth: true
            spacing: 10
            Text {
                Layout.preferredWidth: 72
                text: "Z" + zoneRow.modelData.zone + (page.has(zoneRow.modelData.low) ? "  ≥" + zoneRow.modelData.low : "")
                font.family: "Inter"
                font.pixelSize: Theme.fontSmall
                color: Theme.textSecondary
            }
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 10
                Rectangle {
                    width: parent.width * (zoneRow.modelData.seconds || 0) / zones.most
                    height: parent.height
                    radius: 3
                    color: Qt.alpha(Theme.colorCoral, 0.35 + 0.13 * Math.min(5, zoneRow.modelData.zone || 1))
                }
            }
            Text {
                Layout.preferredWidth: 48
                horizontalAlignment: Text.AlignRight
                text: page.clock(zoneRow.modelData.seconds)
                font.family: "Inter"
                font.pixelSize: Theme.fontSmall
                color: Theme.textDim
            }
        }
    }

    // ── Tours ────────────────────────────────────────────────────
    SectionTitle {
        visible: laps.count > 1
        text: I18n.tr("activity.laps")
    }
    Repeater {
        id: laps
        model: page.a ? page.a.laps || [] : []
        delegate: RowLayout {
            id: lapRow
            required property var modelData
            required property int index
            Layout.fillWidth: true
            visible: laps.count > 1
            spacing: 10
            Text {
                Layout.preferredWidth: 22
                text: lapRow.index + 1
                font.family: "Inter"; font.pixelSize: Theme.fontSmall; color: Theme.textDim
            }
            Text {
                Layout.preferredWidth: 64
                text: page.has(lapRow.modelData.distance) ? page.num(lapRow.modelData.distance / 1000, 2) + " km" : ""
                font.family: "Inter"; font.pixelSize: Theme.fontBody; color: Theme.textPrimary
            }
            Text {
                Layout.preferredWidth: 56
                text: page.clock(lapRow.modelData.duration)
                font.family: "Inter"; font.pixelSize: Theme.fontBody; color: Theme.textPrimary
            }
            Text {
                Layout.fillWidth: true
                text: page.speedText(lapRow.modelData.speed)
                font.family: "Inter"; font.pixelSize: Theme.fontBody; color: Theme.textSecondary
            }
            Text {
                text: page.has(lapRow.modelData.hr) ? page.num(lapRow.modelData.hr) + " bpm" : ""
                font.family: "Inter"; font.pixelSize: Theme.fontSmall; color: Theme.textDim
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: Garmin.activityLoading && page.a === null
        text: I18n.tr("health.loading")
        font.family: "Inter"
        font.pixelSize: Theme.fontBody
        color: Theme.textDim
    }
}
