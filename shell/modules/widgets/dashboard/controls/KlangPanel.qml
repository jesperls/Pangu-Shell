pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.theme
import qs.modules.components
import qs.modules.services
import qs.config

Item {
    id: root

    property int maxContentWidth: 480
    readonly property int contentWidth: Math.min(width, maxContentWidth)
    readonly property real sideMargin: (width - contentWidth) / 2

    property bool _telemetryAcquired: false
    property string newVirtualName: ""
    property string newVirtualKind: "sink"
    property string statusMessage: ""
    property bool migratingEasyEffects: false

    function _syncTelemetry(active) {
        if (active === root._telemetryAcquired)
            return;
        root._telemetryAcquired = active;
        if (active)
            KlangTelemetryService.acquire();
        else
            KlangTelemetryService.release();
    }

    onVisibleChanged: {
        _syncTelemetry(visible);
        if (visible) {
            if (KlangService.connected)
                KlangService.refreshAll();
            else
                KlangService.connectNow();
        }
    }

    Component.onCompleted: {
        _syncTelemetry(visible);
        if (KlangService.connected)
            KlangService.refreshAll();
        else
            KlangService.connectNow();
    }

    Component.onDestruction: _syncTelemetry(false)

    readonly property var devicesWithFx: {
        if (!KlangService.connected)
            return [];
        const list = [];
        const seen = {};
        const addIfPresent = node => {
            if (!node || seen[node.name])
                return;
            const klangNode = KlangService.nodeByName(node.name) ?? KlangService.nodeById(node.id);
            if (!klangNode || (klangNode.kind !== "sink" && klangNode.kind !== "source"))
                return;
            seen[klangNode.name] = true;
            list.push(klangNode);
        };
        addIfPresent(Audio.sink);
        addIfPresent(Audio.source);
        for (const n of KlangService.nodes) {
            if ((n.kind === "sink" || n.kind === "source") && Array.isArray(n.dsp_chain) && n.dsp_chain.length > 0 && !seen[n.name]) {
                seen[n.name] = true;
                list.push(n);
            }
        }
        return list;
    }

    function _migrateFromEasyEffects() {
        if (root.migratingEasyEffects || !KlangService.connected)
            return;
        root.migratingEasyEffects = true;
        root.statusMessage = "Migrating EasyEffects presets...";
        // EasyEffects v8+ uses XDG_DATA_HOME/easyeffects; try it first before klangd's default XDG_CONFIG_HOME scan
        const dataPath = Paths.dataHome + "/easyeffects";
        KlangService.migrateEasyEffects(dataPath, "easyeffects", true, (err, res) => {
            if (!err && res) {
                root.migratingEasyEffects = false;
                const count = (res.migrated_presets || []).length;
                const devs = (res.mapped_devices || []).length;
                root.statusMessage = `Migrated ${count} presets, ${devs} device mappings into profile "${res.profile_name}"`;
                return;
            }
            KlangService.migrateEasyEffects("", "easyeffects", true, (fallbackErr, fallbackRes) => {
                root.migratingEasyEffects = false;
                if (fallbackErr) {
                    root.statusMessage = fallbackErr.message || "No EasyEffects presets found";
                } else {
                    const count = (fallbackRes.migrated_presets || []).length;
                    const devs = (fallbackRes.mapped_devices || []).length;
                    root.statusMessage = `Migrated ${count} presets, ${devs} device mappings into profile "${fallbackRes.profile_name}"`;
                }
            });
        });
    }

    Flickable {
        id: mainFlickable
        anchors.fill: parent
        contentHeight: mainColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: mainColumn
            width: mainFlickable.width
            spacing: 10

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: titlebar.height

                PanelTitlebar {
                    id: titlebar
                    width: root.contentWidth
                    anchors.horizontalCenter: parent.horizontalCenter
                    title: "Audio Engine"
                    statusText: {
                        if (!KlangService.connected)
                            return "klangd offline";
                        const rateKhz = ((KlangService.status?.sample_rate ?? 48000) / 1000).toFixed(0);
                        const lat = Number(KlangService.status?.latency_ms ?? 0).toFixed(1);
                        return `${rateKhz} kHz · ${lat} ms`;
                    }
                    statusColor: KlangService.connected ? Colors.primary : Colors.error

                    actions: [
                        {
                            icon: Icons.arrowCounterClockwise,
                            tooltip: KlangService.canUndo ? "Undo (" + (KlangService.history[KlangService.history.length - 1]?.label || "last action") + ")" : "Nothing to undo",
                            onClicked: function () {
                                KlangService.undo(1);
                            }
                        },
                        {
                            icon: Icons.popOpen,
                            tooltip: "Open Klang Console",
                            onClicked: function () {
                                KlangService.openGui();
                            }
                        },
                        {
                            icon: Icons.sync,
                            tooltip: "Refresh",
                            onClicked: function () {
                                if (KlangService.connected)
                                    KlangService.refreshAll();
                                else
                                    KlangService.connectNow();
                            }
                        }
                    ]
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: contentCol.implicitHeight

                ColumnLayout {
                    id: contentCol
                    width: root.contentWidth
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 14

                    StyledRect {
                        Layout.fillWidth: true
                        implicitHeight: offlineCol.implicitHeight + 24
                        radius: Styling.radius(2)
                        variant: "common"
                        visible: !KlangService.connected

                        ColumnLayout {
                            id: offlineCol
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: "klangd daemon is not reachable"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(0)
                                font.weight: Font.DemiBold
                                color: Colors.overBackground
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Expected socket: " + KlangService.controlSocketPath
                                font.family: Config.theme.monoFont
                                font.pixelSize: Styling.fontSize(-2)
                                color: Colors.overSurfaceVariant
                                wrapMode: Text.WrapAnywhere
                            }

                            RowLayout {
                                spacing: 8

                                StyledRect {
                                    id: retryBtn
                                    implicitWidth: retryLbl.implicitWidth + 20
                                    implicitHeight: 32
                                    radius: Styling.radius(-4)
                                    variant: retryMa.containsMouse ? "primaryfocus" : "primary"

                                    Text {
                                        id: retryLbl
                                        anchors.centerIn: parent
                                        text: "Reconnect"
                                        font.family: Config.theme.font
                                        font.pixelSize: Styling.fontSize(-1)
                                        font.weight: Font.Medium
                                        color: retryBtn.item
                                    }

                                    MouseArea {
                                        id: retryMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: KlangService.connectNow()
                                    }
                                }

                                StyledRect {
                                    id: openGuiOfflineBtn
                                    implicitWidth: openGuiOfflineLbl.implicitWidth + 20
                                    implicitHeight: 32
                                    radius: Styling.radius(-4)
                                    variant: openGuiOfflineMa.containsMouse ? "focus" : "internalbg"

                                    Text {
                                        id: openGuiOfflineLbl
                                        anchors.centerIn: parent
                                        text: "Open Klang GUI"
                                        font.family: Config.theme.font
                                        font.pixelSize: Styling.fontSize(-1)
                                        color: openGuiOfflineBtn.item
                                    }

                                    MouseArea {
                                        id: openGuiOfflineMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: KlangService.openGui()
                                    }
                                }
                            }
                        }
                    }

                    // Legacy EasyEffects fallback when klangd is offline and EasyEffects is running
                    Loader {
                        Layout.fillWidth: true
                        Layout.preferredHeight: active && item ? item.implicitHeight : 0
                        active: !KlangService.connected && EasyEffectsService.available
                        source: "EasyEffectsPanel.qml"
                        onLoaded: if (item) item.maxContentWidth = root.maxContentWidth
                    }

                    // Profiles
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: KlangService.connected

                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: "Profiles"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                            }

                            Item { Layout.fillWidth: true }

                            StyledRect {
                                id: saveProfileBtn
                                visible: KlangService.activeProfile !== ""
                                implicitWidth: saveProfileRow.implicitWidth + 16
                                implicitHeight: 26
                                radius: Styling.radius(-4)
                                variant: saveProfileMa.containsMouse ? "focus" : "common"

                                Row {
                                    id: saveProfileRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Text {
                                        text: Icons.downloadSimple
                                        font.family: Icons.font
                                        font.pixelSize: 12
                                        color: saveProfileBtn.item
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: "Save " + KlangService.activeProfile
                                        font.family: Config.theme.font
                                        font.pixelSize: Styling.fontSize(-2)
                                        color: saveProfileBtn.item
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    id: saveProfileMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        KlangService.saveProfile(KlangService.activeProfile);
                                        root.statusMessage = `Saved profile "${KlangService.activeProfile}"`;
                                    }
                                }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: 6
                            visible: KlangService.profiles.length > 0

                            Repeater {
                                model: KlangService.profiles

                                delegate: StyledRect {
                                    id: profilePill
                                    required property var modelData
                                    readonly property bool isActive: Boolean(modelData.active)

                                    implicitWidth: profileRow.implicitWidth + 20
                                    implicitHeight: 30
                                    radius: isActive ? Styling.radius(-4) : Styling.radius(2)
                                    variant: isActive ? "primary" : (profileMa.containsMouse ? "focus" : "common")

                                    Row {
                                        id: profileRow
                                        anchors.centerIn: parent
                                        spacing: 6

                                        Text {
                                            visible: profilePill.isActive
                                            text: Icons.sparkle
                                            font.family: Icons.font
                                            font.pixelSize: 12
                                            color: profilePill.item
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            text: profilePill.modelData.name
                                            textFormat: Text.PlainText
                                            font.family: Config.theme.font
                                            font.pixelSize: Styling.fontSize(-1)
                                            font.weight: profilePill.isActive ? Font.Bold : Font.Normal
                                            color: profilePill.item
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    MouseArea {
                                        id: profileMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: KlangService.loadProfile(profilePill.modelData.name)
                                    }
                                }
                            }
                        }

                        Text {
                            visible: KlangService.profiles.length === 0
                            text: "No saved profiles yet."
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-2)
                            color: Colors.overSurfaceVariant
                        }
                    }

                    Separator {
                        Layout.fillWidth: true
                        visible: KlangService.connected
                    }

                    // Virtual Devices (Sinks & Sources)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: KlangService.connected

                        Text {
                            text: "Virtual Devices"
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            font.weight: Font.Medium
                            color: Colors.overSurfaceVariant
                        }

                        Repeater {
                            model: KlangService.virtualNodes

                            delegate: StyledRect {
                                id: vcard
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: vcardCol.implicitHeight + 16
                                radius: Styling.radius(2)
                                variant: "common"

                                readonly property real meterLevel: modelData.node_id !== undefined && modelData.node_id !== null
                                    ? KlangTelemetryService.levelFor(modelData.node_id) : 0
                                readonly property real sliderNorm: {
                                    const vol = KlangService.dbToVolume(Number(modelData.gain_db ?? 0));
                                    return Math.max(0, Math.min(1, vol / Math.max(1.0, Audio.hardMaxValue)));
                                }
                                readonly property var chain: Array.isArray(modelData.dsp_chain) ? modelData.dsp_chain : []

                                ColumnLayout {
                                    id: vcardCol
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            text: vcard.modelData.kind === "source" ? Icons.mic : Icons.speakerHigh
                                            font.family: Icons.font
                                            font.pixelSize: 15
                                            color: vcard.modelData.muted ? Colors.error : Colors.primary
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: vcard.modelData.label || vcard.modelData.id
                                            textFormat: Text.PlainText
                                            font.family: Config.theme.font
                                            font.pixelSize: Styling.fontSize(-1)
                                            font.weight: Font.DemiBold
                                            color: Colors.overBackground
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: KlangService.formatDb(Number(vcard.modelData.gain_db ?? 0))
                                            font.family: Config.theme.monoFont
                                            font.pixelSize: Styling.fontSize(-2)
                                            color: Colors.overSurfaceVariant
                                        }

                                        StyledRect {
                                            id: vMuteBtn
                                            implicitWidth: 26
                                            implicitHeight: 24
                                            radius: Styling.radius(-4)
                                            variant: vcard.modelData.muted ? "error" : (vMuteMa.containsMouse ? "focus" : "internalbg")

                                            Text {
                                                anchors.centerIn: parent
                                                text: "M"
                                                font.family: Config.theme.font
                                                font.pixelSize: Styling.fontSize(-2)
                                                font.weight: Font.Bold
                                                color: vMuteBtn.item
                                            }

                                            MouseArea {
                                                id: vMuteMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: KlangService.setMute(vcard.modelData.id, "toggle")
                                            }
                                        }

                                        StyledRect {
                                            id: vDelBtn
                                            implicitWidth: 26
                                            implicitHeight: 24
                                            radius: Styling.radius(-4)
                                            variant: vDelMa.containsMouse ? "error" : "internalbg"

                                            Text {
                                                anchors.centerIn: parent
                                                text: Icons.trash
                                                font.family: Icons.font
                                                font.pixelSize: 12
                                                color: vDelMa.containsMouse ? vDelBtn.item : Colors.overSurfaceVariant
                                            }

                                            MouseArea {
                                                id: vDelMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: KlangService.deleteVirtual(vcard.modelData.id)
                                            }
                                        }
                                    }

                                    StyledSlider {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 18
                                        value: vcard.sliderNorm
                                        scroll: false
                                        progressColor: vcard.modelData.muted ? Colors.outline : Styling.srItem("overprimary")
                                        onMoved: newVal => {
                                            const db = KlangService.volumeToDb(newVal * Audio.hardMaxValue, KlangService.maxGainDb);
                                            KlangService.setGain(vcard.modelData.id, db);
                                        }
                                    }

                                    // Live level meter from telemetry.sock
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 3
                                        radius: 1.5
                                        color: Colors.surfaceContainerHighest
                                        visible: KlangTelemetryService.connected

                                        Rectangle {
                                            height: parent.height
                                            width: parent.width * Math.max(0, Math.min(1, vcard.meterLevel))
                                            radius: parent.radius
                                            color: vcard.meterLevel > 0.9 ? Colors.error : (vcard.meterLevel > 0.72 ? Colors.yellow : Colors.green)
                                        }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        visible: vcard.chain.length > 0

                                        Repeater {
                                            model: vcard.chain

                                            delegate: StyledRect {
                                                id: vSlotChip
                                                required property var modelData
                                                readonly property bool active: !modelData.bypassed

                                                implicitWidth: vSlotText.implicitWidth + 14
                                                implicitHeight: 22
                                                radius: Styling.radius(-4)
                                                variant: active ? "primary" : (vSlotMa.containsMouse ? "focus" : "internalbg")

                                                Text {
                                                    id: vSlotText
                                                    anchors.centerIn: parent
                                                    text: KlangService.effectDisplayName(vSlotChip.modelData.effect)
                                                    font.family: Config.theme.font
                                                    font.pixelSize: Styling.fontSize(-2)
                                                    font.weight: vSlotChip.active ? Font.Bold : Font.Normal
                                                    color: vSlotChip.item
                                                }

                                                MouseArea {
                                                    id: vSlotMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: KlangService.setDspBypass(vcard.modelData.id, vSlotChip.modelData.slot_id, "toggle")
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Quick Virtual Device creator
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            StyledRect {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 32
                                radius: Styling.radius(-2)
                                variant: "common"

                                TextInput {
                                    id: virtualNameInput
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    font.family: Config.theme.font
                                    font.pixelSize: Styling.fontSize(-1)
                                    color: Colors.overBackground
                                    selectByMouse: true
                                    clip: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: root.newVirtualName
                                    onTextChanged: root.newVirtualName = text
                                    onAccepted: {
                                        const label = text.trim();
                                        if (label) {
                                            KlangService.createVirtual(KlangService.slugify(label), label, root.newVirtualKind, 2, null);
                                            text = "";
                                        }
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !virtualNameInput.text && !virtualNameInput.activeFocus
                                        text: "New virtual bus (e.g. Comms, Game)..."
                                        font: virtualNameInput.font
                                        color: Colors.overSurfaceVariant
                                    }
                                }
                            }

                            StyledRect {
                                id: kindToggleBtn
                                Layout.preferredHeight: 32
                                implicitWidth: kindLabel.implicitWidth + 16
                                radius: Styling.radius(-2)
                                variant: kindMa.containsMouse ? "focus" : "common"

                                Text {
                                    id: kindLabel
                                    anchors.centerIn: parent
                                    text: root.newVirtualKind === "sink" ? "Sink" : "Source"
                                    font.family: Config.theme.font
                                    font.pixelSize: Styling.fontSize(-2)
                                    color: kindToggleBtn.item
                                }

                                MouseArea {
                                    id: kindMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.newVirtualKind = root.newVirtualKind === "sink" ? "source" : "sink"
                                }
                            }

                            StyledRect {
                                id: addVirtualBtn
                                Layout.preferredHeight: 32
                                Layout.preferredWidth: 32
                                radius: Styling.radius(-2)
                                variant: addVirtualMa.containsMouse ? "primaryfocus" : "primary"

                                Text {
                                    anchors.centerIn: parent
                                    text: Icons.plus
                                    font.family: Icons.font
                                    font.pixelSize: 14
                                    color: addVirtualBtn.item
                                }

                                MouseArea {
                                    id: addVirtualMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const label = root.newVirtualName.trim();
                                        if (label) {
                                            KlangService.createVirtual(KlangService.slugify(label), label, root.newVirtualKind, 2, null);
                                            virtualNameInput.text = "";
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Separator {
                        Layout.fillWidth: true
                        visible: KlangService.connected && root.devicesWithFx.length > 0
                    }

                    // Hardware Device FX Chains
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: KlangService.connected && root.devicesWithFx.length > 0

                        Text {
                            text: "Device DSP Chains"
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            font.weight: Font.Medium
                            color: Colors.overSurfaceVariant
                        }

                        Repeater {
                            model: root.devicesWithFx

                            delegate: StyledRect {
                                id: devCard
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: devCol.implicitHeight + 16
                                radius: Styling.radius(2)
                                variant: "common"

                                readonly property var chain: Array.isArray(modelData.dsp_chain) ? modelData.dsp_chain : []
                                readonly property bool chainActive: chain.length > 0 && !KlangService.isChainBypassed(chain)
                                readonly property real meterLevel: KlangTelemetryService.levelFor(modelData.id)

                                ColumnLayout {
                                    id: devCol
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Text {
                                            text: devCard.modelData.kind === "source" ? Icons.mic : Icons.speakerHigh
                                            font.family: Icons.font
                                            font.pixelSize: 14
                                            color: devCard.chainActive ? Colors.primary : Colors.overSurfaceVariant
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            text: devCard.modelData.label || devCard.modelData.name
                                            textFormat: Text.PlainText
                                            font.family: Config.theme.font
                                            font.pixelSize: Styling.fontSize(-1)
                                            font.weight: Font.Medium
                                            color: Colors.overBackground
                                            elide: Text.ElideRight
                                        }

                                        StyledRect {
                                            id: devBypassBtn
                                            visible: devCard.chain.length > 0
                                            implicitWidth: 44
                                            implicitHeight: 24
                                            radius: Styling.radius(-4)
                                            variant: devCard.chainActive ? "primary" : (devBypassMa.containsMouse ? "focus" : "internalbg")

                                            Text {
                                                anchors.centerIn: parent
                                                text: devCard.chainActive ? "On" : "Off"
                                                font.family: Config.theme.font
                                                font.pixelSize: Styling.fontSize(-2)
                                                font.weight: Font.Bold
                                                color: devBypassBtn.item
                                            }

                                            MouseArea {
                                                id: devBypassMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: KlangService.setDspBypass(devCard.modelData.name, null, "toggle")
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 3
                                        radius: 1.5
                                        color: Colors.surfaceContainerHighest
                                        visible: KlangTelemetryService.connected && devCard.chain.length > 0

                                        Rectangle {
                                            height: parent.height
                                            width: parent.width * Math.max(0, Math.min(1, devCard.meterLevel))
                                            radius: parent.radius
                                            color: devCard.meterLevel > 0.9 ? Colors.error : (devCard.meterLevel > 0.72 ? Colors.yellow : Colors.green)
                                        }
                                    }

                                    Flow {
                                        Layout.fillWidth: true
                                        spacing: 4
                                        visible: devCard.chain.length > 0

                                        Repeater {
                                            model: devCard.chain

                                            delegate: StyledRect {
                                                id: devSlotChip
                                                required property var modelData
                                                readonly property bool active: !modelData.bypassed

                                                implicitWidth: devSlotText.implicitWidth + 14
                                                implicitHeight: 22
                                                radius: Styling.radius(-4)
                                                variant: active ? "primary" : (devSlotMa.containsMouse ? "focus" : "internalbg")

                                                Text {
                                                    id: devSlotText
                                                    anchors.centerIn: parent
                                                    text: KlangService.effectDisplayName(devSlotChip.modelData.effect)
                                                    font.family: Config.theme.font
                                                    font.pixelSize: Styling.fontSize(-2)
                                                    font.weight: devSlotChip.active ? Font.Bold : Font.Normal
                                                    color: devSlotChip.item
                                                }

                                                MouseArea {
                                                    id: devSlotMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: KlangService.setDspBypass(devCard.modelData.name, devSlotChip.modelData.slot_id, "toggle")
                                                }
                                            }
                                        }
                                    }

                                    Text {
                                        visible: devCard.chain.length === 0
                                        text: "No inline effects — configure in Klang GUI or import presets below"
                                        font.family: Config.theme.font
                                        font.pixelSize: Styling.fontSize(-2)
                                        color: Colors.overSurfaceVariant
                                        wrapMode: Text.Wrap
                                        Layout.fillWidth: true
                                    }
                                }
                            }
                        }
                    }

                    // Persistent Auto-Routing Rules
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: KlangService.connected && KlangService.rules.length > 0

                        Separator { Layout.fillWidth: true }

                        Text {
                            text: "Auto-Routing Rules"
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            font.weight: Font.Medium
                            color: Colors.overSurfaceVariant
                        }

                        Repeater {
                            model: KlangService.rules

                            delegate: StyledRect {
                                id: ruleItem
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 34
                                radius: Styling.radius(-2)
                                variant: "common"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        text: `${ruleItem.modelData.pattern}  →  ${KlangService.targetLabel(ruleItem.modelData.target)}`
                                        textFormat: Text.PlainText
                                        font.family: Config.theme.font
                                        font.pixelSize: Styling.fontSize(-2)
                                        color: Colors.overBackground
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: ruleItem.modelData.match_field
                                        font.family: Config.theme.monoFont
                                        font.pixelSize: Styling.fontSize(-2)
                                        color: Colors.overSurfaceVariant
                                    }

                                    StyledRect {
                                        id: rmRuleBtn
                                        implicitWidth: 24
                                        implicitHeight: 24
                                        radius: Styling.radius(-4)
                                        variant: rmRuleMa.containsMouse ? "error" : "internalbg"

                                        Text {
                                            anchors.centerIn: parent
                                            text: Icons.trash
                                            font.family: Icons.font
                                            font.pixelSize: 12
                                            color: rmRuleMa.containsMouse ? rmRuleBtn.item : Colors.overSurfaceVariant
                                        }

                                        MouseArea {
                                            id: rmRuleMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: KlangService.removeRule(ruleItem.modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // EasyEffects one-click migration + feedback banner
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: KlangService.connected

                        Separator { Layout.fillWidth: true }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            StyledRect {
                                id: migrateBtn
                                implicitWidth: migrateLbl.implicitWidth + 20
                                implicitHeight: 30
                                radius: Styling.radius(-4)
                                variant: migrateMa.containsMouse ? "focus" : "common"

                                Text {
                                    id: migrateLbl
                                    anchors.centerIn: parent
                                    text: root.migratingEasyEffects ? "Migrating..." : "Import EasyEffects Presets"
                                    font.family: Config.theme.font
                                    font.pixelSize: Styling.fontSize(-2)
                                    color: migrateBtn.item
                                }

                                MouseArea {
                                    id: migrateMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root._migrateFromEasyEffects()
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: KlangService.daemonVersion !== ""
                                text: "klangd v" + KlangService.daemonVersion
                                font.family: Config.theme.monoFont
                                font.pixelSize: Styling.fontSize(-2)
                                color: Colors.overSurfaceVariant
                            }
                        }

                        Text {
                            visible: root.statusMessage !== ""
                            Layout.fillWidth: true
                            text: root.statusMessage
                            textFormat: Text.PlainText
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-2)
                            color: Colors.primary
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }
    }
}
