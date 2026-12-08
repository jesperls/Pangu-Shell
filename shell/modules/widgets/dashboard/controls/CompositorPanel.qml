pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import qs.modules.theme
import qs.modules.components
import qs.modules.globals
import qs.config

Item {
    id: root

    property int maxContentWidth: 480
    readonly property int contentWidth: Math.min(width, maxContentWidth)
    readonly property real sideMargin: (width - contentWidth) / 2

    property string currentSection: ""

    component SectionButton: SettingsSectionButton {
        onActivated: id => root.currentSection = id
    }

    readonly property var colorNames: Colors.availableColorNames

    property bool colorPickerActive: false
    property var colorPickerColorNames: []
    property string colorPickerCurrentColor: ""
    property string colorPickerDialogTitle: ""
    property var colorPickerCallback: null

    function openColorPicker(colorNames, currentColor, dialogTitle, callback) {
        colorPickerColorNames = colorNames;
        colorPickerCurrentColor = currentColor.toString();
        colorPickerDialogTitle = dialogTitle ? dialogTitle.toString() : "";
        colorPickerCallback = callback;
        colorPickerActive = true;
    }

    function closeColorPicker() {
        colorPickerActive = false;
        colorPickerCallback = null;
    }

    function handleColorSelected(color) {
        if (colorPickerCallback) {
            colorPickerCallback(color);
        }
        colorPickerCurrentColor = color;
    }

    component ToggleRow: SettingsToggleRow {}


    component DecimalInputRow: SettingsNumberInputRow {
        decimals: 2
        maxValue: 1
    }

    component ChoicePill: StyledRect {
        id: pill
        property string label: ""
        property bool selected: false
        signal activated()

        variant: selected ? "primary" : (pillHover.hovered ? "focus" : "common")
        radius: Styling.radius(-2)
        implicitHeight: 30
        implicitWidth: Math.max(44, pillLabel.implicitWidth + 18)
        opacity: enabled ? 1.0 : 0.45

        Text {
            id: pillLabel
            anchors.centerIn: parent
            text: pill.label
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-1)
            font.weight: pill.selected ? Font.Bold : Font.Normal
            color: pill.item
        }

        HoverHandler {
            id: pillHover
        }

        TapHandler {
            onTapped: pill.activated()
        }
    }

    readonly property var blurVariants: [
        { id: 0, label: "Kawase" },
        { id: 1, label: "Frost" },
        { id: 2, label: "Ripple" },
        { id: 3, label: "Drops" },
        { id: 4, label: "Water" },
        { id: 5, label: "Fluid Jar" },
        { id: 6, label: "Prism" },
        { id: 7, label: "Heat Shimmer" },
        { id: 8, label: "Acrylic" },
        { id: 9, label: "Aurora" },
        { id: 10, label: "Haze" }
    ]

    component BorderGradientRow: ColumnLayout {
        id: gradientRow
        property string label: ""
        property var colors: []
        property string dialogTitle: ""
        property bool enabled: true
        signal colorsEdited(var newColors)

        spacing: 8
        Layout.fillWidth: true
        opacity: enabled ? 1.0 : 0.5

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: gradientRow.label
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(0)
                color: Colors.overBackground
                Layout.fillWidth: true
            }
            Text {
                text: "Right click to remove"
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(-2)
                color: Colors.overSurfaceVariant
                visible: gradientRow.colors.length > 1
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                id: colorsRepeater
                model: gradientRow.colors
                delegate: MouseArea {
                    width: 32
                    height: 32
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                    required property int index
                    required property var modelData

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: Colors.resolve(parent.modelData)
                        border.width: 2
                        border.color: parent.containsMouse ? Styling.srItem("overprimary") : Colors.outline

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 4
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: 1
                            border.color: Colors.surface
                            opacity: 0.3
                        }
                    }

                    StyledToolTip {
                        tooltipText: parent.modelData.toString()
                        show: parent.containsMouse
                    }

                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            if (gradientRow.colors.length > 1) {
                                let newColors = [...gradientRow.colors];
                                newColors.splice(index, 1);
                                gradientRow.colorsEdited(newColors);
                            }
                        } else {
                            root.openColorPicker(root.colorNames, modelData, gradientRow.dialogTitle, function (selectedColor) {
                                let newColors = [...gradientRow.colors];
                                newColors[index] = selectedColor;
                                gradientRow.colorsEdited(newColors);
                            });
                        }
                    }
                }
            }
            StyledRect {
                width: 32
                height: 32
                radius: 16
                variant: "common"
                color: mouseAreaAdd.containsMouse ? Colors.surfaceBright : Colors.surface
                border.width: 1
                border.color: Colors.outline

                Text {
                    anchors.centerIn: parent
                    text: Icons.plus
                    font.family: Icons.font
                    font.pixelSize: 16
                    color: Colors.overSurfaceVariant
                }

                MouseArea {
                    id: mouseAreaAdd
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        let newColors = [...gradientRow.colors];
                        let colorToAdd = newColors.length > 0 ? newColors[newColors.length - 1] : "primary";
                        newColors.push(colorToAdd);
                        gradientRow.colorsEdited(newColors);
                    }
                }
            }
        }
    }

    component CompositorTabButton: StyledRect {
        id: tabBtn
        property string label: ""
        property string icon: ""
        property string image: ""
        property bool isSelected: false
        signal clicked

        variant: isSelected ? "primary" : (hoverHandler.hovered ? "focus" : "common")
        Layout.preferredWidth: 140
        Layout.preferredHeight: 36
        radius: isSelected ? Styling.radius(0) / 2 : Styling.radius(0)
        enableShadow: true

        HoverHandler {
            id: hoverHandler
        }
        TapHandler {
            onTapped: tabBtn.clicked()
        }

        RowLayout {
            anchors.centerIn: parent
            spacing: 8

            Image {
                mipmap: true
                visible: tabBtn.image !== ""
                source: tabBtn.image
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                sourceSize: Qt.size(32, 32)
                fillMode: Image.PreserveAspectFit
                smooth: true

                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: tabBtn.item
                }
            }

            Text {
                visible: tabBtn.icon !== "" && tabBtn.image === ""
                text: tabBtn.icon
                font.family: Icons.font
                font.pixelSize: 14
                color: tabBtn.item
            }

            Text {
                text: tabBtn.label
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(0)
                font.bold: true
                color: tabBtn.item
            }
        }
    }

    Flickable {
        id: mainFlickable
        anchors.fill: parent
        contentHeight: mainColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: !root.colorPickerActive

        opacity: root.colorPickerActive ? 0 : 1
        transform: Translate {
            x: root.colorPickerActive ? -30 : 0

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

        ColumnLayout {
            id: mainColumn
            width: mainFlickable.width
            spacing: 8

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: titlebar.height

                PanelTitlebar {
                    id: titlebar
                    width: root.contentWidth
                    anchors.horizontalCenter: parent.horizontalCenter
                    title: root.currentSection === "" ? "Compositor" : (root.currentSection.charAt(0).toUpperCase() + root.currentSection.slice(1))
                    statusText: GlobalStates.compositorHasChanges ? "Unsaved changes" : ""
                    statusColor: Colors.error

                    actions: {
                        let baseActions = [
                            {
                                icon: Icons.arrowCounterClockwise,
                                tooltip: "Discard changes",
                                enabled: GlobalStates.compositorHasChanges,
                                onClicked: function () {
                                    GlobalStates.discardCompositorChanges();
                                }
                            },
                            {
                                icon: Icons.disk,
                                tooltip: "Apply changes",
                                enabled: GlobalStates.compositorHasChanges,
                                onClicked: function () {
                                    GlobalStates.applyCompositorChanges();
                                }
                            }
                        ];

                        if (root.currentSection !== "") {
                            return [
                                {
                                    icon: Icons.arrowLeft,
                                    tooltip: "Back",
                                    onClicked: function () {
                                        root.currentSection = "";
                                    }
                                }
                            ].concat(baseActions);
                        }

                        return baseActions;
                    }
                }
            }

            Item {
                visible: root.currentSection === ""
                Layout.fillWidth: true
                Layout.preferredHeight: 40

                CompositorTabButton {
                    anchors.centerIn: parent
                    label: "Hyprland"
                    image: Paths.assetUrl("compositors/hyprland.svg")
                    isSelected: true
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: stackLayout.height

                StackLayout {
                    id: stackLayout
                    width: root.contentWidth
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: compositorPage.implicitHeight
                    currentIndex: 0

                    ColumnLayout {
                        id: compositorPage
                        Layout.fillWidth: true
                        spacing: 16

                        ColumnLayout {
                            visible: root.currentSection === ""
                            Layout.fillWidth: true
                            spacing: 8

                            SectionButton {
                                text: "General"
                                sectionId: "general"
                            }
                            SectionButton {
                                text: "Colors"
                                sectionId: "colors"
                            }
                            SectionButton {
                                text: "Shadows"
                                sectionId: "shadows"
                            }
                            SectionButton {
                                text: "Blur"
                                sectionId: "blur"
                            }
                            SectionButton {
                                text: "Glow"
                                sectionId: "glow"
                            }
                            SectionButton {
                                text: "Motion"
                                sectionId: "motion"
                            }
                        }

                        ColumnLayout {
                            visible: root.currentSection === "general"
                            property string settingsSection: "general"
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "General"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                                Layout.bottomMargin: -4
                            }

                            ToggleRow {
                                label: "Sync Border Size"
                                checked: Config.compositor.syncBorderWidth ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.syncBorderWidth = value;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Border Size"
                                value: Config.compositor.borderSize ?? 2
                                minValue: 0
                                maxValue: 999
                                suffix: "px"
                                enabled: !Config.compositor.syncBorderWidth
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.borderSize = newValue;
                                }
                            }

                            ToggleRow {
                                label: "Sync Rounding"
                                checked: Config.compositor.syncRoundness ?? true
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.syncRoundness = value;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Rounding"
                                value: Config.compositor.rounding ?? 16
                                minValue: 0
                                maxValue: 999
                                suffix: "px"
                                enabled: !Config.compositor.syncRoundness
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.rounding = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Gaps In"
                                value: Config.compositor.gapsIn ?? 5
                                minValue: 0
                                maxValue: 50
                                suffix: "px"
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.gapsIn = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Gaps Out"
                                value: Config.compositor.gapsOut ?? 10
                                minValue: 0
                                maxValue: 50
                                suffix: "px"
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.gapsOut = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Border Angle"
                                value: Config.compositor.borderAngle ?? 45
                                minValue: 0
                                maxValue: 360
                                suffix: "deg"
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.borderAngle = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Inactive Angle"
                                value: Config.compositor.inactiveBorderAngle ?? 45
                                minValue: 0
                                maxValue: 360
                                suffix: "deg"
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.inactiveBorderAngle = newValue;
                                }
                            }
                        }

                        Separator {
                            Layout.fillWidth: true
                            visible: false
                        }

                        ColumnLayout {
                            visible: root.currentSection === "colors"
                            property string settingsSection: "colors"
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Colors"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                                Layout.bottomMargin: -4
                            }

                            ToggleRow {
                                label: "Sync Border Color"
                                checked: Config.compositor.syncBorderColor ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.syncBorderColor = value;
                                }
                            }

                            BorderGradientRow {
                                label: "Active Border"
                                colors: Config.compositor.activeBorderColor || ["primary"]
                                dialogTitle: "Edit Active Border Color"
                                enabled: !Config.compositor.syncBorderColor
                                onColorsEdited: newColors => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.activeBorderColor = newColors;
                                }
                            }

                            BorderGradientRow {
                                label: "Inactive Border"
                                colors: Config.compositor.inactiveBorderColor || ["surface"]
                                dialogTitle: "Edit Inactive Border Color"
                                onColorsEdited: newColors => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.inactiveBorderColor = newColors;
                                }
                            }
                        }

                        Separator {
                            Layout.fillWidth: true
                            visible: false
                        }

                        ColumnLayout {
                            visible: root.currentSection === "shadows"
                            property string settingsSection: "shadows"
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Shadows"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                                Layout.bottomMargin: -4
                            }

                            ToggleRow {
                                label: "Enabled"
                                checked: Config.compositor.shadowEnabled ?? true
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowEnabled = value;
                                }
                            }

                            ToggleRow {
                                label: "Floating Windows Only"
                                checked: Config.compositor.floatingShadowOnly ?? false
                                enabled: Config.compositor.shadowEnabled ?? true
                                opacity: enabled ? 1.0 : 0.5
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.floatingShadowOnly = value;
                                }
                            }

                            ToggleRow {
                                label: "Sync Color"
                                checked: Config.compositor.syncShadowColor ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.syncShadowColor = value;
                                }
                            }

                            ColorButton {
                                Layout.fillWidth: true
                                colorNames: root.colorNames
                                currentColor: Config.compositor.shadowColor || "shadow"
                                label: "Shadow Color"
                                dialogTitle: "Select Shadow Color"
                                enabled: !Config.compositor.syncShadowColor
                                opacity: enabled ? 1.0 : 0.5
                                onColorSelected: color => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowColor = color;
                                }
                                onOpenColorPicker: (names, current, title) => {
                                    root.openColorPicker(names, current, title, function (color) {
                                        GlobalStates.markCompositorChanged();
                                        Config.compositor.shadowColor = color;
                                    });
                                }
                            }

                            ColorButton {
                                Layout.fillWidth: true
                                colorNames: root.colorNames
                                currentColor: Config.compositor.shadowColorInactive || "shadow"
                                label: "Inactive Shadow Color"
                                dialogTitle: "Select Inactive Shadow Color"
                                enabled: !Config.compositor.syncShadowColor
                                opacity: enabled ? 1.0 : 0.5
                                onColorSelected: color => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowColorInactive = color;
                                }
                                onOpenColorPicker: (names, current, title) => {
                                    root.openColorPicker(names, current, title, function (color) {
                                        GlobalStates.markCompositorChanged();
                                        Config.compositor.shadowColorInactive = color;
                                    });
                                }
                            }

                            ToggleRow {
                                label: "Sync Opacity"
                                checked: Config.compositor.syncShadowOpacity ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.syncShadowOpacity = value;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Range"
                                value: Config.compositor.shadowRange ?? 4
                                minValue: 0
                                maxValue: 100
                                suffix: "px"
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowRange = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Offset X"
                                value: parseInt((Config.compositor.shadowOffset ?? "0 0").split(" ")[0]) || 0
                                minValue: -50
                                maxValue: 50
                                suffix: "px"
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    let parts = (Config.compositor.shadowOffset ?? "0 0").split(" ");
                                    let y = parts.length > 1 ? parts[1] : "0";
                                    Config.compositor.shadowOffset = newValue + " " + y;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Offset Y"
                                value: parseInt((Config.compositor.shadowOffset ?? "0 0").split(" ")[1]) || 0
                                minValue: -50
                                maxValue: 50
                                suffix: "px"
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    let parts = (Config.compositor.shadowOffset ?? "0 0").split(" ");
                                    let x = parts.length > 0 ? parts[0] : "0";
                                    Config.compositor.shadowOffset = x + " " + newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Render Power"
                                value: Config.compositor.shadowRenderPower ?? 3
                                minValue: 1
                                maxValue: 4
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowRenderPower = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Scale"
                                value: Config.compositor.shadowScale ?? 1.0
                                minValue: 0.0
                                maxValue: 1.0
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowScale = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Opacity"
                                value: Config.compositor.shadowOpacity ?? 0.5
                                minValue: 0.0
                                maxValue: 1.0
                                enabled: !Config.compositor.syncShadowOpacity
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowOpacity = newValue;
                                }
                            }

                            ToggleRow {
                                label: "Sharp"
                                checked: Config.compositor.shadowSharp ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.shadowSharp = value;
                                }
                            }
                        }

                        Separator {
                            Layout.fillWidth: true
                            visible: false
                        }

                        ColumnLayout {
                            visible: root.currentSection === "blur"
                            property string settingsSection: "blur"
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Blur"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                                Layout.bottomMargin: -4
                            }

                            ToggleRow {
                                label: "Enabled"
                                checked: Config.compositor.blurEnabled ?? true
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurEnabled = value;
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                enabled: Config.compositor.blurEnabled ?? true
                                opacity: enabled ? 1.0 : 0.5

                                Text {
                                    text: "Variant"
                                    font.family: Config.theme.font
                                    font.pixelSize: Styling.fontSize(0)
                                    color: Colors.overBackground
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: root.blurVariants
                                        delegate: ChoicePill {
                                            required property var modelData
                                            label: modelData.label
                                            selected: (Config.compositor.blurVariant ?? 0) === modelData.id
                                            onActivated: {
                                                if ((Config.compositor.blurVariant ?? 0) !== modelData.id) {
                                                    GlobalStates.markCompositorChanged();
                                                    Config.compositor.blurVariant = modelData.id;
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Size"
                                value: Config.compositor.blurSize ?? 8
                                minValue: 0
                                maxValue: 20
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurSize = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Passes"
                                value: Config.compositor.blurPasses ?? 1
                                minValue: 0
                                maxValue: 4
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurPasses = newValue;
                                }
                            }

                            ToggleRow {
                                label: "Xray"
                                checked: Config.compositor.blurXray ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurXray = value;
                                }
                            }

                            ToggleRow {
                                label: "New Optimizations"
                                checked: Config.compositor.blurNewOptimizations ?? true
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurNewOptimizations = value;
                                }
                            }

                            ToggleRow {
                                label: "Blur Special Workspaces"
                                checked: Config.compositor.blurSpecial ?? true
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurSpecial = value;
                                }
                            }

                            ToggleRow {
                                label: "Blur Popups"
                                checked: Config.compositor.blurPopups ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurPopups = value;
                                }
                            }

                            DecimalInputRow {
                                label: "Popups Ignorealpha"
                                value: Config.compositor.blurPopupsIgnorealpha ?? 0.2
                                minValue: 0.0
                                maxValue: 1.0
                                enabled: Config.compositor.blurPopups ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurPopupsIgnorealpha = newValue;
                                }
                            }

                            ToggleRow {
                                label: "Blur Input Methods"
                                checked: Config.compositor.blurInputMethods ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurInputMethods = value;
                                }
                            }

                            DecimalInputRow {
                                label: "Input Methods Ignorealpha"
                                value: Config.compositor.blurInputMethodsIgnorealpha ?? 0.2
                                minValue: 0.0
                                maxValue: 1.0
                                enabled: Config.compositor.blurInputMethods ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurInputMethodsIgnorealpha = newValue;
                                }
                            }

                            ToggleRow {
                                label: "Ignore Opacity"
                                checked: Config.compositor.blurIgnoreOpacity ?? true
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurIgnoreOpacity = value;
                                }
                            }

                            ToggleRow {
                                label: "Explicit Ignorealpha"
                                checked: Config.compositor.blurExplicitIgnoreAlpha ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurExplicitIgnoreAlpha = value;
                                }
                            }

                            DecimalInputRow {
                                label: "Ignorealpha Value"
                                value: Config.compositor.blurIgnoreAlphaValue ?? 0.2
                                minValue: 0.0
                                maxValue: 1.0
                                enabled: Config.compositor.blurExplicitIgnoreAlpha
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurIgnoreAlphaValue = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Noise"
                                value: Config.compositor.blurNoise ?? 0.01
                                minValue: 0.0
                                maxValue: 1.0
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurNoise = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Contrast"
                                value: Config.compositor.blurContrast ?? 0.89
                                minValue: 0.0
                                maxValue: 2.0
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurContrast = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Brightness"
                                value: Config.compositor.blurBrightness ?? 0.81
                                minValue: 0.0
                                maxValue: 2.0
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurBrightness = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Vibrancy"
                                value: Config.compositor.blurVibrancy ?? 0.17
                                minValue: 0.0
                                maxValue: 1.0
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurVibrancy = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Vibrancy Darkness"
                                value: Config.compositor.blurVibrancyDarkness ?? 0.0
                                minValue: 0.0
                                maxValue: 1.0
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.blurVibrancyDarkness = newValue;
                                }
                            }
                        }

                        ColumnLayout {
                            visible: root.currentSection === "glow"
                            property string settingsSection: "glow"
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Inner Glow"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                                Layout.bottomMargin: -4
                            }

                            ToggleRow {
                                label: "Enabled"
                                checked: Config.compositor.glowEnabled ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowEnabled = value;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Range"
                                value: Config.compositor.glowRange ?? 10
                                minValue: 0
                                maxValue: 100
                                suffix: "px"
                                enabled: Config.compositor.glowEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowRange = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Render Power"
                                value: Config.compositor.glowRenderPower ?? 3
                                minValue: 1
                                maxValue: 4
                                enabled: Config.compositor.glowEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowRenderPower = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Opacity"
                                value: Config.compositor.glowOpacity ?? 0.9
                                minValue: 0.0
                                maxValue: 1.0
                                enabled: Config.compositor.glowEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowOpacity = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Glow Angle"
                                value: Config.compositor.glowAngle ?? 45
                                minValue: 0
                                maxValue: 360
                                suffix: "deg"
                                enabled: Config.compositor.glowEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowAngle = newValue;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Inactive Angle"
                                value: Config.compositor.glowInactiveAngle ?? 45
                                minValue: 0
                                maxValue: 360
                                suffix: "deg"
                                enabled: Config.compositor.glowEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowInactiveAngle = newValue;
                                }
                            }

                            BorderGradientRow {
                                label: "Active Glow"
                                colors: Config.compositor.glowColor || ["primary"]
                                dialogTitle: "Edit Active Glow Color"
                                enabled: Config.compositor.glowEnabled ?? false
                                onColorsEdited: newColors => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowColor = newColors;
                                }
                            }

                            BorderGradientRow {
                                label: "Inactive Glow"
                                colors: Config.compositor.glowColorInactive || ["surface"]
                                dialogTitle: "Edit Inactive Glow Color"
                                enabled: Config.compositor.glowEnabled ?? false
                                onColorsEdited: newColors => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.glowColorInactive = newColors;
                                }
                            }
                        }

                        ColumnLayout {
                            visible: root.currentSection === "motion"
                            property string settingsSection: "motion"
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: "Wobble"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                                Layout.bottomMargin: -4
                            }

                            ToggleRow {
                                label: "Wobble Enabled"
                                checked: Config.compositor.wobbleEnabled ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.wobbleEnabled = value;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Mesh"
                                value: Config.compositor.wobbleMesh ?? 12
                                minValue: 2
                                maxValue: 32
                                enabled: Config.compositor.wobbleEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.wobbleMesh = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Stiffness"
                                value: Config.compositor.wobbleStiffness ?? 200
                                minValue: 1
                                maxValue: 2000
                                decimals: 1
                                enabled: Config.compositor.wobbleEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.wobbleStiffness = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Damping"
                                value: Config.compositor.wobbleDamping ?? 12
                                minValue: 0.1
                                maxValue: 200
                                decimals: 1
                                enabled: Config.compositor.wobbleEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.wobbleDamping = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Mass"
                                value: Config.compositor.wobbleMass ?? 1.0
                                minValue: 0.1
                                maxValue: 20
                                enabled: Config.compositor.wobbleEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.wobbleMass = newValue;
                                }
                            }

                            DecimalInputRow {
                                label: "Intensity"
                                value: Config.compositor.wobbleIntensity ?? 0.2
                                minValue: 0.0
                                maxValue: 2.0
                                enabled: Config.compositor.wobbleEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.wobbleIntensity = newValue;
                                }
                            }

                            Separator {
                                Layout.fillWidth: true
                            }

                            Text {
                                text: "Motion Blur"
                                font.family: Config.theme.font
                                font.pixelSize: Styling.fontSize(-1)
                                font.weight: Font.Medium
                                color: Colors.overSurfaceVariant
                                Layout.bottomMargin: -4
                            }

                            ToggleRow {
                                label: "Motion Blur Enabled"
                                checked: Config.compositor.motionBlurEnabled ?? false
                                onToggled: value => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.motionBlurEnabled = value;
                                }
                            }

                            SettingsNumberInputRow {
                                label: "Samples"
                                value: Config.compositor.motionBlurSamples ?? 7
                                minValue: 1
                                maxValue: 32
                                enabled: Config.compositor.motionBlurEnabled ?? false
                                onValueEdited: newValue => {
                                    GlobalStates.markCompositorChanged();
                                    Config.compositor.motionBlurSamples = newValue;
                                }
                            }
                        }

                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 16
                        }
                    }
                }
            }
        }
    }

    Item {
        id: colorPickerContainer
        anchors.fill: parent
        clip: true

        opacity: root.colorPickerActive ? 1 : 0
        transform: Translate {
            x: root.colorPickerActive ? 0 : 30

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

        enabled: root.colorPickerActive

        MouseArea {
            anchors.fill: parent
            enabled: root.colorPickerActive
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onPressed: event => event.accepted = true
            onReleased: event => event.accepted = true
            onWheel: event => event.accepted = true
        }

        ColorPickerView {
            id: colorPickerContent
            anchors.fill: parent
            anchors.leftMargin: root.sideMargin
            anchors.rightMargin: root.sideMargin
            colorNames: root.colorPickerColorNames
            currentColor: root.colorPickerCurrentColor
            dialogTitle: root.colorPickerDialogTitle

            onColorSelected: color => root.handleColorSelected(color)
            onClosed: root.closeColorPicker()
        }
    }
}
