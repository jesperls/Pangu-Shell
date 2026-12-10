pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

Item {
    id: root

    required property PwNode node
    property string icon: ""
    property bool isMainDevice: false
    property bool isOutput: true
    property bool showRoutePicker: false

    implicitHeight: entryColumn.implicitHeight
    implicitWidth: parent?.width ?? 300

    PwObjectTracker {
        objects: [root.node]
    }

    readonly property bool isMuted: root.node?.audio?.muted ?? false
    readonly property real volume: root.node?.audio?.volume ?? 0
    readonly property bool canRoute: !root.isMainDevice && KlangService.connected && root.node !== null
    readonly property string routedLabel: root.canRoute ? Audio.appRoutingLabel(root.node) : ""
    readonly property real meterLevel: root.node ? KlangTelemetryService.levelFor(root.node.id) : 0

    ColumnLayout {
        id: entryColumn
        width: parent.width
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Button {
                id: muteButton
                flat: true
                implicitWidth: 32
                implicitHeight: 32
                Layout.preferredWidth: 32
                Layout.maximumWidth: 32
                Layout.fillWidth: false

                background: StyledRect {
                    variant: muteButton.hovered ? "focus" : "common"
                    radius: Styling.radius(4)
                }

                contentItem: Item {
                    Text {
                        anchors.centerIn: parent
                        text: {
                            if (root.isMuted)
                                return Icons.speakerSlash;
                            if (root.icon)
                                return root.icon;
                            return Icons.speakerHigh;
                        }
                        font.family: Icons.font
                        font.pixelSize: 16
                        color: root.isMuted ? Colors.error : Colors.overBackground

                        Behavior on color {
                            enabled: Styling.animDuration > 0
                            ColorAnimation {
                                duration: Styling.animDuration / 2
                            }
                        }
                    }
                }

                onClicked: Audio.toggleNodeMuted(root.node)

                StyledToolTip {
                    show: muteButton.hovered
                    tooltipText: root.isMuted ? "Unmute" : "Mute"
                }
            }

            StyledSlider {
                id: volumeSlider
                Layout.fillWidth: true
                Layout.preferredHeight: 20
                value: Math.min(1, root.volume / Audio.hardMaxValue)
                scroll: false
                tooltipText: `${Math.round(effectiveValue * Audio.hardMaxValue * 100)}%`
                progressColor: {
                    if (root.isMuted)
                        return Colors.outline;
                    if (Audio.protectionTriggered && root.isMainDevice)
                        return Colors.warning;
                    return Styling.srItem("overprimary");
                }

                onMoved: newValue => {
                    if (root.node?.audio) {
                        Audio.setNodeVolume(root.node, newValue * Audio.hardMaxValue);
                    }
                }

                Behavior on progressColor {
                    enabled: Styling.animDuration > 0
                    ColorAnimation {
                        duration: Styling.animDuration / 2
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 2
            radius: 1
            color: Colors.surfaceContainerHighest
            visible: KlangTelemetryService.connected && root.meterLevel > 0.005

            Rectangle {
                height: parent.height
                width: parent.width * Math.max(0, Math.min(1, root.meterLevel))
                radius: 1
                color: root.meterLevel > 0.9 ? Colors.error : (root.meterLevel > 0.72 ? Colors.yellow : Colors.green)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: root.isMainDevice ? Audio.friendlyDeviceName(root.node) : Audio.appNodeDisplayName(root.node)
                textFormat: Text.PlainText
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-2)
                color: Colors.overSurfaceVariant
                elide: Text.ElideRight
                Layout.maximumWidth: 200
            }

            StyledRect {
                id: routeBtn
                visible: root.canRoute
                implicitWidth: routeRow.implicitWidth + 12
                implicitHeight: 20
                radius: Styling.radius(-6)
                variant: root.showRoutePicker ? "primary" : (routeMa.containsMouse ? "focus" : "common")

                Row {
                    id: routeRow
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        text: Icons.link
                        font.family: Icons.font
                        font.pixelSize: 10
                        color: routeBtn.item
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.routedLabel || "Route"
                        textFormat: Text.PlainText
                        font.family: Config.theme.font
                        font.pixelSize: Styling.fontSize(-3)
                        color: routeBtn.item
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: routeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.showRoutePicker = !root.showRoutePicker
                }

                StyledToolTip {
                    show: routeMa.containsMouse && !root.showRoutePicker
                    tooltipText: "Route app via Klang"
                }
            }

            Separator {
                Layout.fillWidth: true
            }

            Text {
                visible: Audio.protectionTriggered && root.isMainDevice
                text: Icons.shieldCheck
                font.family: Icons.font
                font.pixelSize: 12
                color: Colors.warning

                StyledToolTip {
                    show: parent.visible && protectionIndicatorMa.containsMouse
                    tooltipText: "Volume protection active"
                }

                MouseArea {
                    id: protectionIndicatorMa
                    anchors.fill: parent
                    hoverEnabled: true
                }
            }

            Text {
                text: `${Math.round(volumeSlider.effectiveValue * Audio.hardMaxValue * 100)}%`
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-2)
                color: Colors.overSurfaceVariant
                horizontalAlignment: Text.AlignRight
            }
        }

        Flow {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Layout.bottomMargin: 4
            spacing: 4
            visible: root.canRoute && root.showRoutePicker

            Repeater {
                model: root.showRoutePicker ? Audio.routingTargets(root.isOutput) : []

                delegate: StyledRect {
                    id: targetChip
                    required property var modelData
                    readonly property bool isCurrent: root.routedLabel === modelData.label

                    implicitWidth: targetChipText.implicitWidth + 14
                    implicitHeight: 24
                    radius: Styling.radius(-4)
                    variant: isCurrent ? "primary" : (targetChipMa.containsMouse ? "focus" : "internalbg")

                    Text {
                        id: targetChipText
                        anchors.centerIn: parent
                        text: targetChip.modelData.label + (targetChip.modelData.isVirtual ? " · V" : "")
                        textFormat: Text.PlainText
                        font.family: Config.theme.font
                        font.pixelSize: Styling.fontSize(-2)
                        font.weight: targetChip.isCurrent ? Font.Bold : Font.Normal
                        color: targetChip.item
                    }

                    MouseArea {
                        id: targetChipMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            const remember = mouse.button === Qt.RightButton;
                            KlangService.assignApp(root.node.id, targetChip.modelData.target, remember);
                            root.showRoutePicker = false;
                        }
                    }

                    StyledToolTip {
                        show: targetChipMa.containsMouse
                        tooltipText: "Click: route now · Right-click: route & remember rule"
                    }
                }
            }
        }
    }
}
