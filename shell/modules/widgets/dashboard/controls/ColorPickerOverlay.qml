pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.theme

Item {
    id: overlay

    property bool active: false
    property real sideMargin: 0
    property var colorNames: []
    property string currentColor: ""
    property string dialogTitle: ""
    property var _callback: null

    function open(names, current, title, callback) {
        colorNames = names;
        currentColor = current !== undefined && current !== null ? current.toString() : "";
        dialogTitle = title ? title.toString() : "";
        _callback = callback;
        active = true;
    }

    function close() {
        active = false;
        _callback = null;
    }

    anchors.fill: parent
    clip: true
    enabled: active
    opacity: active ? 1 : 0

    transform: Translate {
        x: overlay.active ? 0 : 30

        Behavior on x {
            enabled: Styling.animDuration > 0
            NumberAnimation {
                duration: Styling.animDuration / 2
                easing.type: Easing.OutQuart
            }
        }
    }

    Behavior on opacity {
        enabled: Styling.animDuration > 0
        NumberAnimation {
            duration: Styling.animDuration / 2
            easing.type: Easing.OutQuart
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: overlay.active
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onPressed: event => event.accepted = true
        onReleased: event => event.accepted = true
        onWheel: event => event.accepted = true
    }

    Loader {
        anchors.fill: parent
        active: overlay.active || overlay.opacity > 0

        sourceComponent: ColorPickerView {
            anchors.fill: parent
            anchors.leftMargin: overlay.sideMargin
            anchors.rightMargin: overlay.sideMargin
            colorNames: overlay.colorNames
            currentColor: overlay.currentColor
            dialogTitle: overlay.dialogTitle

            onColorSelected: color => {
                if (overlay._callback)
                    overlay._callback(color);
                overlay.currentColor = color;
            }
            onClosed: overlay.close()
        }
    }
}
