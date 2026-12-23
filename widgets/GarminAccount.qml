import QtQuick
import QtQuick.Layouts
import "../services"

// La connexion au compte Garmin (services/Garmin.qml), dans l'onglet Santé
// tant qu'aucun compte n'est connecté.
//
//   pas de compte   Ce que ça implique (API non officielle)
//                   [ adresse ] [ mot de passe ]          (Se connecter)
//   en cours        Connexion à Garmin…                    (Annuler)
//   code demandé    [ code reçu ]                          (Valider) (Annuler)
//
// Le mot de passe va à anna par son entrée standard, puis au formulaire de
// Garmin ; il n'est gardé nulle part. Le champ est vidé dès l'envoi.
ColumnLayout {
    id: account

    spacing: 8

    component Field: Rectangle {
        id: field
        property alias text: input.text
        property alias input: input
        property string placeholder: ""
        property bool secret: false
        signal accepted()

        Layout.fillWidth: true
        Layout.preferredHeight: 34
        radius: Theme.radiusSmall
        color: Qt.alpha(Theme.textPrimary, input.activeFocus ? 0.09 : 0.05)
        border.color: input.activeFocus ? Qt.alpha(Theme.glow(0), 0.5) : Theme.dividerColor
        border.width: 1

        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            font.family: "Inter"
            font.pixelSize: Theme.fontBody
            color: Theme.textPrimary
            echoMode: field.secret ? TextInput.Password : TextInput.Normal
            selectByMouse: true
            activeFocusOnTab: true
            clip: true
            onAccepted: field.accepted()
        }

        Text {
            anchors.fill: input
            verticalAlignment: Text.AlignVCenter
            visible: input.text === ""
            text: field.placeholder
            font.family: "Inter"
            font.pixelSize: Theme.fontBody
            color: Theme.placeholderColor
            elide: Text.ElideRight
        }
    }

    readonly property bool asking: Garmin.known && Garmin.problem === "" && !Garmin.connected
                                   && (Garmin.loginState === "" || Garmin.loginState === "error")

    function submit() {
        if (email.text.trim() === "" || password.text === "")
            return;
        Garmin.login(email.text, password.text);
        password.text = "";
    }

    function submitCode() {
        if (code.text.trim() === "")
            return;
        Garmin.sendCode(code.text);
        code.text = "";
    }

    Text {
        Layout.fillWidth: true
        text: I18n.tr("garmin.title")
        font.family: "Inter"
        font.pixelSize: 15
        font.weight: Font.DemiBold
        color: Theme.textPrimary
    }

    Text {
        Layout.fillWidth: true
        visible: account.asking
        text: I18n.tr("garmin.hint")
        font.family: "Inter"
        font.pixelSize: Theme.fontSmall
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }

    // ── L'adresse et le mot de passe ─────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: account.asking

        Field {
            id: email
            Layout.preferredWidth: 3
            placeholder: I18n.tr("garmin.email")
            onAccepted: password.input.forceActiveFocus()
        }
        Field {
            id: password
            Layout.preferredWidth: 2
            secret: true
            placeholder: I18n.tr("garmin.password")
            onAccepted: account.submit()
        }
        GlassButton {
            accent: true
            text: I18n.tr("garmin.connect")
            onClicked: account.submit()
        }
    }

    // ── En cours ─────────────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: Garmin.loginState === "busy"

        Text {
            Layout.fillWidth: true
            text: I18n.tr("garmin.busy")
            font.family: "Inter"
            font.pixelSize: Theme.fontBody
            color: Theme.textPrimary
        }
        GlassButton {
            text: I18n.tr("common.cancel")
            onClicked: Garmin.cancelLogin()
        }
    }

    // ── Le code à deux facteurs ──────────────────────────────────
    Text {
        Layout.fillWidth: true
        visible: Garmin.loginState === "mfa"
        text: I18n.tr("garmin.mfaHint")
        font.family: "Inter"
        font.pixelSize: Theme.fontSmall
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: Garmin.loginState === "mfa"
        onVisibleChanged: if (visible) code.input.forceActiveFocus()

        Field {
            id: code
            placeholder: I18n.tr("garmin.code")
            onAccepted: account.submitCode()
        }
        GlassButton {
            accent: true
            text: I18n.tr("garmin.validate")
            onClicked: account.submitCode()
        }
        GlassButton {
            text: I18n.tr("common.cancel")
            onClicked: Garmin.cancelLogin()
        }
    }

    // ── Ce qui se passe ──────────────────────────────────────────
    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: Garmin.problem !== "" ? Garmin.problem
            : Garmin.loginState === "error" ? Garmin.loginError
            : ""
        font.family: "Inter"
        font.pixelSize: Theme.fontSmall
        color: Theme.colorDanger
        wrapMode: Text.Wrap
    }
}
