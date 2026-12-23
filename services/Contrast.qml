pragma Singleton
import QtQuick

// La lisibilité d'un texte sur son fond, au sens du WCAG : 4,5 pour 1 au
// moins pour un petit texte. La palette d'anna est réglable (et anna garde
// celle qu'on lui a laissée) : plutôt que d'y figer des gris assez clairs,
// le thème éclaircit ici ceux qui ne le sont pas.
QtObject {
    function _channel(c) {
        return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    }

    function luminance(color) {
        return 0.2126 * _channel(color.r) + 0.7152 * _channel(color.g) + 0.0722 * _channel(color.b);
    }

    // De 1 (invisible) à 21 (noir sur blanc).
    function ratio(a, b) {
        var la = luminance(a);
        var lb = luminance(b);
        return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
    }

    // `color`, rapproché de `strong` (le texte plein) juste ce qu'il faut pour
    // atteindre `min` sur `background` ; tel quel s'il y est déjà.
    function readable(color, strong, background, min) {
        for (var t = 0; t < 1; t += 0.04) {
            var c = Qt.rgba(color.r + (strong.r - color.r) * t,
                            color.g + (strong.g - color.g) * t,
                            color.b + (strong.b - color.b) * t, 1);
            if (ratio(c, background) >= min)
                return c;
        }
        return strong;
    }
}
