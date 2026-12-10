import QtQuick
import qs.modules.components
import qs.config

QtObject {
    id: root

    function generate(Colors) {
        if (!Colors)
            return;

        const hex = c => Colors.toHex(c);
        const alpha = (c, a) => hex(c) + Math.round(Math.max(0, Math.min(1, a)) * 255).toString(16).padStart(2, "0");
        const isLight = Boolean(Config.theme?.lightMode);

        const toml = [
            'name = "Pangu"',
            `appearance = "${isLight ? "light" : "dark"}"`,
            "",
            "[colors]",
            `background = "${hex(Colors.background)}"`,
            `foreground = "${hex(Colors.overBackground)}"`,
            `surface = "${hex(Colors.surfaceContainerLow)}"`,
            `muted = "${hex(Colors.surfaceContainer)}"`,
            `muted_foreground = "${hex(Colors.overSurfaceVariant)}"`,
            `border = "${hex(Colors.outlineVariant)}"`,
            `border_strong = "${hex(Colors.outline)}"`,
            `accent = "${hex(Colors.primary)}"`,
            `accent_hover = "${hex(Colors.primaryFixedDim)}"`,
            `accent_active = "${hex(Colors.primaryContainer)}"`,
            `accent_foreground = "${hex(Colors.overPrimary)}"`,
            `secondary = "${hex(Colors.secondaryContainer)}"`,
            `secondary_foreground = "${hex(Colors.overSecondaryContainer)}"`,
            `danger = "${hex(Colors.error)}"`,
            `danger_hover = "${hex(Colors.red)}"`,
            `danger_active = "${hex(Colors.errorContainer)}"`,
            `danger_foreground = "${hex(Colors.overError)}"`,
            `success = "${hex(Colors.green)}"`,
            `success_foreground = "${hex(Colors.overGreen)}"`,
            `warning = "${hex(Colors.yellow)}"`,
            `warning_foreground = "${hex(Colors.overYellow)}"`,
            `ring = "${alpha(Colors.primary, 0.35)}"`,
            `shadow = "${alpha(Colors.shadow, isLight ? 0.12 : 0.35)}"`,
            `scrim = "${alpha(Colors.scrim, isLight ? 0.32 : 0.6)}"`,
            `tooltip = "${hex(Colors.surfaceContainerHigh)}"`,
            `tooltip_foreground = "${hex(Colors.overSurface)}"`,
            `selection = "${alpha(Colors.primary, 0.18)}"`,
            "",
            "[signal]",
            `meter_low = "${hex(Colors.green)}"`,
            `meter_mid = "${hex(Colors.yellow)}"`,
            `meter_high = "${hex(Colors.error)}"`,
            `gain_reduction = "${hex(Colors.yellow)}"`,
            `eq_curve = "${hex(Colors.primary)}"`,
            `spectrum = "${alpha(Colors.overSurfaceVariant, 0.15)}"`,
            `node_sink = "${hex(Colors.cyan)}"`,
            `node_source = "${hex(Colors.yellow)}"`,
            `node_stream_out = "${hex(Colors.secondary)}"`,
            `node_stream_in = "${hex(Colors.tertiary)}"`,
            "",
            "[strips]",
            `blue = "${hex(Colors.blue)}"`,
            `emerald = "${hex(Colors.green)}"`,
            `amber = "${hex(Colors.yellow)}"`,
            `violet = "${hex(Colors.magenta)}"`,
            `rose = "${hex(Colors.red)}"`,
            `cyan = "${hex(Colors.cyan)}"`,
            ""
        ].join("\n");

        file.write(toml);
    }

    property GeneratedFile file: GeneratedFile {
        id: file
        path: Paths.configHome + "/klang/themes/pangu.toml"
    }
}
