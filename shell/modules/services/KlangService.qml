pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.services

Singleton {
    id: root

    readonly property string controlSocketPath: Quickshell.env("KLANG_CONTROL_SOCKET") || (Paths.runtimeHome + "/klang/control.sock")

    property bool socketConnected: false
    property bool connected: false
    property string daemonVersion: ""
    property string protocolVersion: ""
    property int revision: 0
    property var capabilities: []
    property string lastError: ""

    readonly property var _snapshotOnlyTopics: ["graph", "status"] // high-rate external PipeWire churn; other topics also change history
    property bool _fullRefreshQueued: false

    property var status: ({
        pipewire_connected: false,
        sample_rate: 48000,
        quantum: 512,
        latency_ms: 0,
        xruns: 0,
        dsp_cpu_percent: 0,
        active_profile: ""
    })
    property var nodes: []
    property var virtualNodes: []
    property var apps: []
    property var rules: []
    property var profiles: []
    property var links: []
    property var defaultSinkId: null
    property var defaultSourceId: null
    property var history: []
    property var devices: []
    property var dspPresets: []
    property var globalSettings: ({
        default_profile: "default",
        max_gain_db: 12.0,
        undo_limit: 100,
        telemetry_fps: 60,
        remember_app_routes: false,
        auto_save: true
    })

    readonly property real maxGainDb: {
        const v = Number(root.globalSettings?.max_gain_db);
        return Number.isFinite(v) && v >= 0 ? Math.min(18.0, v) : 12.0;
    }
    readonly property string activeProfile: root.status?.active_profile || ""
    readonly property bool canUndo: root.history.length > 0
    readonly property var hardwareSinks: root.nodes.filter(n => n.kind === "sink")
    readonly property var hardwareSources: root.nodes.filter(n => n.kind === "source")
    readonly property var virtualSinks: root.virtualNodes.filter(v => v.kind === "sink")
    readonly property var virtualSources: root.virtualNodes.filter(v => v.kind === "source")

    property int _nextRequestId: 1
    property var _pending: ({})
    property int _reconnectDelayMs: 1500
    property var _throttledOps: ({})
    property var _throttleLastSent: ({})

    signal snapshotUpdated()
    signal eventReceived(var event)
    signal rpcError(string method, var error)

    function volumeToDb(volume, maxGainDb) {
        if (!Number.isFinite(volume) || volume <= 0.0001)
            return -120.0;
        const ceiling = Number.isFinite(maxGainDb) ? Math.min(18.0, maxGainDb) : 12.0;
        const db = 60.0 * Math.log10(volume); // PipeWire SPA channelVolumes are cubic (vol^3 -> 20*log10(vol^3) = 60*log10(vol))
        return Math.max(-120.0, Math.min(ceiling, db));
    }

    function dbToVolume(gainDb) {
        if (!Number.isFinite(gainDb) || gainDb <= -119.5)
            return 0.0;
        return Math.pow(10.0, gainDb / 60.0);
    }

    function formatDb(gainDb) {
        if (!Number.isFinite(gainDb) || gainDb <= -119.5)
            return "-∞ dB";
        const rounded = Math.round(gainDb * 10) / 10;
        return (rounded > 0 ? "+" : "") + rounded.toFixed(1) + " dB";
    }

    function slugify(text) {
        const cleaned = String(text || "").toLowerCase().replace(/[^a-z0-9_-]+/g, "-").replace(/^-+|-+$/g, "");
        return cleaned;
    }

    function effectDisplayName(effect) {
        const t = typeof effect === "string" ? effect : (effect?.type ?? "");
        switch (t) {
        case "parametric_eq": return "EQ";
        case "noise_suppression": return "Denoise";
        case "noise_gate": return "Gate";
        case "compressor": return "Comp";
        case "limiter": return "Limiter";
        case "de_esser": return "De-Esser";
        case "external": {
            const id = effect?.plugin_id ?? "";
            const tail = id.split("/").pop().split(":").pop();
            return tail || "Plugin";
        }
        default: return t || "Effect";
        }
    }

    function isChainBypassed(chain) {
        if (!Array.isArray(chain) || chain.length === 0)
            return true;
        return chain.every(slot => Boolean(slot?.bypassed));
    }

    function nodeById(nodeId) {
        const id = Number(nodeId);
        if (!Number.isFinite(id))
            return null;
        return root.nodes.find(n => Number(n.id) === id) ?? null;
    }

    function nodeByName(name) {
        if (!name)
            return null;
        return root.nodes.find(n => n.name === name) ?? null;
    }

    function virtualById(id) {
        if (!id)
            return null;
        return root.virtualNodes.find(v => v.id === id) ?? null;
    }

    function virtualByNodeId(nodeId) {
        const id = Number(nodeId);
        if (!Number.isFinite(id))
            return null;
        return root.virtualNodes.find(v => v.node_id !== undefined && v.node_id !== null && Number(v.node_id) === id) ?? null;
    }

    function appInfoForNodeId(nodeId) {
        const id = Number(nodeId);
        if (!Number.isFinite(id))
            return null;
        return root.apps.find(a => Number(a.node_id) === id) ?? null;
    }

    function dspChainFor(target) {
        if (target === null || target === undefined || target === "")
            return [];
        const targetStr = String(target);
        const v = root.virtualNodes.find(item => item.id === targetStr || (item.node_id !== null && item.node_id !== undefined && String(item.node_id) === targetStr));
        if (v)
            return Array.isArray(v.dsp_chain) ? v.dsp_chain : [];
        const n = root.nodes.find(item => item.name === targetStr || String(item.id) === targetStr);
        if (n)
            return Array.isArray(n.dsp_chain) ? n.dsp_chain : [];
        return [];
    }

    function targetLabel(target) {
        if (!target)
            return "Default";
        const v = root.virtualById(target);
        if (v)
            return v.label || v.id;
        const n = root.nodeByName(target) ?? root.nodeById(target);
        if (n)
            return n.label || n.name;
        return String(target);
    }

    function call(method, params, callback) {
        if (!controlSocket.connected) {
            if (typeof callback === "function")
                callback({ code: -32000, message: "klangd is not connected" }, null);
            return -1;
        }
        const id = root._nextRequestId++;
        const payload = {
            jsonrpc: "2.0",
            id: id,
            method: method
        };
        if (params !== undefined && params !== null)
            payload.params = params;
        if (typeof callback === "function") {
            const next = Object.assign({}, root._pending);
            next[String(id)] = {
                method: method,
                callback: callback,
                timestamp: Date.now()
            };
            root._pending = next;
        }
        controlSocket.write(JSON.stringify(payload) + "\n");
        controlSocket.flush();
        return id;
    }

    function _callThrottled(key, method, params, callback) {
        const now = Date.now();
        const last = root._throttleLastSent[key] ?? 0;
        if (now - last >= 25) {
            const sent = Object.assign({}, root._throttleLastSent);
            sent[key] = now;
            root._throttleLastSent = sent;
            if (root._throttledOps[key]) {
                const ops = Object.assign({}, root._throttledOps);
                delete ops[key];
                root._throttledOps = ops;
            }
            root.call(method, params, callback);
            return;
        }
        const ops = Object.assign({}, root._throttledOps);
        ops[key] = { method: method, params: params, callback: callback };
        root._throttledOps = ops;
        if (!throttleFlushTimer.running)
            throttleFlushTimer.start();
    }

    function _flushThrottled() {
        const ops = root._throttledOps;
        const keys = Object.keys(ops);
        if (keys.length === 0)
            return;
        root._throttledOps = ({});
        const now = Date.now();
        const sent = Object.assign({}, root._throttleLastSent);
        for (const key of keys) {
            const entry = ops[key];
            sent[key] = now;
            root.call(entry.method, entry.params, entry.callback);
        }
        root._throttleLastSent = sent;
    }

    function _failAllPending(reason) {
        const pending = root._pending;
        root._pending = ({});
        for (const key in pending) {
            const entry = pending[key];
            if (typeof entry.callback === "function")
                entry.callback({ code: -32000, message: reason }, null);
        }
    }

    function _resetState() {
        root.connected = false;
        root.daemonVersion = "";
        root.protocolVersion = "";
        root.capabilities = [];
        root.nodes = [];
        root.virtualNodes = [];
        root.apps = [];
        root.rules = [];
        root.profiles = [];
        root.links = [];
        root.defaultSinkId = null;
        root.defaultSourceId = null;
        root.history = [];
        root.devices = [];
        root.dspPresets = [];
        root._throttledOps = ({});
    }

    function applySnapshot(snap) {
        if (!snap || typeof snap !== "object")
            return;
        if (Number.isFinite(Number(snap.revision)))
            root.revision = Number(snap.revision);
        if (snap.status && typeof snap.status === "object")
            root.status = snap.status;
        root.nodes = Array.isArray(snap.nodes) ? snap.nodes : [];
        root.virtualNodes = Array.isArray(snap.virtual_nodes) ? snap.virtual_nodes : [];
        root.apps = Array.isArray(snap.apps) ? snap.apps : [];
        root.rules = Array.isArray(snap.rules) ? snap.rules : [];
        root.profiles = Array.isArray(snap.profiles) ? snap.profiles : [];
        root.links = Array.isArray(snap.links) ? snap.links : [];
        root.defaultSinkId = snap.default_sink ?? null;
        root.defaultSourceId = snap.default_source ?? null;
        root.snapshotUpdated();
    }

    function handleMessage(msg) {
        if (!msg || typeof msg !== "object")
            return;
        if (msg.method === "events.notify" && msg.params) {
            if (Number.isFinite(Number(msg.params.revision)) && Number(msg.params.revision) > root.revision)
                root.revision = Number(msg.params.revision);
            root.eventReceived(msg.params);
            if (!root._snapshotOnlyTopics.includes(msg.params.topic))
                root._fullRefreshQueued = true;
            eventRefreshTimer.restart();
            return;
        }
        if (msg.id === undefined || msg.id === null)
            return;
        const key = String(msg.id);
        const entry = root._pending[key];
        if (!entry)
            return;
        const next = Object.assign({}, root._pending);
        delete next[key];
        root._pending = next;

        if (msg.error) {
            root.lastError = msg.error.message || "klangd RPC error";
            root.rpcError(entry.method, msg.error);
            if (typeof entry.callback === "function")
                entry.callback(msg.error, null);
        } else {
            if (typeof entry.callback === "function")
                entry.callback(null, msg.result);
        }
    }

    function _handleLine(raw) {
        const line = String(raw || "").trim();
        if (!line)
            return;
        try {
            handleMessage(JSON.parse(line));
        } catch (err) {
            console.warn("KlangService: failed to parse NDJSON:", err);
        }
    }

    function _startHandshake() {
        root.call("system.hello", {
            protocol: "1.0",
            client: "pangu-shell",
            source: "gui"
        }, (err, result) => {
            if (err || !result) {
                controlSocket.connected = false;
                return;
            }
            root.protocolVersion = result.protocol || "1.0";
            root.daemonVersion = result.daemon_version || "";
            root.revision = Number(result.revision) || 0;
            root.capabilities = Array.isArray(result.capabilities) ? result.capabilities : [];
            root.lastError = "";
            root.connected = true;
            root.call("events.subscribe", {
                topics: ["graph", "virtual", "route", "mixer", "dsp", "profile", "history", "status", "services"]
            }, () => {});
            root.refreshAll();
        });
    }

    function refreshSnapshot() {
        if (!root.connected)
            return;
        root.call("system.snapshot", null, (err, snap) => {
            if (!err && snap)
                root.applySnapshot(snap);
        });
    }

    function refreshAll() {
        if (!root.connected) {
            if (!controlSocket.connected)
                connectNow();
            return;
        }
        root.refreshSnapshot();
        root.call("history.list", null, (err, list) => {
            if (!err && Array.isArray(list))
                root.history = list;
        });
        root.call("devices.list", null, (err, list) => {
            if (!err && Array.isArray(list))
                root.devices = list;
        });
        root.call("dsp.presets.list", {}, (err, list) => {
            if (!err && Array.isArray(list))
                root.dspPresets = list;
        });
        root.call("config.get", null, (err, cfg) => {
            if (!err && cfg && typeof cfg === "object")
                root.globalSettings = cfg;
        });
    }

    function scheduleSync() {
        if (root.connected)
            externalSyncTimer.restart();
    }

    function connectNow() {
        reconnectTimer.stop();
        if (!controlSocket.connected)
            controlSocket.connected = true;
    }

    function setNodeVolume(nodeId, gainDb, muteAction, callback) {
        const id = Number(nodeId);
        if (!Number.isFinite(id) || !root.connected)
            return;
        const params = { node_id: id };
        if (gainDb !== null && gainDb !== undefined && Number.isFinite(Number(gainDb)))
            params.gain_db = Math.max(-120.0, Math.min(root.maxGainDb, Number(gainDb)));
        if (muteAction)
            params.mute = muteAction;
        if (params.gain_db !== undefined && !muteAction)
            root._callThrottled("nodeVol:" + id, "graph.set_node_volume", params, callback);
        else
            root.call("graph.set_node_volume", params, callback);
    }

    function setDefault(kind, nodeId, callback) {
        const id = Number(nodeId);
        if (!Number.isFinite(id) || !root.connected)
            return;
        root.call("graph.set_default", {
            kind: kind === "source" ? "source" : "sink",
            node_id: id
        }, callback);
    }

    function setGain(target, gainDb, callback) {
        if (!target || !Number.isFinite(Number(gainDb)) || !root.connected)
            return;
        const clamped = Math.max(-120.0, Math.min(root.maxGainDb, Number(gainDb)));
        root._callThrottled("gain:" + target, "mixer.set_gain", {
            target: String(target),
            gain_db: clamped
        }, callback);
    }

    function setMute(target, action, callback) {
        if (!target || !root.connected)
            return;
        root.call("mixer.set_mute", {
            target: String(target),
            action: action || "toggle"
        }, callback);
    }

    function setPan(target, pan, callback) {
        if (!target || !Number.isFinite(Number(pan)) || !root.connected)
            return;
        root._callThrottled("pan:" + target, "mixer.set_pan", {
            target: String(target),
            pan: Math.max(-1.0, Math.min(1.0, Number(pan)))
        }, callback);
    }

    function setSolo(target, action, callback) {
        if (!target || !root.connected)
            return;
        root.call("mixer.set_solo", {
            target: String(target),
            action: action || "toggle"
        }, callback);
    }

    function setMono(target, action, callback) {
        if (!target || !root.connected)
            return;
        root.call("mixer.set_mono", {
            target: String(target),
            action: action || "toggle"
        }, callback);
    }

    function setSend(source, destination, action, gainDb, callback) {
        if (!source || !destination || !root.connected)
            return;
        const params = {
            source: String(source),
            destination: String(destination),
            action: action || "toggle"
        };
        if (gainDb !== null && gainDb !== undefined && Number.isFinite(Number(gainDb)))
            params.gain_db = Number(gainDb);
        root.call("mixer.set_send", params, callback);
    }

    function createVirtual(id, label, kind, channels, color, callback) {
        const slug = root.slugify(id || label);
        const cleanLabel = String(label || slug).trim();
        if (!slug || !cleanLabel || !root.connected)
            return;
        const params = {
            id: slug,
            label: cleanLabel,
            kind: kind === "source" ? "source" : "sink",
            channels: channels === 1 ? 1 : 2
        };
        if (color)
            params.color = color;
        root.call("virtual.create", params, callback);
    }

    function deleteVirtual(id, callback) {
        if (!id || !root.connected)
            return;
        root.call("virtual.delete", { id: String(id) }, callback);
    }

    function assignApp(appNodeId, target, remember, callback) {
        const id = Number(appNodeId);
        if (!Number.isFinite(id) || !target || !root.connected)
            return;
        root.call("route.assign_app", {
            app_node_id: id,
            target: String(target),
            remember: Boolean(remember)
        }, callback);
    }

    function addRule(matchField, pattern, target, callback) {
        if (!pattern || !target || !root.connected)
            return;
        root.call("route.rules.add", {
            match_field: matchField || "binary",
            pattern: String(pattern),
            target: String(target)
        }, callback);
    }

    function removeRule(id, callback) {
        if (!id || !root.connected)
            return;
        root.call("route.rules.remove", { id: String(id) }, callback);
    }

    function setDspBypass(target, slotId, action, callback) {
        if (!target || !root.connected)
            return;
        const params = {
            target: String(target),
            action: action || "toggle"
        };
        if (slotId)
            params.slot_id = String(slotId);
        root.call("dsp.set_bypass", params, callback);
    }

    function addEffect(target, effect, index, callback) {
        if (!target || !effect || !root.connected)
            return;
        const params = {
            target: String(target),
            effect: effect
        };
        if (index !== null && index !== undefined && Number.isFinite(Number(index)))
            params.index = Number(index);
        root.call("dsp.add_effect", params, callback);
    }

    function removeEffect(target, slotId, callback) {
        if (!target || !slotId || !root.connected)
            return;
        root.call("dsp.remove_effect", {
            target: String(target),
            slot_id: String(slotId)
        }, callback);
    }

    function loadDspPreset(target, effect, name, callback) {
        if (!target || !effect || !name || !root.connected)
            return;
        root.call("dsp.presets.load", {
            target: String(target),
            effect: String(effect),
            name: String(name)
        }, callback);
    }

    function loadProfile(name, callback) {
        if (!name || !root.connected)
            return;
        root.call("profile.load", { name: String(name) }, callback);
    }

    function saveProfile(name, callback) {
        if (!name || !root.connected)
            return;
        root.call("profile.save", { name: String(name) }, callback);
    }

    function createProfile(name, copyCurrent, load, callback) {
        const slug = root.slugify(name);
        if (!slug || !root.connected)
            return;
        root.call("profile.create", {
            name: slug,
            copy_current: copyCurrent !== false,
            load: load !== false
        }, callback);
    }

    function deleteProfile(name, callback) {
        if (!name || !root.connected)
            return;
        root.call("profile.delete", { name: String(name) }, callback);
    }

    function undo(count, callback) {
        if (!root.connected)
            return;
        root.call("history.undo", { count: count || 1 }, callback);
    }

    function redo(count, callback) {
        if (!root.connected)
            return;
        root.call("history.redo", { count: count || 1 }, callback);
    }

    function discoverEasyEffects(path, callback) {
        if (!root.connected)
            return;
        const params = path ? { path: String(path) } : {};
        root.call("config.easyeffects.discover", params, callback);
    }

    function migrateEasyEffects(path, profileName, loadProfile, callback) {
        if (!root.connected)
            return;
        const params = {
            save_presets: true,
            load_profile: Boolean(loadProfile)
        };
        if (path)
            params.path = String(path);
        if (profileName)
            params.profile_name = String(profileName);
        root.call("config.easyeffects.migrate", params, (err, res) => {
            if (!err)
                root.refreshAll();
            if (typeof callback === "function")
                callback(err, res);
        });
    }

    function openGui() {
        ApplicationLauncher.launchCommand(["klang-gui"]);
    }

    Socket {
        id: controlSocket
        path: root.controlSocketPath
        connected: false

        onConnectionStateChanged: {
            root.socketConnected = connected;
            if (connected) {
                root._reconnectDelayMs = 1500;
                reconnectTimer.stop();
                root._startHandshake();
            } else {
                eventRefreshTimer.stop();
                externalSyncTimer.stop();
                throttleFlushTimer.stop();
                root._failAllPending("klangd socket disconnected");
                root._resetState();
                reconnectTimer.interval = root._reconnectDelayMs;
                reconnectTimer.restart();
            }
        }

        onError: {
            root.socketConnected = false;
            root._failAllPending("klangd socket error");
            root._resetState();
            root._reconnectDelayMs = Math.min(5000, Math.round(root._reconnectDelayMs * 1.5));
            reconnectTimer.interval = root._reconnectDelayMs;
            reconnectTimer.restart();
        }

        parser: SplitParser {
            onRead: data => root._handleLine(data)
        }
    }

    Timer {
        id: reconnectTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!controlSocket.connected)
                controlSocket.connected = true;
        }
    }

    Timer {
        id: eventRefreshTimer
        interval: 40
        repeat: false
        onTriggered: {
            const full = root._fullRefreshQueued;
            root._fullRefreshQueued = false;
            if (full)
                root.refreshAll();
            else
                root.refreshSnapshot();
        }
    }

    Timer {
        id: externalSyncTimer
        interval: 150
        repeat: false
        onTriggered: root.refreshSnapshot()
    }

    Timer {
        id: throttleFlushTimer
        interval: 25
        repeat: false
        onTriggered: root._flushThrottled()
    }

    Timer {
        id: pendingPruneTimer
        interval: 10000
        repeat: true
        running: root.connected
        onTriggered: {
            const now = Date.now();
            const pending = root._pending;
            let changed = false;
            const next = Object.assign({}, pending);
            for (const key in pending) {
                if (now - pending[key].timestamp > 15000) {
                    const entry = pending[key];
                    delete next[key];
                    changed = true;
                    if (typeof entry.callback === "function")
                        entry.callback({ code: -32007, message: "klangd RPC timed out" }, null);
                }
            }
            if (changed)
                root._pending = next;
        }
    }

    Component.onCompleted: {
        connectNow();
    }
}
