import QtQuick
import QtTest
import "pure"

TestCase {
    name: "Contrast"

    readonly property color ink: "#262421"
    readonly property color inkText: "#d9d2c5"
    readonly property color paper: "#ebe4d6"
    readonly property color paperText: "#2a2521"

    function test_ratio() {
        fuzzyCompare(Contrast.ratio(Qt.color("#000000"), Qt.color("#ffffff")), 21, 0.01);
        fuzzyCompare(Contrast.ratio(ink, ink), 1, 0.001);
    }
    function test_dim_becomes_readable() {
        var dark = Contrast.readable(Qt.color("#6b645a"), inkText, ink, 4.6);
        verify(Contrast.ratio(dark, ink) >= 4.6);
        verify(Contrast.ratio(dark, ink) < 5.2);
        var light = Contrast.readable(Qt.color("#a39887"), paperText, paper, 4.6);
        verify(Contrast.ratio(light, paper) >= 4.6);
        verify(Contrast.ratio(light, paper) < 5.2);
    }
    function test_readable_is_left_alone() {
        verify(Qt.colorEqual(Contrast.readable(inkText, Qt.color("#ffffff"), ink, 4.6), inkText));
    }
    function test_unreachable_gives_the_strong_one() {
        verify(Qt.colorEqual(Contrast.readable(Qt.color("#333333"), Qt.color("#444444"), ink, 7), "#444444"));
    }
}
