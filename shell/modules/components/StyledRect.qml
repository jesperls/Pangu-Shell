pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Widgets
import qs.config
import qs.modules.theme

ClippingRectangle {
    id: root

    clip: true
    antialiasing: true
    contentUnderBorder: true

    required property string variant

    property bool enableShadow: false
    property bool enableBorder: true
    property bool animateRadius: true
    property real backgroundOpacity: -1

    readonly property var variantConfig: Styling.getStyledRectConfig(variant) || {}

    readonly property var gradientStops: variantConfig.gradient

    readonly property string gradientType: variantConfig.gradientType

    readonly property real gradientAngle: variantConfig.gradientAngle

    readonly property real gradientCenterX: variantConfig.gradientCenterX

    readonly property real gradientCenterY: variantConfig.gradientCenterY

    readonly property real halftoneDotMin: variantConfig.halftoneDotMin

    readonly property real halftoneDotMax: variantConfig.halftoneDotMax

    readonly property real halftoneStart: variantConfig.halftoneStart

    readonly property real halftoneEnd: variantConfig.halftoneEnd

    readonly property color halftoneDotColor: Colors.resolve(variantConfig.halftoneDotColor)

    readonly property color halftoneBackgroundColor: Colors.resolve(variantConfig.halftoneBackgroundColor)

    readonly property var borderData: variantConfig.border

    readonly property color solidColor: Colors.resolve(variantConfig.color)
    readonly property bool hasSolidColor: variantConfig.color !== undefined && variantConfig.color !== ""

    readonly property color itemColor: Colors.resolve(variantConfig.itemColor)
    property color item: itemColor

    readonly property real rectOpacity: backgroundOpacity >= 0 ? backgroundOpacity : variantConfig.opacity

    readonly property bool isSingleColorGradient: gradientStops && gradientStops.length === 1
    readonly property color singleGradientColor: isSingleColorGradient ? Colors.resolve(gradientStops[0][0]) : "transparent"

    readonly property bool needsGradientShader: (gradientType === "linear" || gradientType === "radial") && !isSingleColorGradient && gradientStops && gradientStops.length >= 2

    readonly property int numGradientStops: gradientStops ? Math.min(gradientStops.length, 8) : 0

    function resolveStopColor(index) {
        if (!gradientStops || index >= gradientStops.length) return Qt.vector4d(0,0,0,0);
        const resolved = Colors.resolve(gradientStops[index][0]);
        const c = Qt.color(resolved);
        return Qt.vector4d(c.r, c.g, c.b, c.a);
    }

    readonly property vector4d stopPositionsPack0: Qt.vector4d(
        gradientStops && gradientStops.length > 0 ? gradientStops[0][1] : 0,
        gradientStops && gradientStops.length > 1 ? gradientStops[1][1] : 0,
        gradientStops && gradientStops.length > 2 ? gradientStops[2][1] : 0,
        gradientStops && gradientStops.length > 3 ? gradientStops[3][1] : 0
    )
    readonly property vector4d stopPositionsPack1: Qt.vector4d(
        gradientStops && gradientStops.length > 4 ? gradientStops[4][1] : 0,
        gradientStops && gradientStops.length > 5 ? gradientStops[5][1] : 0,
        gradientStops && gradientStops.length > 6 ? gradientStops[6][1] : 0,
        gradientStops && gradientStops.length > 7 ? gradientStops[7][1] : 0
    )

    radius: variantConfig.radius !== undefined ? variantConfig.radius : Styling.radius(0)

    function applyOpacity(baseColor, opacityValue) {
        return Qt.rgba(baseColor.r, baseColor.g, baseColor.b, baseColor.a * opacityValue);
    }

    color: {
        if (isSingleColorGradient && (gradientType === "linear" || gradientType === "radial")) {
            return applyOpacity(singleGradientColor, rectOpacity);
        }
        if (hasSolidColor && gradientType !== "linear" && gradientType !== "radial" && gradientType !== "halftone") {
            return applyOpacity(solidColor, rectOpacity);
        }
        return "transparent";
    }

    Behavior on radius {
        enabled: root.animateRadius && Styling.animDuration > 0
        NumberAnimation {
            duration: Styling.animDuration / 4
        }
    }

    Loader {
        anchors.fill: parent
        active: root.gradientType === "linear" && root.needsGradientShader && root.rectOpacity > 0

        sourceComponent: ShaderEffect {
            opacity: root.rectOpacity

            property real angle: root.gradientAngle
            property real canvasWidth: width
            property real canvasHeight: height
            property int numStops: root.numGradientStops

            property vector4d stopColor0: root.resolveStopColor(0)
            property vector4d stopColor1: root.resolveStopColor(1)
            property vector4d stopColor2: root.resolveStopColor(2)
            property vector4d stopColor3: root.resolveStopColor(3)
            property vector4d stopColor4: root.resolveStopColor(4)
            property vector4d stopColor5: root.resolveStopColor(5)
            property vector4d stopColor6: root.resolveStopColor(6)
            property vector4d stopColor7: root.resolveStopColor(7)

            property vector4d stopPositionsPack0: root.stopPositionsPack0
            property vector4d stopPositionsPack1: root.stopPositionsPack1

            vertexShader: "linear_gradient.vert.qsb"
            fragmentShader: "linear_gradient.frag.qsb"
        }
    }

    Loader {
        anchors.fill: parent
        active: root.gradientType === "radial" && root.needsGradientShader && root.rectOpacity > 0

        sourceComponent: ShaderEffect {
            opacity: root.rectOpacity

            property real centerX: root.gradientCenterX
            property real centerY: root.gradientCenterY
            property real canvasWidth: width
            property real canvasHeight: height
            property int numStops: root.numGradientStops

            property vector4d stopColor0: root.resolveStopColor(0)
            property vector4d stopColor1: root.resolveStopColor(1)
            property vector4d stopColor2: root.resolveStopColor(2)
            property vector4d stopColor3: root.resolveStopColor(3)
            property vector4d stopColor4: root.resolveStopColor(4)
            property vector4d stopColor5: root.resolveStopColor(5)
            property vector4d stopColor6: root.resolveStopColor(6)
            property vector4d stopColor7: root.resolveStopColor(7)

            property vector4d stopPositionsPack0: root.stopPositionsPack0
            property vector4d stopPositionsPack1: root.stopPositionsPack1

            vertexShader: "radial_gradient.vert.qsb"
            fragmentShader: "radial_gradient.frag.qsb"
        }
    }

    Loader {
        anchors.fill: parent
        active: root.gradientType === "halftone" && root.rectOpacity > 0

        sourceComponent: ShaderEffect {
            opacity: root.rectOpacity

            property real angle: root.gradientAngle
            property real dotMinSize: root.halftoneDotMin
            property real dotMaxSize: root.halftoneDotMax
            property real gradientStart: root.halftoneStart
            property real gradientEnd: root.halftoneEnd
            property vector4d dotColor: {
                const c = root.halftoneDotColor || Qt.rgba(1, 1, 1, 1);
                return Qt.vector4d(c.r, c.g, c.b, c.a);
            }
            property vector4d backgroundColor: {
                const c = root.halftoneBackgroundColor || Qt.rgba(0, 0.5, 1, 1);
                return Qt.vector4d(c.r, c.g, c.b, c.a);
            }
            property real canvasWidth: width
            property real canvasHeight: height

            vertexShader: "halftone.vert.qsb"
            fragmentShader: "halftone.frag.qsb"
        }
    }

    layer.enabled: visible && enableShadow && (Config.theme?.shadowOpacity ?? 0) > 0
    layer.effect: Shadow {}

    readonly property int explicitBorderWidth: borderData && borderData.length > 1 ? borderData[1] : 0
    readonly property bool showSpecularRim: root.enableBorder
        && explicitBorderWidth <= 0
        && (Config.theme?.specularRim ?? true)
        && root.rectOpacity > 0.05
        && (root.variant === "bg" || root.variant === "popup" || root.variant === "pane" || root.variant === "common" || root.variant === "surface" || root.variant === "barbg" || root.variant === "focus")

    Loader {
        anchors.fill: parent
        active: root.showSpecularRim && root.visible && root.width > 0 && root.height > 0

        sourceComponent: ShaderEffect {
            property real canvasWidth: width
            property real canvasHeight: height
            property real topAlpha: Config.theme.lightMode ? 0.22 : 0.15
            property real bottomAlpha: Config.theme.lightMode ? 0.06 : 0.02
            property real strokeWidth: 1.0
            property vector4d radii: {
                const base = Math.max(0, root.radius || 0);
                const tl = root.topLeftRadius !== undefined && root.topLeftRadius >= 0 ? root.topLeftRadius : base;
                const tr = root.topRightRadius !== undefined && root.topRightRadius >= 0 ? root.topRightRadius : base;
                const br = root.bottomRightRadius !== undefined && root.bottomRightRadius >= 0 ? root.bottomRightRadius : base;
                const bl = root.bottomLeftRadius !== undefined && root.bottomLeftRadius >= 0 ? root.bottomLeftRadius : base;
                return Qt.vector4d(tl, tr, br, bl);
            }
            property vector4d rimColor: {
                const c = Config.theme.lightMode ? Colors.outline : Colors.overBackground;
                return Qt.vector4d(c.r, c.g, c.b, 1.0);
            }

            vertexShader: "specular_rim.vert.qsb"
            fragmentShader: "specular_rim.frag.qsb"
        }
    }

    Loader {
        anchors.fill: parent
        active: root.enableBorder && root.explicitBorderWidth > 0

        sourceComponent: ClippingRectangle {
            radius: root.radius
            topLeftRadius: root.topLeftRadius
            topRightRadius: root.topRightRadius
            bottomLeftRadius: root.bottomLeftRadius
            bottomRightRadius: root.bottomRightRadius
            color: "transparent"
            border.color: Colors.resolve(root.borderData && root.borderData.length > 0 ? root.borderData[0] : "transparent")
            border.width: root.explicitBorderWidth
        }
    }
}
