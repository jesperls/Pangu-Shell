pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.config
import qs.modules.services
import qs.modules.theme

Singleton {
    id: root

    readonly property bool klangActive: KlangService.connected

    function resolveVisibleNode(node) {
        if (!node)
            return null;
        const name = node.name ?? "";
        // Fold klangd's hidden device FX inserts (klang.{sink,source}.fx.<device>) back to the underlying hardware node
        const prefix = name.startsWith("klang.sink.fx.") ? "klang.sink.fx." : (name.startsWith("klang.source.fx.") ? "klang.source.fx." : "");
        if (!prefix)
            return node;
        const realName = name.slice(prefix.length);
        const match = Pipewire.nodes.values.find(n => n?.name === realName);
        return match ?? node;
    }

    readonly property PwNode sink: root.resolveVisibleNode(Pipewire.defaultAudioSink)
    readonly property PwNode source: root.resolveVisibleNode(Pipewire.defaultAudioSource)
    property bool ready: root.sink?.ready ?? false
    readonly property real hardMaxValue: Config.system.audio.overAmplify ? 1.5 : 1.0
    property real value: Number.isFinite(sink?.audio?.volume) ? sink.audio.volume : 0

    property bool protectionEnabled: true
    readonly property real maxVolumeJump: 0.15
    property bool protectionTriggered: false

    property bool _sinkSettled: false
    property bool _sourceSettled: false

    Timer {
        id: sinkSettleTimer
        interval: 400
        onTriggered: root._sinkSettled = true
    }

    Timer {
        id: sourceSettleTimer
        interval: 400
        onTriggered: root._sourceSettled = true
    }

    onSinkChanged: {
        root._sinkSettled = false;
        sinkSettleTimer.restart();
        KlangService.scheduleSync();
    }

    onSourceChanged: {
        root._sourceSettled = false;
        sourceSettleTimer.restart();
        KlangService.scheduleSync();
    }

    Component.onCompleted: {
        if (StateService.initialized)
            root.protectionEnabled = StateService.get("volumeProtectionEnabled", true);
        sinkSettleTimer.restart();
        sourceSettleTimer.restart();
    }

    Connections {
        target: StateService
        function onStateLoaded() {
            root.protectionEnabled = StateService.get("volumeProtectionEnabled", true);
        }
    }

    function setProtectionEnabled(enabled: bool) {
        root.protectionEnabled = enabled;
        StateService.set("volumeProtectionEnabled", enabled);
    }

    signal sinkProtectionTriggered(string reason)
    signal volumeChanged(real volume, bool muted, var node)
    signal micVolumeChanged(real volume, bool muted, var node)

    PwObjectTracker {
        objects: Pipewire.nodes.values
    }

    Connections {
        target: Pipewire.nodes
        ignoreUnknownSignals: true
        function onValuesChanged() {
            KlangService.scheduleSync();
        }
    }

    Connections {
        target: root.sink?.audio ?? null
        ignoreUnknownSignals: true
        function onVolumeChanged() {
            if (root._sinkSettled && root.sink?.ready && SuspendManager.wakeReady && Number.isFinite(root.sink.audio.volume)) {
                root.volumeChanged(root.sink.audio.volume, root.sink.audio.muted, root.sink);
            }
            KlangService.scheduleSync();
        }
        function onMutedChanged() {
            if (root._sinkSettled && root.sink?.ready && SuspendManager.wakeReady && Number.isFinite(root.sink.audio.volume)) {
                root.volumeChanged(root.sink.audio.volume, root.sink.audio.muted, root.sink);
            }
            KlangService.scheduleSync();
        }
    }

    Connections {
        target: root.source?.audio ?? null
        ignoreUnknownSignals: true
        function onVolumeChanged() {
            if (root._sourceSettled && root.source?.ready && SuspendManager.wakeReady && Number.isFinite(root.source.audio.volume)) {
                root.micVolumeChanged(root.source.audio.volume, root.source.audio.muted, root.source);
            }
            KlangService.scheduleSync();
        }
        function onMutedChanged() {
            if (root._sourceSettled && root.source?.ready && SuspendManager.wakeReady && Number.isFinite(root.source.audio.volume)) {
                root.micVolumeChanged(root.source.audio.volume, root.source.audio.muted, root.source);
            }
            KlangService.scheduleSync();
        }
    }

    function friendlyDeviceName(node) {
        if (!node)
            return "Unknown";
        const klangVirtual = KlangService.connected ? KlangService.virtualByNodeId(node.id) : null;
        if (klangVirtual?.label)
            return klangVirtual.label;
        return (node.description || node.nickname || node.name || "Unknown");
    }

    function appNodeDisplayName(node) {
        return (node?.properties?.["application.name"] || node?.description || node?.name || "Unknown");
    }

    function isKlangVirtual(node) {
        const name = node?.name ?? "";
        if (name.startsWith("klang.sink.fx.") || name.startsWith("klang.source.fx."))
            return false;
        return name.startsWith("klang.sink.") || name.startsWith("klang.source.");
    }

    function isHiddenDevice(node) {
        const name = node?.name ?? "";
        if (!name) return true;
        if (name.startsWith("alsa_input.hw_") || name.startsWith("alsa_output.hw_")) return true;
        if (name.includes(".split") || name.includes("/Internal") || name.startsWith("loopback-")) return true;
        if (name === "easyeffects_sink" || name === "easyeffects_source" || name.startsWith("ee_soe_") || name.startsWith("ee_sie_")) return true;
        if (name.startsWith("klang.sink.fx.") || name.startsWith("klang.source.fx.") || name.endsWith(".dsp")) return true;
        return false;
    }

    function isInternalStream(node) {
        const name = (node?.name ?? "").toLowerCase();
        const app = (node?.properties?.["application.name"] ?? "").toLowerCase();
        if (name.startsWith("ee_") || name.includes(".split") || name.startsWith("loopback-") || name.endsWith(".dsp"))
            return true;
        if (app === "quickshell" || app === "cava" || app === "easyeffects" || app === "easy effects" || app === "gpu-screen-recorder" || app === "pangu-macro-audio" || app === "klangd")
            return true;
        if (name === "quickshell" || name === "cava" || name === "gpu-screen-recorder" || name === "pangu-macro-audio" || name.startsWith("klang."))
            return true;
        return false;
    }

    function correctType(node, isSink) {
        return (node?.isSink === isSink) && node?.audio;
    }

    function appNodes(isSink) {
        return Pipewire.nodes.values.filter(node => root.correctType(node, isSink) && node.isStream && !root.isInternalStream(node));
    }

    function devices(isSink) {
        return Pipewire.nodes.values.filter(node => root.correctType(node, isSink) && !node.isStream && !root.isHiddenDevice(node));
    }

    readonly property list<var> outputAppNodes: root.appNodes(true)
    readonly property list<var> inputAppNodes: root.appNodes(false)
    readonly property list<var> outputDevices: root.devices(true)
    readonly property list<var> inputDevices: root.devices(false)

    function nodeDspTarget(node) {
        if (!node || !KlangService.connected)
            return "";
        const vnode = KlangService.virtualByNodeId(node.id);
        if (vnode)
            return vnode.id;
        return node.name || String(node.id);
    }

    function nodeDspChain(node) {
        const target = root.nodeDspTarget(node);
        return target ? KlangService.dspChainFor(target) : [];
    }

    function routingTargets(isSink) {
        const result = [];
        const seen = {};
        if (KlangService.connected) {
            const vlist = isSink ? KlangService.virtualSinks : KlangService.virtualSources;
            for (const v of vlist) {
                result.push({
                    target: v.id,
                    label: v.label || v.id,
                    isVirtual: true,
                    nodeId: v.node_id ?? -1
                });
                if (v.node_id !== null && v.node_id !== undefined)
                    seen[String(v.node_id)] = true;
            }
        }
        const devs = isSink ? root.outputDevices : root.inputDevices;
        for (const dev of devs) {
            if (seen[String(dev.id)])
                continue;
            result.push({
                target: dev.name || String(dev.id),
                label: root.friendlyDeviceName(dev),
                isVirtual: root.isKlangVirtual(dev),
                nodeId: dev.id
            });
        }
        return result;
    }

    function appRoutingLabel(node) {
        if (!node || !KlangService.connected)
            return "";
        const info = KlangService.appInfoForNodeId(node.id);
        if (!info)
            return "";
        if (info.target_virtual_id)
            return KlangService.targetLabel(info.target_virtual_id);
        if (info.target_node_id !== null && info.target_node_id !== undefined)
            return KlangService.targetLabel(String(info.target_node_id));
        return "";
    }

    function protectedSetVolume(node, targetVolume: real, currentVolume: real) {
        if (!root.protectionEnabled) {
            return targetVolume;
        }

        const jump = targetVolume - currentVolume;
        if (jump <= 0) {
            root.protectionTriggered = false;
            return targetVolume;
        }

        if (jump > root.maxVolumeJump) {
            root.protectionTriggered = true;
            root.sinkProtectionTriggered("Volume jump limited");
            protectionResetTimer.restart();
            return currentVolume + root.maxVolumeJump;
        }

        root.protectionTriggered = false;
        return targetVolume;
    }

    Timer {
        id: protectionResetTimer
        interval: 1500
        onTriggered: root.protectionTriggered = false
    }

    function setNodeVolume(node, volume: real) {
        if (!node?.audio || !Number.isFinite(volume))
            return;
        const current = Number.isFinite(node.audio.volume) ? node.audio.volume : 0;
        const safeVolume = (!node.isStream && node.isSink) ? protectedSetVolume(node, volume, current) : volume;
        const clamped = Math.max(0, Math.min(root.hardMaxValue, safeVolume));

        if (KlangService.connected && Number.isFinite(Number(node.id))) {
            const db = KlangService.volumeToDb(clamped, KlangService.maxGainDb);
            const vnode = KlangService.virtualByNodeId(node.id);
            if (vnode)
                KlangService.setGain(vnode.id, db);
            else
                KlangService.setNodeVolume(node.id, db, null);
            return;
        }
        node.audio.volume = clamped;
    }

    function setNodeMuted(node, muted: bool) {
        if (!node?.audio)
            return;
        if (KlangService.connected && Number.isFinite(Number(node.id))) {
            const action = muted ? "enable" : "disable";
            const vnode = KlangService.virtualByNodeId(node.id);
            if (vnode)
                KlangService.setMute(vnode.id, action);
            else
                KlangService.setNodeVolume(node.id, null, action);
            return;
        }
        node.audio.muted = muted;
    }

    function toggleNodeMuted(node) {
        if (!node?.audio)
            return;
        if (KlangService.connected && Number.isFinite(Number(node.id))) {
            const vnode = KlangService.virtualByNodeId(node.id);
            if (vnode)
                KlangService.setMute(vnode.id, "toggle");
            else
                KlangService.setNodeVolume(node.id, null, "toggle");
            return;
        }
        node.audio.muted = !node.audio.muted;
    }

    function setVolume(volume: real) {
        setNodeVolume(root.sink, volume);
    }

    function setMicVolume(volume: real) {
        setNodeVolume(root.source, volume);
    }

    function toggleMute() {
        toggleNodeMuted(root.sink);
    }

    function toggleMicMute() {
        toggleNodeMuted(root.source);
    }

    function setDefaultSink(node) {
        if (!node)
            return;
        if (KlangService.connected && Number.isFinite(Number(node.id))) {
            KlangService.setDefault("sink", node.id);
            return;
        }
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node) {
        if (!node)
            return;
        if (KlangService.connected && Number.isFinite(Number(node.id))) {
            KlangService.setDefault("source", node.id);
            return;
        }
        Pipewire.preferredDefaultAudioSource = node;
    }

    function volumeIcon(volume: real, muted: bool): string {
        if (muted) return Icons.speakerX;
        if (volume <= 0) return Icons.speakerNone;
        if (volume < 0.33) return Icons.speakerLow;
        return Icons.speakerHigh;
    }
}
