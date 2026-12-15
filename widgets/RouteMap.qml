import QtQuick
import "../services"

pragma ComponentBehavior: Bound

// Le parcours d'une activité, sans fond de carte : le tracé GPS seul, coloré
// selon la vitesse (lent → rapide), le départ en plein, l'arrivée en anneau.
//
//        ╭──╮
//       ╭╯  ╰──╮
//       │      ╰╮
//       ●───────◯
//
// `lat`, `lon` : en degrés, un point par échantillon (null : pas de fix, le
// tracé s'interrompt) ; `speed` : en m/s sur les mêmes points (facultatif).
// La projection est équirectangulaire, corrigée par cos(latitude) : à
// l'échelle d'une sortie, les proportions sont justes.
Item {
    id: map

    property var lat: []
    property var lon: []
    property var speed: []
    property color slowColor: Theme.colorAltBlue
    property color fastColor: Theme.colorCoral

    implicitHeight: 200

    readonly property var points: {
        var la = map.lat || [], lo = map.lon || [], out = [];
        var n = Math.min(la.length, lo.length);
        for (var i = 0; i < n; i++) {
            var a = la[i], b = lo[i];
            // Garmin écrit parfois 0,0 avant le premier fix.
            if (a === null || b === null || a === undefined || b === undefined
                    || !isFinite(a) || !isFinite(b) || (a === 0 && b === 0))
                out.push(null);
            else
                out.push([a, b, i]);
        }
        return out;
    }
    readonly property bool usable: map.points.filter(p => p).length > 1

    onPointsChanged: canvas.requestPaint()
    onSpeedChanged: canvas.requestPaint()
    onSlowColorChanged: canvas.requestPaint()
    onFastColorChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        onPaint: {
            var ctx = getContext("2d");
            if (!ctx)
                return;
            ctx.reset();
            var pts = map.points.filter(p => p);
            if (pts.length < 2 || width <= 0 || height <= 0)
                return;

            // L'emprise, puis l'échelle qui la fait tenir, centrée.
            var minLat = Infinity, maxLat = -Infinity, minLon = Infinity, maxLon = -Infinity;
            pts.forEach(function (p) {
                minLat = Math.min(minLat, p[0]); maxLat = Math.max(maxLat, p[0]);
                minLon = Math.min(minLon, p[1]); maxLon = Math.max(maxLon, p[1]);
            });
            var k = Math.cos((minLat + maxLat) / 2 * Math.PI / 180);
            var spanX = Math.max(1e-9, (maxLon - minLon) * k);
            var spanY = Math.max(1e-9, maxLat - minLat);
            var margin = 10;
            var scale = Math.min((width - 2 * margin) / spanX, (height - 2 * margin) / spanY);
            var ox = (width - spanX * scale) / 2, oy = (height - spanY * scale) / 2;
            function xy(p) {
                return [ox + (p[1] - minLon) * k * scale, oy + (maxLat - p[0]) * scale];
            }

            // La vitesse ramenée à 0…1, entre ses 5e et 95e centiles pour
            // qu'un arrêt ou un pic de GPS n'écrase pas le reste.
            var sp = map.speed || [];
            var known = sp.filter(v => v !== null && v !== undefined && isFinite(v) && v > 0.3)
                          .sort((a, b) => a - b);
            var lo = known.length ? known[Math.floor(known.length * 0.05)] : 0;
            var hi = known.length ? known[Math.floor((known.length - 1) * 0.95)] : 0;
            function tone(i) {
                var v = sp[i];
                var t = hi > lo && v !== null && v !== undefined && isFinite(v)
                        ? Math.max(0, Math.min(1, (v - lo) / (hi - lo))) : 0.5;
                var a = map.slowColor, b = map.fastColor;
                return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
            }

            ctx.lineWidth = 2.4;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            // Un halo sombre sous tout le tracé, pour qu'il se lise sur le verre.
            ctx.strokeStyle = Qt.rgba(0, 0, 0, 0.25);
            ctx.lineWidth = 5;
            ctx.beginPath();
            var prev = null;
            map.points.forEach(function (p) {
                if (!p) { prev = null; return; }
                var q = xy(p);
                if (prev) ctx.lineTo(q[0], q[1]); else ctx.moveTo(q[0], q[1]);
                prev = q;
            });
            ctx.stroke();

            // Puis le tracé, segment par segment, à la couleur de sa vitesse.
            ctx.lineWidth = 2.4;
            prev = null;
            map.points.forEach(function (p) {
                if (!p) { prev = null; return; }
                var q = xy(p);
                if (prev) {
                    ctx.strokeStyle = tone(p[2]);
                    ctx.beginPath();
                    ctx.moveTo(prev[0], prev[1]);
                    ctx.lineTo(q[0], q[1]);
                    ctx.stroke();
                }
                prev = q;
            });

            // Le départ (plein) et l'arrivée (anneau).
            var s = xy(pts[0]), e = xy(pts[pts.length - 1]);
            ctx.lineWidth = 2;
            ctx.strokeStyle = Theme.textPrimary;
            ctx.fillStyle = Theme.colorSuccess;
            ctx.beginPath();
            ctx.arc(s[0], s[1], 4.5, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
            ctx.fillStyle = Qt.rgba(0, 0, 0, 0.35);
            ctx.beginPath();
            ctx.arc(e[0], e[1], 4.5, 0, Math.PI * 2);
            ctx.fill();
            ctx.stroke();
        }
    }
}
