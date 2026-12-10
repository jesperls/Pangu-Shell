pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import qs.modules.services

Singleton {
    id: root

    readonly property string telemetrySocketPath: Quickshell.env("KLANG_TELEMETRY_SOCKET") || (Paths.runtimeHome + "/klang/telemetry.sock")

    property int refCount: 0
    property int fps: 30
    property int fftNodeId: 0
    property bool connected: false
    property var meters: ({})
    property var fftBins: []

    readonly property bool shouldRun: refCount > 0 && KlangService.connected && !SuspendManager.isSuspending

    function acquire() {
        root.refCount++;
    }

    function release() {
        root.refCount = Math.max(0, root.refCount - 1);
    }

    function meterFor(nodeId) {
        if (nodeId === null || nodeId === undefined)
            return null;
        return root.meters[String(nodeId)] ?? null;
    }

    function levelFor(nodeId) {
        const m = root.meterFor(nodeId);
        return m ? Number(m.level) || 0 : 0;
    }

    function _restartIfNeeded() {
        retryTimer.stop();
        if (root.shouldRun) {
            telemetryProc.running = false;
            telemetryProc.running = true;
        } else {
            telemetryProc.running = false;
            root.connected = false;
            root.meters = ({});
            root.fftBins = [];
        }
    }

    onShouldRunChanged: _restartIfNeeded()
    onFftNodeIdChanged: if (root.shouldRun) _restartIfNeeded()

    Process {
        id: telemetryProc
        command: [
            "python3",
            Paths.script("klang_telemetry.py"),
            "--socket", root.telemetrySocketPath,
            "--fps", String(root.fps),
            "--fft-node-id", String(root.fftNodeId)
        ]
        running: false

        stdout: SplitParser {
            onRead: line => {
                const trimmed = String(line || "").trim();
                if (!trimmed)
                    return;
                try {
                    const frame = JSON.parse(trimmed);
                    root.connected = true;
                    root.meters = frame.meters || ({});
                    root.fftBins = Array.isArray(frame.fft) ? frame.fft : [];
                } catch (err) {
                    // Ignore partial lines during disconnect
                }
            }
        }

        onExited: {
            root.connected = false;
            root.meters = ({});
            root.fftBins = [];
            if (root.shouldRun)
                retryTimer.restart();
        }
    }

    Timer {
        id: retryTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (root.shouldRun && !telemetryProc.running)
                telemetryProc.running = true;
        }
    }
}
