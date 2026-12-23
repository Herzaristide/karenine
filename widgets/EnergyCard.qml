import QtQuick
import QtQuick.Layouts
import "../services"

// Le volet « énergie » de la barre, sous la batterie : son niveau exact
// en grand, ce qu'elle fait et le temps qui lui reste (pleine dans…,
// … restantes), puis la luminosité de l'écran. L'optimisation de la consommation est laissée au système : pas
// de profil à choisir ici.
ColumnLayout {
    id: root

    spacing: 8

    // Une durée lisible : « 45 min », « 2 h », « 2 h 15 min ».
    function duration(s) {
        var m = Math.round(s / 60);
        var h = Math.floor(m / 60);
        m = m % 60;
        if (h === 0)
            return I18n.tr("time.minutes", { n: Math.max(1, m) });
        if (m === 0)
            return I18n.tr("time.hours", { n: h });
        return I18n.tr("time.hours", { n: h }) + " " + I18n.tr("time.minutes", { n: m });
    }

    readonly property string doing: {
        switch (Battery.status) {
        case "Charging":
            return Battery.secondsLeft > 0 ? I18n.tr("battery.untilFull", { time: root.duration(Battery.secondsLeft) })
                                           : I18n.tr("battery.charging");
        case "Discharging":
            return Battery.secondsLeft > 0 ? I18n.tr("battery.untilEmpty", { time: root.duration(Battery.secondsLeft) })
                                           : I18n.tr("battery.estimating");
        case "Full":
            return I18n.tr("battery.full");
        case "Not charging":
            return I18n.tr("battery.notCharging");
        default:
            return "";
        }
    }

    // La batterie : l'icône à son niveau, le pourcentage exact en grand,
    // et dessous ce qu'elle fait, avec le temps qui lui reste.
    //
    //   ▭▮▮▮▯  87 %
    //          2 h 15 min restantes
    RowLayout {
        visible: Battery.present
        Layout.fillWidth: true
        spacing: 14

        BatteryGlyph {
            Layout.alignment: Qt.AlignVCenter
            iconSize: 40
            percent: Battery.percent
            charging: Battery.status === "Charging"
            low: Battery.percent <= Battery.lowAt
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Text {
                text: I18n.tr("common.percent", { n: Battery.percent })
                font.family: "Inter"
                font.pixelSize: 26
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: Battery.percent <= Battery.lowAt && Battery.status !== "Charging" ? Theme.colorDanger
                                                                                         : Theme.textPrimary
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: root.doing
                wrapMode: Text.Wrap
                font.family: "Inter"
                font.pixelSize: Theme.fontBody
                color: Theme.textSecondary
            }
        }
    }

    Text {
        visible: Brightness.present
        Layout.topMargin: Battery.present ? 6 : 0
        text: I18n.tr("settings.screen")
        font.family: "Inter"
        font.pixelSize: Theme.fontSmall
        font.weight: Font.DemiBold
        font.letterSpacing: 0.8
        font.capitalization: Font.AllUppercase
        color: Theme.textDim
    }

    PopSlider {
        visible: Brightness.present
        Layout.fillWidth: true
        icon: "brightness.svg"
        value: Brightness.level
        fill: Theme.accentColor
        onMoved: (v) => Brightness.set(v)
    }
}
