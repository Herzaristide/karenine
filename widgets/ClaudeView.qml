pragma ComponentBehavior: Bound
import QtQuick
import "../services"

// La vue Claude du panneau de droite : une conversation Claude Code
// (ClaudeConversation), qu'on lit et où l'on écrit comme dans Claude
// Desktop. Les sessions se choisissent dans la barre des sessions, au bord
// droit de l'écran (panels/SessionBar.qml) ; sans session choisie, c'est
// l'accueil (ClaudeHome) : une nouvelle session, dans le dossier qu'on
// choisit, que le premier message démarre.
//
// Ouvert au clavier, le champ le prend. Alt+← / Alt+→ passent d'un volet
// de la session à l'autre (conversation, changements, sorties, tâches).
// Alt+↑ / Alt+↓ passent, l'accueil en tête, à la session d'au-dessus ou d'en dessous, dans
// l'ordre de la barre des sessions.
Item {
    id: tab

    Component.onCompleted: {
        Places.refresh();
        if (!ClaudeChat.open)
            ClaudeChat.home();
    }

    // Les dossiers récents arrivent après l'accueil : s'il est encore dans
    // le dossier personnel faute de mieux, intact, il passe au premier.
    Connections {
        target: Places
        function onProjectsChanged() {
            if (ClaudeChat.isNew && ClaudeChat.homeDir === Places.home && ClaudeChat.draft === ""
                    && Places.projects.length > 0 && ClaudeChat.items.count === 0) {
                ClaudeChat.homeDir = "";
                ClaudeChat.home();
            }
        }
    }

    // Le panneau ouvert au clavier (SidePanel.focusView) : le champ de la
    // conversation.
    function takeKeyboard() {
        if (conversation.visible)
            conversation.takeKeyboard();
        else
            tab.forceActiveFocus();
    }

    ClaudeConversation {
        id: conversation
        anchors.fill: parent
        visible: ClaudeChat.open
    }

    Shortcut {
        sequences: ["Alt+Left"]
        enabled: tab.visible && conversation.visible
        onActivated: conversation.stepPane(-1)
    }
    Shortcut {
        sequences: ["Alt+Right"]
        enabled: tab.visible && conversation.visible
        onActivated: conversation.stepPane(1)
    }
    Shortcut {
        sequences: ["Alt+Up"]
        enabled: tab.visible
        onActivated: ClaudeSessions.step(-1)
    }
    Shortcut {
        sequences: ["Alt+Down"]
        enabled: tab.visible
        onActivated: ClaudeSessions.step(1)
    }
}
