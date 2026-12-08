import QtQuick
import Quickshell
import qs.modules.widgets.dashboard.controls
import qs.modules.components
import qs.modules.globals
import qs.modules.services
import qs.modules.theme

ManagedFloatingWindow {
    id: settingsWindow

    implicitWidth: 1000
    implicitHeight: 760
    title: "Pangu Settings"
    property bool initialized: false
    visible: initialized && GlobalStates.settingsWindowVisible
    targetScreenName: GlobalStates.settingsTargetScreenName
    targetWorkspaceId: GlobalStates.settingsTargetWorkspaceId

    color: "transparent"

    onPlaced: settingsTab.focusSearchInput()

    StyledRect {
        anchors.fill: parent
        variant: "bg"
        radius: 0

        SettingsTab {
            id: settingsTab
            anchors.fill: parent
            anchors.margins: 16
        }
    }

    Component.onCompleted: {
        initialized = true;
        if (GlobalStates.settingsWindowVisible) {
            preparePlacement();
        }
    }

    onVisibleChanged: {
        if (!initialized)
            return;
        if (visible) {
            preparePlacement();
        } else {
            stopPlacement();
            GlobalStates.discardThemeChanges();
            GlobalStates.discardShellChanges();
            GlobalStates.discardCompositorChanges();
        }
    }

    onClosed: GlobalStates.settingsWindowVisible = false

    Component.onDestruction: {
        stopPlacement();
        GlobalStates.discardThemeChanges();
        GlobalStates.discardShellChanges();
        GlobalStates.discardCompositorChanges();
    }
}
