pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.theme
import qs.modules.components
import qs.config

StyledRect {
    id: pill

    property string label: ""
    property string icon: ""
    property bool selected: false
    property bool hovered: false
    signal activated()

    variant: selected ? "primary" : (hovered ? "focus" : "common")
    radius: Styling.radius(-2)
    implicitHeight: 32
    implicitWidth: Math.max(44, pillRow.implicitWidth + 18)
    opacity: enabled ? 1.0 : 0.45

    Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: pill.icon !== ""
            text: pill.icon
            font.family: Icons.font
            font.pixelSize: 15
            color: pill.item
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: pill.label
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-1)
            font.weight: pill.selected ? Font.Bold : Font.Normal
            color: pill.item
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: pill.enabled
        hoverEnabled: true
        cursorShape: pill.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onEntered: pill.hovered = true
        onExited: pill.hovered = false
        onClicked: pill.activated()
    }
}
