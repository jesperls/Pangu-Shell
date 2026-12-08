import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.modules.bar
import qs.modules.notch
import qs.modules.dock
import qs.modules.frame
import qs.modules.services
import qs.modules.globals
import qs.modules.components
import qs.config

PanelWindow {
    id: unifiedPanel

    required property ShellScreen targetScreen
    property string registeredScreenName: ""
    screen: targetScreen
    visible: targetScreen !== null

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"

    WlrLayershell.keyboardFocus: {
        if (notchContent.screenNotchOpen) {
            return WlrKeyboardFocus.Exclusive;
        }
        return WlrKeyboardFocus.None;
    }
    WlrLayershell.namespace: "pangu"
    WlrLayershell.layer: WlrLayer.Overlay
    exclusionMode: ExclusionMode.Ignore

    readonly property bool needsFullScreenInput: notchContent.screenNotchOpen || FocusGrabManager.hasGrabFor(targetScreen)

    readonly property bool barEnabled: {
        if (!targetScreen || !Config.barReady) return false;
        return Config.enabledForScreen(Config.bar.screenList, targetScreen.name);
    }

    readonly property bool dockEnabled: {
        if (!targetScreen || !Config.dockReady || !Config.dockPanelEnabled) return false;
        return Config.enabledForScreen(Config.dock.screenList, targetScreen.name);
    }

    readonly property string barPosition: barLoader.item?.barPosition ?? (Config.bar?.position ?? "top")
    readonly property bool barPinned: barLoader.item?.pinned ?? (Config.bar?.pinnedOnStartup ?? true)
    readonly property bool barHoverActive: barLoader.item?.hoverActive ?? false
    readonly property bool barReveal: barEnabled && (barLoader.item?.reveal ?? false)
    readonly property int barTargetWidth: barLoader.item?.barTargetWidth ?? 0
    readonly property int barTargetHeight: barLoader.item?.barTargetHeight ?? 0
    readonly property int barOuterMargin: barLoader.item?.baseOuterMargin ?? 0

    readonly property string dockPosition: dockLoader.item?.position ?? (Config.dock?.position ?? "bottom")
    readonly property bool dockPinned: dockLoader.item?.pinned ?? (Config.dock?.pinnedOnStartup ?? false)
    readonly property bool dockReveal: dockEnabled && (dockLoader.item?.reveal ?? false)
    readonly property int dockHeight: dockLoader.item ? (dockLoader.item.dockSize + dockLoader.item.totalMargin) : 0

    readonly property alias notchHoverActive: notchContent.hoverActive
    readonly property alias notchOpen: notchContent.screenNotchOpen
    readonly property alias notchReveal: notchContent.reveal

    readonly property bool pinned: barPinned
    readonly property bool reveal: barReveal
    readonly property bool hoverActive: barHoverActive

    readonly property bool hasFullscreenWindow: Compositor.hasFullscreenWindow(targetScreen)

    readonly property bool keepBarShadow: Config.bar.keepBarShadow ?? false
    readonly property bool keepBarBorder: Config.bar.keepBarBorder ?? false
    readonly property bool containBar: Config.bar.containBar && (Config.bar.frameEnabled ?? false)

    Component.onCompleted: {
        if (!targetScreen) return;
        registeredScreenName = targetScreen.name;
        Visibilities.registerBarPanel(screen.name, unifiedPanel);
        Visibilities.registerNotchPanel(screen.name, unifiedPanel);
        if (dockLoader.item)
            Visibilities.registerDockPanel(screen.name, dockLoader.item);
        Visibilities.registerNotch(screen.name, notchContent.notchContainerRef);
    }

    Component.onDestruction: {
        const name = registeredScreenName;
        if (!name) return;
        if (Visibilities.barPanels[name] === unifiedPanel) Visibilities.unregisterBarPanel(name);
        if (Visibilities.notchPanels[name] === unifiedPanel) Visibilities.unregisterNotchPanel(name);
        if (dockLoader.item && Visibilities.dockPanels[name] === dockLoader.item) Visibilities.unregisterDockPanel(name);
        if (Visibilities.notches[name] === notchContent.notchContainerRef) Visibilities.unregisterNotch(name);
    }

    Item {
        id: fullScreenMask
        anchors.fill: parent
    }

    mask: Region {
        item: unifiedPanel.needsFullScreenInput ? fullScreenMask : null
        regions: [
            Region {
                item: barLoader.item ? barLoader.item.barHitbox : null
            },
            Region {
                item: (barLoader.item && barLoader.item.splitActive) ? barLoader.item.barHitboxRight : null
            },
            Region {
                item: notchContent.notchHitbox
            },
            Region {
                item: dockLoader.item ? dockLoader.item.dockHitbox : null
            }
        ]
    }

    FocusGrab {
        id: focusGrab
        windows: [unifiedPanel]
        active: notchContent.screenNotchOpen

        onCleared: {
            Visibilities.setActiveModule("");
        }
    }

    IdleInhibitor {
        enabled: CaffeineService.inhibit
        window: unifiedPanel
    }

    MouseArea {
        id: backdropArea
        anchors.fill: parent
        visible: unifiedPanel.needsFullScreenInput
        z: -1

        onClicked: {
            FocusGrabManager.clearTopGrab(unifiedPanel.targetScreen);
        }
    }

    Item {
        id: visualContent
        anchors.fill: parent

        Loader {
            id: frameLoader
            anchors.fill: parent
            z: 1
            active: Config.bar?.frameEnabled ?? false
            sourceComponent: ScreenFrameContent {
                targetScreen: unifiedPanel.targetScreen
                hasFullscreenWindow: unifiedPanel.hasFullscreenWindow
            }
        }

        Loader {
            id: barLoader
            anchors.fill: parent
            z: 2
            active: unifiedPanel.barEnabled
            sourceComponent: BarContent {
                anchors.fill: parent
                screen: unifiedPanel.targetScreen
            }
        }

        Loader {
            id: dockLoader
            anchors.fill: parent
            z: 3
            active: unifiedPanel.dockEnabled
            onItemChanged: {
                const name = unifiedPanel.registeredScreenName || unifiedPanel.targetScreen?.name || "";
                if (!name) return;
                if (item)
                    Visibilities.registerDockPanel(name, item);
                else
                    Visibilities.unregisterDockPanel(name);
            }
            sourceComponent: DockContent {
                anchors.fill: parent
                screen: unifiedPanel.targetScreen
            }
        }

        NotchContent {
            id: notchContent
            anchors.fill: parent
            screen: unifiedPanel.targetScreen
            z: 4
        }

    }
}
