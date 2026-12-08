import QtQuick
import Quickshell
import qs.modules.services

FloatingWindow {
    id: managedWindow

    property string targetScreenName: ""
    property int targetWorkspaceId: 0
    property var clientsBeforeMapping: []

    signal placed()

    function screenByName(name) {
        if (!name)
            return null;
        for (let i = 0; i < Quickshell.screens.length; i++) {
            if (Quickshell.screens[i].name === name)
                return Quickshell.screens[i];
        }
        return null;
    }

    function preparePlacement() {
        clientsBeforeMapping = (Compositor.clients.values || []).map(client => client.nativeToplevel);
        const targetScreen = screenByName(targetScreenName || Compositor.focusedMonitor?.name || "");
        if (targetScreen)
            managedWindow.screen = targetScreen;
        placementTimer.attempts = 0;
        placementTimer.restart();
    }

    function stopPlacement() {
        placementTimer.stop();
    }

    function placeOnTargetWorkspace() {
        const specialName = Compositor.focusedMonitor?.activeSpecialWorkspace?.name || "";
        const specialTarget = specialName ? (specialName.startsWith("special:") ? specialName : "special:" + specialName) : "";
        const targetWorkspace = specialTarget || managedWindow.targetWorkspaceId || Compositor.focusedMonitor?.activeWorkspace?.id || Compositor.focusedWorkspace?.id || 0;
        if (!targetWorkspace)
            return false;

        const clients = Compositor.clients.values || [];
        for (let i = 0; i < clients.length; i++) {
            const client = clients[i];
            if (client.title === managedWindow.title && !clientsBeforeMapping.includes(client.nativeToplevel)) {
                const currentWorkspace = specialTarget ? (client.workspace?.name || "") : client.workspace?.id;
                if (currentWorkspace !== targetWorkspace)
                    Compositor.dispatch(`movetoworkspacesilent ${targetWorkspace}, address:${client.address}`);
                Compositor.dispatch(`focuswindow address:${client.address}`);
                managedWindow.placed();
                return true;
            }
        }
        return false;
    }

    Timer {
        id: placementTimer
        interval: 100
        repeat: true
        property int attempts: 0
        onTriggered: {
            attempts++;
            if (!managedWindow.visible || managedWindow.placeOnTargetWorkspace() || attempts >= 20)
                stop();
        }
    }

    Component.onDestruction: placementTimer.stop()
}
