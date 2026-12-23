import QtQuick
import "../services"

pragma ComponentBehavior: Bound

// Une courbe avec ses repères, pour l'onglet Santé : la fréquence cardiaque
// du jour, l'historique de la VO2 max, les courbes d'une activité.
//
//   152 ┤      ╭╮
//       │ ╭──╮╭╯╰─╮      ╭─
//    48 ┤─╯  ╰╯   ╰──────╯   - - - repère (FC au repos…)
//       08:00               22:00
//
// `values` : des nombres, du plus ancien au plus récent ; null pour un trou
// (la courbe s'interrompt). L'échelle suit les valeurs, un peu élargie ;
// `invert` met les petites en haut (une allure : moins de minutes au km,
// c'est plus vite). `format` écrit les valeurs des repères.
Item {
    id: chart

    property var values: []
    property color lineColor: Theme.accentColor
    property real fillOpacity: 0.12
    property bool invert: false
    // Une ligne horizontale de repère (NaN : aucune).
    property real reference: NaN
    property string leftLabel: ""
    property string rightLabel: ""
    property var format: (v) => Math.round(v).toString()

    implicitHeight: 120

    readonly property var finite: (chart.values || []).filter(v => v !== null && v !== undefined && isFinite(v))
    readonly property real lo: {
        var m = chart.finite.length ? Math.min(...chart.finite) : 0;
        return isNaN(chart.reference) ? m : Math.min(m, chart.reference);
    }
    readonly property real hi: {
        var m = chart.finite.length ? Math.max(...chart.finite) : 1;
        return isNaN(chart.reference) ? m : Math.max(m, chart.reference);
    }
    readonly property real pad: Math.max((chart.hi - chart.lo) * 0.08, 0.5)
    readonly property real yMin: chart.lo - chart.pad
    readonly property real yMax: chart.hi + chart.pad
    readonly property int labelW: 34
    readonly property int axisH: chart.leftLabel !== "" || chart.rightLabel !== "" ? 16 : 0

    function yOf(v, h) {
        var t = (v - chart.yMin) / Math.max(1e-9, chart.yMax - chart.yMin);
        return chart.invert ? t * h : h - t * h;
    }

    // Les repères de l'échelle : le haut et le bas.
    Text {
        x: 0
        y: chart.invert ? plot.height - height : 0
        width: chart.labelW - 6
        horizontalAlignment: Text.AlignRight
        visible: chart.finite.length > 1
        text: chart.format(chart.hi)
        font.family: "Inter"
        font.pixelSize: Theme.fontLabel
        color: Theme.textDim
    }
    Text {
        x: 0
        y: chart.invert ? 0 : plot.height - height
        width: chart.labelW - 6
        horizontalAlignment: Text.AlignRight
        visible: chart.finite.length > 1
        text: chart.format(chart.lo)
        font.family: "Inter"
        font.pixelSize: Theme.fontLabel
        color: Theme.textDim
    }

    Canvas {
        id: plot
        x: chart.labelW
        width: chart.width - chart.labelW
        height: chart.height - chart.axisH

        Connections {
            target: chart
            function onValuesChanged() { plot.requestPaint(); }
            function onLineColorChanged() { plot.requestPaint(); }
            function onReferenceChanged() { plot.requestPaint(); }
        }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        onPaint: {
            var ctx = getContext("2d");
            if (!ctx)
                return;
            ctx.reset();
            var vals = chart.values || [];
            var n = vals.length;
            var w = width, h = height - 2;
            if (n < 2 || w <= 0)
                return;
            var step = w / (n - 1);
            var c = chart.lineColor;
            function rgba(a) {
                return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + ","
                       + Math.round(c.b * 255) + "," + a + ")";
            }

            // Le cadre : deux traits discrets, haut et bas.
            ctx.strokeStyle = Qt.rgba(Theme.textPrimary.r, Theme.textPrimary.g, Theme.textPrimary.b, 0.08);
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(0, 0.5); ctx.lineTo(w, 0.5);
            ctx.moveTo(0, h + 0.5); ctx.lineTo(w, h + 0.5);
            ctx.stroke();

            if (!isNaN(chart.reference)) {
                var ry = chart.yOf(chart.reference, h) + 1;
                ctx.setLineDash([4, 4]);
                ctx.strokeStyle = rgba(0.55);
                ctx.beginPath();
                ctx.moveTo(0, ry); ctx.lineTo(w, ry);
                ctx.stroke();
                ctx.setLineDash([]);
            }

            // Les morceaux sans trou, remplis puis tracés.
            var runs = [], run = [];
            for (var i = 0; i < n; i++) {
                var v = vals[i];
                if (v === null || v === undefined || !isFinite(v)) {
                    if (run.length) runs.push(run);
                    run = [];
                } else {
                    run.push([i * step, chart.yOf(v, h) + 1]);
                }
            }
            if (run.length) runs.push(run);
            var base = chart.invert ? 0 : h + 1;
            runs.forEach(function (r) {
                if (r.length === 1) {
                    ctx.fillStyle = rgba(1);
                    ctx.beginPath();
                    ctx.arc(r[0][0], r[0][1], 2, 0, Math.PI * 2);
                    ctx.fill();
                    return;
                }
                ctx.beginPath();
                ctx.moveTo(r[0][0], base);
                r.forEach(p => ctx.lineTo(p[0], p[1]));
                ctx.lineTo(r[r.length - 1][0], base);
                ctx.closePath();
                ctx.fillStyle = rgba(chart.fillOpacity);
                ctx.fill();
                ctx.beginPath();
                ctx.moveTo(r[0][0], r[0][1]);
                r.forEach(p => ctx.lineTo(p[0], p[1]));
                ctx.strokeStyle = rgba(1);
                ctx.lineWidth = 1.6;
                ctx.lineJoin = "round";
                ctx.stroke();
            });
        }
    }

    Text {
        x: chart.labelW
        anchors.bottom: parent.bottom
        visible: chart.axisH > 0
        text: chart.leftLabel
        font.family: "Inter"
        font.pixelSize: Theme.fontLabel
        color: Theme.textDim
    }
    Text {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        visible: chart.axisH > 0
        text: chart.rightLabel
        font.family: "Inter"
        font.pixelSize: Theme.fontLabel
        color: Theme.textDim
    }
}
