import QtQuick
import qs.modules.components
import qs.config

QtObject {
    id: root

    function generate(Colors) {
        if (!Colors)
            return;

        const hex = c => Colors.toHex(c);
        const entries = [
            ["primary", Colors.primary],
            ["on_primary", Colors.overPrimary],
            ["primary_container", Colors.primaryContainer],
            ["on_primary_container", Colors.overPrimaryContainer],
            ["secondary", Colors.secondary],
            ["on_secondary", Colors.overSecondary],
            ["secondary_container", Colors.secondaryContainer],
            ["on_secondary_container", Colors.overSecondaryContainer],
            ["tertiary", Colors.tertiary],
            ["on_tertiary", Colors.overTertiary],
            ["tertiary_container", Colors.tertiaryContainer],
            ["on_tertiary_container", Colors.overTertiaryContainer],
            ["error", Colors.error],
            ["on_error", Colors.overError],
            ["error_container", Colors.errorContainer],
            ["on_error_container", Colors.overErrorContainer],
            ["surface", Colors.background],
            ["on_surface", Colors.overSurface],
            ["on_surface_variant", Colors.overSurfaceVariant],
            ["surface_container_low", Colors.surfaceContainerLow],
            ["surface_container", Colors.surfaceContainer],
            ["surface_container_high", Colors.surfaceContainerHigh],
            ["surface_container_highest", Colors.surfaceContainerHighest],
            ["outline_variant", Colors.outlineVariant],
            ["shadow", Colors.shadow],
            ["scrim", Colors.scrim],
            ["hover", Colors.surfaceContainerHigh],
            ["on_hover", Colors.overSurface]
        ];

        const toml = "[colors]\n"
            + entries.map(entry => `${entry[0]} = "${hex(entry[1])}"`).join("\n")
            + "\n";

        file.write(toml);
    }

    property GeneratedFile file: GeneratedFile {
        id: file
        path: Paths.configHome + "/luciole/colors.toml"
    }
}
