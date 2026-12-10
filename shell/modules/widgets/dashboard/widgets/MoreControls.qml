import QtQuick
import QtQuick.Layouts
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

StyledRect {
    id: root
    variant: "pane"
    radius: Styling.radius(4)
    implicitHeight: columnLayout.implicitHeight + 8

    readonly property var activeSinkChain: KlangService.connected ? Audio.nodeDspChain(Audio.sink) : []
    readonly property string activeSinkTarget: KlangService.connected ? Audio.nodeDspTarget(Audio.sink) : ""
    readonly property bool sinkDspActive: activeSinkChain.length > 0 && !KlangService.isChainBypassed(activeSinkChain)

    onVisibleChanged: {
        if (visible && KlangService.connected)
            KlangService.refreshAll();
    }

    Behavior on implicitHeight {
        enabled: Styling.animDuration > 0
        NumberAnimation {
            duration: Styling.animDuration
            easing.type: Easing.OutCubic
        }
    }

    ColumnLayout {
        id: columnLayout
        anchors.fill: parent
        anchors.margins: 4
        spacing: 4

        StyledRect {
            variant: "internalbg"
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: buttonRow.implicitWidth + 8
            implicitHeight: buttonRow.implicitHeight + 8
            radius: Styling.radius(0)

            RowLayout {
                id: buttonRow
                anchors.centerIn: parent
                spacing: 4

                ControlButton {
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    iconName: Notifications.silent ? Icons.bellZ : Icons.bell
                    isActive: Notifications.silent
                    tooltipText: Notifications.silent ? "Do Not Disturb: On" : "Do Not Disturb: Off"
                    onClicked: Notifications.silent = !Notifications.silent
                }

                ControlButton {
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    iconName: PowerProfile.getProfileIcon(PowerProfile.currentProfile)
                    isActive: PowerProfile.currentProfile !== "balanced"
                    tooltipText: "Power: " + PowerProfile.getProfileDisplayName(PowerProfile.currentProfile)
                    onClicked: {
                        const profiles = PowerProfile.availableProfiles;
                        const next = (profiles.indexOf(PowerProfile.currentProfile) + 1) % profiles.length;
                        PowerProfile.setProfile(profiles[next]);
                    }
                }

                ControlButton {
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    iconName: Icons.wallpapers
                    isActive: WallpaperSlideshowService.enabled
                    tooltipText: WallpaperSlideshowService.enabled ? "Slideshow: On" : "Slideshow: Off"
                    onClicked: WallpaperSlideshowService.toggle()
                    onRightClicked: WallpaperSlideshowService.next()
                    onLongPressed: WallpaperSlideshowService.next()
                }

                ControlButton {
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    iconName: Icons.circleHalf
                    isActive: AutoThemeService.enabled
                    tooltipText: AutoThemeService.enabled ? "Auto Theme: On" : "Auto Theme: Off"
                    onClicked: AutoThemeService.toggle()
                }

                ControlButton {
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    iconName: Icons.faders
                    isActive: KlangService.connected && (root.activeSinkChain.length > 0 ? root.sinkDspActive : true)
                    tooltipText: {
                        if (KlangService.connected) {
                            if (root.activeSinkChain.length > 0)
                                return root.sinkDspActive ? "Klang DSP: Active (right-click for console)" : "Klang DSP: Bypassed (right-click for console)";
                            return "Klang: Connected" + (KlangService.activeProfile ? " (" + KlangService.activeProfile + ")" : "");
                        }
                        return "Klang: Offline (click to reconnect, right-click for console)";
                    }
                    onClicked: {
                        if (KlangService.connected) {
                            if (root.activeSinkChain.length > 0 && root.activeSinkTarget)
                                KlangService.setDspBypass(root.activeSinkTarget, null, "toggle");
                            else
                                KlangService.openGui();
                        } else {
                            KlangService.connectNow();
                        }
                    }
                    onRightClicked: KlangService.openGui()
                    onLongPressed: KlangService.openGui()
                }
            }
        }

        // Klang profile pills when klangd is connected
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            Layout.bottomMargin: visible ? 4 : 0
            spacing: 4
            visible: KlangService.connected && KlangService.profiles.length > 0

            Repeater {
                model: KlangService.profiles

                StyledRect {
                    id: klangProfilePill
                    required property var modelData
                    readonly property bool active: Boolean(modelData.active)

                    variant: active ? "primary" : (klangProfileMa.containsMouse ? "focus" : "common")
                    radius: Styling.radius(0)
                    implicitWidth: klangProfileLabel.implicitWidth + 16
                    implicitHeight: 26

                    Text {
                        id: klangProfileLabel
                        anchors.centerIn: parent
                        text: klangProfilePill.modelData.name
                        textFormat: Text.PlainText
                        font.family: Config.theme.font
                        font.pixelSize: Styling.fontSize(-2)
                        font.weight: klangProfilePill.active ? Font.Bold : Font.Normal
                        color: klangProfilePill.active ? Styling.srItem("primary") : Colors.overBackground
                    }

                    MouseArea {
                        id: klangProfileMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: KlangService.loadProfile(klangProfilePill.modelData.name)
                    }
                }
            }
        }
    }
}
