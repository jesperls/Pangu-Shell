import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.modules.theme
import qs.config
import "MpvShaderGenerator.js" as ShaderGenerator

Scope {
    id: wallpaper

    required property ShellScreen screen

    readonly property string currentScreenName: screen ? screen.name : ""
    readonly property string effectiveWallpaper: WallpaperService.perScreenWallpapers[currentScreenName] || WallpaperService.currentWallpaper
    readonly property bool tintEnabled: WallpaperService.tintEnabled
    readonly property string weScriptPath: WallpaperService.weScriptPath
    readonly property string activeFileType: getFileType(effectiveWallpaper)
    readonly property bool usesMpv: activeFileType === "video" || activeFileType === "gif"
    readonly property bool usesExternalRenderer: usesMpv || activeFileType === "wallpaperengine"

    function getFileType(path) { return WallpaperService.getFileType(path); }
    function requestVideoSync() { WallpaperService.requestVideoSync(); }

    Connections {
        target: WallpaperService
        function onSyncVideo() { mpvIpc.send(wallpaper.mpvSocket, ["set_property", "time-pos", 0], 0); }
    }

    property string mpvShaderPath: ""
    property bool shaderWriting: false
    property string pendingShader: ""
    property int shaderSlot: 0

    readonly property var optimizedPalette: ["background", "overBackground", "shadow", "surface", "surfaceBright", "surfaceDim", "surfaceContainer", "surfaceContainerHigh", "surfaceContainerHighest", "surfaceContainerLow", "surfaceContainerLowest", "primary", "secondary", "tertiary", "red", "lightRed", "green", "lightGreen", "blue", "lightBlue", "yellow", "lightYellow", "cyan", "lightCyan", "magenta", "lightMagenta"]

    property string mpvSocket: Paths.runtimePath("mpv-" + (currentScreenName ? currentScreenName : "ALL") + ".sock")

    function updateMpvRuntime(enable) {
        mpvIpc.send(mpvSocket, ["set_property", "glsl-shaders", enable ? mpvShaderPath : ""], 10);
    }

    function updateMpvShader() {
        if (!usesMpv) {
            return;
        }
        if (!wallpaper.tintEnabled) {
            pendingShader = "";
            updateMpvRuntime(false);
            return;
        }

        var colors = [];

        for (var i = 0; i < optimizedPalette.length; i++) {
            var rawColor = Colors[optimizedPalette[i]];
            if (rawColor) {
                var c = Qt.darker(rawColor, 1.0);
                if (c && !isNaN(c.r) && !isNaN(c.g) && !isNaN(c.b)) {
                    colors.push({
                        r: c.r,
                        g: c.g,
                        b: c.b
                    });
                }
            }
        }

        if (colors.length === 0) {
            console.warn("MpvShaderGenerator: No valid colors found for palette! Aborting.");
            return;
        }

        pendingShader = ShaderGenerator.generate(colors);
        startShaderWrite();
    }

    function startShaderWrite() {
        if (shaderWriting || !pendingShader)
            return;
        shaderWriting = true;
        shaderSlot = 1 - shaderSlot; // Alternating paths force mpv to reload the shader.
        mpvShaderWriter.path = Paths.runtimePath("mpv-tint-" + (currentScreenName || "ALL") + "-" + shaderSlot + ".glsl");
        var content = pendingShader;
        pendingShader = "";
        mpvShaderWriter.setText(content);
    }

    function finishShaderWrite(saved) {
        shaderWriting = false;
        if (saved && !pendingShader) {
            mpvShaderPath = mpvShaderWriter.path;
            if (usesMpv)
                updateMpvRuntime(tintEnabled);
        }
        Qt.callLater(wallpaper.startShaderWrite); // FileView must finish its saved signal before changing paths.
    }

    Socket {
        id: mpvIpc

        property var queue: []
        property var job: null

        function send(sockPath, cmd, retries) {
            var key = sockPath + ":" + cmd[0] + ":" + cmd[1];
            queue = queue.filter(entry => entry.key !== key);
            if (job && job.key === key)
                job.retries = 0;
            if (ipcRetryTimer.job && ipcRetryTimer.job.key === key) {
                ipcRetryTimer.stop();
                ipcRetryTimer.job = null;
            }
            queue.push({
                key: key,
                path: sockPath,
                data: JSON.stringify({
                    "command": cmd
                }) + "\n",
                retries: retries
            });
            pump();
        }

        function pump() {
            if (connected || job || queue.length === 0)
                return;
            job = queue.shift();
            path = job.path;
            connected = true;
        }

        onConnectionStateChanged: {
            if (connected && job) {
                write(job.data);
                flush();
                job = null;
                connected = false;
            } else if (!connected) {
                Qt.callLater(pump);
            }
        }

        onError: {
            if (job) {
                if (job.retries > 0) {
                    job.retries--;
                    ipcRetryTimer.job = job;
                    ipcRetryTimer.restart();
                } else {
                    console.warn("MPV IPC failed (is mpvpaper running?):", path);
                }
                job = null;
            }
            Qt.callLater(pump);
        }
    }

    Timer {
        id: ipcRetryTimer
        interval: 200
        repeat: false
        property var job: null
        onTriggered: {
            if (job) {
                mpvIpc.queue.push(job);
                job = null;
                mpvIpc.pump();
            }
        }
    }

    FileView {
        id: mpvShaderWriter
        preload: false
        atomicWrites: true
        onSaved: wallpaper.finishShaderWrite(true)
        onSaveFailed: error => {
            console.warn("Failed to write MPV tint shader:", error);
            wallpaper.finishShaderWrite(false);
        }
    }

    Timer {
        id: shaderUpdateDebounce
        interval: 500
        onTriggered: updateMpvShader()
    }

    Connections {
        target: Colors
        function onFileChanged() {
            shaderUpdateDebounce.restart();
        }
        function onBackgroundChanged() {
            shaderUpdateDebounce.restart();
        }
        function onPrimaryChanged() {
            shaderUpdateDebounce.restart();
        }
    }

    Connections {
        target: Config
        function onOledModeChanged() {
            shaderUpdateDebounce.restart();
        }
    }

    onTintEnabledChanged: updateMpvShader()

    onEffectiveWallpaperChanged: {
        if (usesMpv) {
            shaderUpdateDebounce.restart();
        }
    }

    Loader {
        active: wallpaper.screen !== null && !wallpaper.usesExternalRenderer
        sourceComponent: staticSurfaceComponent
    }

    Loader {
        active: wallpaper.screen !== null && wallpaper.usesExternalRenderer
        sourceComponent: wallpaper.activeFileType === "wallpaperengine" ? wallpaperEngineComponent : mpvpaperComponent
    }

    Component {
        id: staticSurfaceComponent

        PanelWindow {
            id: surface

            screen: wallpaper.screen

            anchors {
                top: true
                left: true
                right: true
                bottom: true
            }

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "pangu:wallpaper"
            exclusionMode: ExclusionMode.Ignore

            color: "transparent"

            Rectangle {
                id: background
                anchors.fill: parent
                color: Colors.background
                focus: true

                Keys.onLeftPressed: {
                    if (WallpaperService.wallpaperPaths.length > 0) {
                        WallpaperService.previousWallpaper();
                    }
                }

                Keys.onRightPressed: {
                    if (WallpaperService.wallpaperPaths.length > 0) {
                        WallpaperService.nextWallpaper();
                    }
                }

                Item {
                    id: wallImage
                    anchors.fill: parent
                    property string source: wallpaper.effectiveWallpaper
                    property string previousSource: ""

                    onSourceChanged: {
                        if (previousSource !== "" && source !== previousSource) {
                            if (Styling.animDuration > 0) {
                                transitionAnimation.restart();
                            }
                        }
                        previousSource = source;
                    }

                    SequentialAnimation {
                        id: transitionAnimation

                        ParallelAnimation {
                            NumberAnimation {
                                target: wallImage
                                property: "scale"
                                to: 1.01
                                duration: Styling.animDuration
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: wallImage
                                property: "opacity"
                                to: 0.5
                                duration: Styling.animDuration
                                easing.type: Easing.OutCubic
                            }
                        }

                        ParallelAnimation {
                            NumberAnimation {
                                target: wallImage
                                property: "scale"
                                to: 1.0
                                duration: Styling.animDuration
                                easing.type: Easing.OutCubic
                            }
                            NumberAnimation {
                                target: wallImage
                                property: "opacity"
                                to: 1.0
                                duration: Styling.animDuration
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    Item {
                        id: paletteSourceItem
                        visible: wallpaper.tintEnabled
                        width: wallpaper.optimizedPalette.length
                        height: 1
                        opacity: 0

                        Row {
                            anchors.fill: parent
                            Repeater {
                                model: wallpaper.tintEnabled ? wallpaper.optimizedPalette : []
                                Rectangle {
                                    required property string modelData
                                    width: 1
                                    height: 1
                                    color: Colors[modelData]
                                }
                            }
                        }
                    }

                    ShaderEffectSource {
                        id: paletteTextureSource
                        sourceItem: wallpaper.tintEnabled ? paletteSourceItem : null
                        hideSource: true
                        visible: false
                        smooth: false
                        recursive: false
                        live: false
                        Component.onCompleted: if (sourceItem) Qt.callLater(scheduleUpdate)
                        onSourceItemChanged: if (sourceItem) Qt.callLater(scheduleUpdate)
                    }

                    Connections {
                        target: Colors
                        function onFileChanged() { if (paletteTextureSource.sourceItem) Qt.callLater(paletteTextureSource.scheduleUpdate); }
                        function onBackgroundChanged() { if (paletteTextureSource.sourceItem) Qt.callLater(paletteTextureSource.scheduleUpdate); }
                        function onPrimaryChanged() { if (paletteTextureSource.sourceItem) Qt.callLater(paletteTextureSource.scheduleUpdate); }
                    }

                    Image {
                        id: rawImage
                        anchors.fill: parent
                        source: wallImage.source ? "file://" + encodeURI(wallImage.source).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        sourceSize.width: Math.round(surface.width * (surface.screen?.devicePixelRatio ?? 1))
                        sourceSize.height: Math.round(surface.height * (surface.screen?.devicePixelRatio ?? 1))
                        layer.enabled: wallpaper.tintEnabled
                        layer.effect: ShaderEffect {
                            property var paletteTexture: paletteTextureSource
                            property real paletteSize: wallpaper.optimizedPalette.length
                            property real texWidth: rawImage.width
                            property real texHeight: rawImage.height

                            vertexShader: "palette.vert.qsb"
                            fragmentShader: "palette.frag.qsb"
                        }
                    }
                }
            }
        }
    }

    Component {
        id: wallpaperEngineComponent
        QtObject {
            readonly property string sourceFile: wallpaper.effectiveWallpaper

            function reapply() {
                weApplyProcess.running = false;
                weApplyDebounce.restart();
            }

            property Timer weApplyDebounce: Timer {
                id: weApplyDebounce
                interval: 50
                repeat: false
                onTriggered: {
                    weApplyProcess.running = !!sourceFile && !!wallpaper.currentScreenName;
                }
            }

            onSourceFileChanged: {
                if (sourceFile) {
                    reapply();
                }
            }

            Component.onCompleted: {
                if (sourceFile) {
                    reapply();
                }
            }

            Component.onDestruction: weApplyProcess.running = false

            property Connections settingsConn: Connections {
                target: WallpaperService
                function onEngineSettingsChanged(path) {
                    if (path === sourceFile) reapply();
                }
            }

            property Process weApplyProcess: Process {
                id: weApplyProcess
                running: false
                command: sourceFile && wallpaper.currentScreenName ? ["bash", wallpaper.weScriptPath, "apply", sourceFile, wallpaper.currentScreenName] : []

                stdout: StdioCollector {}
                stderr: StdioCollector {
                    onStreamFinished: {
                        if (text.length > 0) {
                            console.warn("wallpaperengine apply error:", text);
                        }
                    }
                }

                onExited: function (exitCode) {
                    if (exitCode !== 0) {
                        console.warn("wallpaperengine apply exited with code:", exitCode);
                    }
                }
            }
        }
    }

    Component {
        id: mpvpaperComponent
        QtObject {
            readonly property string sourceFile: wallpaper.effectiveWallpaper
            readonly property string scriptPath: decodeURIComponent(Qt.resolvedUrl("mpvpaper.sh").toString().replace("file://", ""))

            property Timer mpvpaperRestartTimer: Timer {
                id: mpvpaperRestartTimer
                interval: 100
                onTriggered: {
                    if (sourceFile) {
                        mpvpaperProcess.running = true;
                        wallpaper.requestVideoSync();
                    }
                }
            }

            onSourceFileChanged: {
                if (sourceFile) {
                    mpvpaperProcess.running = false;
                    mpvpaperRestartTimer.restart();
                }
            }

            Component.onCompleted: {
                if (sourceFile) {
                    mpvpaperProcess.running = true;
                    wallpaper.requestVideoSync();
                }
            }

            Component.onDestruction: mpvpaperProcess.running = false

            property Process mpvpaperProcess: Process {
                id: mpvpaperProcess
                running: false
                command: sourceFile && wallpaper.currentScreenName ? ["bash", scriptPath, sourceFile, (wallpaper.tintEnabled ? wallpaper.mpvShaderPath : ""), wallpaper.currentScreenName] : []

                stdout: StdioCollector {}

                stderr: StdioCollector {
                    onStreamFinished: {
                        if (text.length > 0) {
                            console.warn("mpvpaper error:", text);
                        }
                    }
                }
            }
        }
    }
}
