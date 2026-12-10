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
    property bool isOutput: true
    property bool isSelected: false

    readonly property bool isVirtual: Audio.isKlangVirtual(root.node)
    readonly property string dspTarget: Audio.nodeDspTarget(root.node)
    readonly property var dspChain: Audio.nodeDspChain(root.node)
    readonly property bool hasDsp: dspChain.length > 0
    readonly property bool dspActive: hasDsp && !KlangService.isChainBypassed(dspChain)
    readonly property real meterLevel: root.node ? KlangTelemetryService.levelFor(root.node.id) : 0

    implicitHeight: 40
    implicitWidth: parent?.width ?? 300

    PwObjectTracker {
        objects: [root.node]
    }

    StyledRect {
        anchors.fill: parent
        variant: root.isSelected ? "primary" : (mouseArea.containsMouse ? "focus" : "common")
        radius: root.isSelected ? Styling.radius(-4) : Styling.radius(4)
    }

    // Subtle live meter underline when telemetry is active for this node
    Rectangle {
        visible: KlangTelemetryService.connected && root.meterLevel > 0.005
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.bottomMargin: 2
        height: 2
        radius: 1
        color: "transparent"

        Rectangle {
            height: parent.height
            width: parent.width * Math.max(0, Math.min(1, root.meterLevel))
            radius: 1
            color: root.isSelected ? Styling.srItem("primary") : (root.meterLevel > 0.9 ? Colors.error : Colors.green)
            opacity: 0.75
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (root.isOutput) {
                Audio.setDefaultSink(root.node);
            } else {
                Audio.setDefaultSource(root.node);
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 8
        anchors.bottomMargin: 8
        spacing: 10

        Text {
            text: root.isOutput ? Icons.speakerHigh : Icons.mic
            font.family: Icons.font
            font.pixelSize: 18
            color: root.isSelected ? Styling.srItem("primary") : Colors.overBackground
        }

        Text {
            Layout.fillWidth: true
            text: Audio.friendlyDeviceName(root.node)
            textFormat: Text.PlainText
            font.family: Config.theme.font
            font.pixelSize: Config.theme.fontSize
            font.weight: root.isSelected ? Font.Bold : Font.Normal
            color: root.isSelected ? Styling.srItem("primary") : Colors.overBackground
            elide: Text.ElideRight
        }

        StyledRect {
            visible: root.isVirtual
            implicitWidth: virtualTag.implicitWidth + 10
            implicitHeight: 20
            radius: Styling.radius(-6)
            variant: root.isSelected ? "internalbg" : "focus"

            Text {
                id: virtualTag
                anchors.centerIn: parent
                text: "Virtual"
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-3)
                color: root.isSelected ? Colors.primary : Colors.overSurfaceVariant
            }
        }

        StyledRect {
            id: dspBadge
            visible: root.hasDsp
            implicitWidth: dspTag.implicitWidth + 12
            implicitHeight: 22
            radius: Styling.radius(-6)
            variant: root.dspActive ? (root.isSelected ? "internalbg" : "secondary") : "common"

            Text {
                id: dspTag
                anchors.centerIn: parent
                text: root.dspActive ? "DSP" : "DSP Off"
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-3)
                font.weight: Font.Bold
                color: root.dspActive ? (root.isSelected ? Colors.primary : dspBadge.item) : Colors.overSurfaceVariant
            }

            MouseArea {
                id: dspBadgeMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    mouse.accepted = true;
                    KlangService.setDspBypass(root.dspTarget, null, "toggle");
                }
            }

            StyledToolTip {
                show: dspBadgeMa.containsMouse
                tooltipText: root.dspActive ? "Bypass device DSP" : "Enable device DSP"
            }
        }

        Text {
            visible: root.isSelected
            text: Icons.accept
            font.family: Icons.font
            font.pixelSize: 16
            color: Styling.srItem("primary")
        }
    }
}
