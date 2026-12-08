# Development

## Structure

| Path | Owns |
| --- | --- |
| `shell/` | QML, assets, scripts, shader sources and shell tests |
| `hyprland/pangu/` | Minimal shell hooks and optional desktop preset |
| `hyprland/defaults.nix` | Preset defaults and generated Lua settings schema |
| `nix/package/` | Runtime wrapper, dependencies and build gates |
| `nix/modules/` | Public Home Manager and NixOS integration |
| `nix/lib/` | Mutable settings merge |
| `tests/` | Lua behavior and Nix module integration helpers |
| `scripts/` | Checkout development tools |

`shell/shell.qml` starts services and creates surfaces per screen. Backends
live in `shell/modules/services`; UI components consume them. `Config` owns
settings and must not import services. Compositor access goes through
`Compositor.qml`, and paths through `config/Paths.qml`.

Use `ConfigFile` for adapter-shaped JSON, `JsonStore` for dynamic-key JSON and
`GeneratedFile` for generated text. The latter reports completion after the
latest output is written, so consumers can reload safely. Settings panels use
snapshot/restore and beginEdit/save/endEdit for Apply and Discard. Keep one
drafting owner per file; system settings save independently. Update
`SettingsIndex.qml` when adding a searchable setting.

`scripts/wallpaper_files.py` owns regular wallpaper discovery for both the QML
browser and thumbnail worker. Keep their file types and path normalization
shared so previews, saved selections and folder filters refer to the same
paths. Landscape previews use a separate `.preview.jpg` cache suffix so older
square thumbnails regenerate without deleting user caches.

`scripts/wallpaper_properties.py` reads Wallpaper Engine property definitions,
validates edits and saves per-wallpaper overrides atomically. The picker drafts
those values in `WallpaperSettings.qml`; a successful save signals
`WallpaperService` to restart matching renderer instances. The same helper
merges legacy GUI properties with Pangu overrides for the renderer's arguments.

`scripts/sound_trigger.py` records or imports macro audio snippets, computes
waveform peaks and auto-trim bounds, and monitors PipeWire desktop or microphone
streams for spectral-whitened template or tonal-band matches.

`scripts/pixel_trigger.py` captures Wayland screen pixels or regions via `grim`,
samples distinct colors or reference baselines, and monitors color-match or
visual-change macro rules with perceptual distance and hold/edge gating.

`scripts/tablet_bridge.py` discovers stylus-capable Android tablets over USB or
wireless ADB, streams raw kernel pen and multitouch events into virtual `uinput`
tablet/touchpad devices (supporting pen, touchpad and hybrid modes with keep-awake),
and hot-reloads active area, orientation, pressure curve, tilt, smoothing, and
`EVIOCGRAB` tablet input suppression (via the statically cross-compiled
`nix/package/tablet_grab.c` helper) from `$XDG_RUNTIME_DIR/pangu/tablet.json`.

## Verification

```sh
nix fmt -- --ci
nix flake check --print-build-logs
```

The package runs JavaScript and Python tests, shell syntax checks, QML syntax
checks and shader compilation/validation. Flake checks also exercise the public
modules without any private NixOS configuration, mutable-settings merges,
standalone and preset Lua hooks, generated settings, runtime commands and
development-runner validation.
CI runs formatting and all checks. Only `x86_64-linux` is currently advertised
and tested; add another platform only after verifying its dependencies.

## Checkout runner

`nix run .#dev` uses the installed wrapper dependencies and Qt imports with
QML from the working directory's `shell/`. Pass another checkout directory as
`nix run .#dev -- /path/to/Pangu-Shell`. It refuses to start alongside an active
`pangu.service`, and compiles shader sources into ignored `.qsb` files first.
It does not install a service or alter the consuming flake's lock file.

## Use a local flake input

To install from a committed checkout, use its absolute path in your consuming
flake:

```nix
inputs.pangu-shell = {
  url = "git+file:///home/alice/Source/Pangu-Shell";
  inputs.nixpkgs.follows = "nixpkgs";
  inputs.home-manager.follows = "home-manager";
};
```

Commit your Pangu edits, then run `nix flake update pangu-shell` in the consuming
configuration and rebuild. Its lock file pins a Git revision; editing the
checkout alone does not update the installed package. The local URL works only
on machines containing that checkout.

For a temporary package build, run
`nix build --override-input pangu-shell /path/to/Pangu-Shell .#pangu` in a
consumer that exposes a `pangu` package. This leaves its lock file unchanged.

## Tests and debugging

Pangu's default Wallpaper Engine dependency backports the CEF shutdown ownership
fix from [upstream issue #680](https://github.com/Almamu/linux-wallpaperengine/issues/680).
The patches live in `nix/linux-wallpaperengine`; remove the backport when the
pinned nixpkgs package includes its fix. The web property bridge patch also delivers
typed defaults and CLI overrides to `wallpaperPropertyListener` after the main
page loads, including listeners registered later by asynchronous scripts.
Its tests verify payload types, delayed listeners and rendered colors under
Xvfb. The `wallpaper-engine` flake check runs the real renderer with a synthetic
web wallpaper and software OpenGL, without Steam assets or an active desktop.
Use `xvfb-run -a` for manual renderer tests too. Avoid `Xvfb -displayfd` in an
active desktop: probing low display numbers can remove a live Xwayland socket.
`pangu.wallpaperEnginePackage` exposes the renderer
for isolated testing. To select another renderer, use
`pangu.override { linux-wallpaperengine = yourRenderer; }`, or omit it with
`pangu.override { withWallpaperEngine = false; }` (`programs.pangu.wallpaperEngine.enable = false`).

For individual tests and shader tooling:

```sh
nix develop
bash scripts/rebake-shaders.sh
node shell/tests/test_services.js
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s shell/tests -v
```

Always compile shaders before running the checkout's full QML or shader tests.
The wrapper captures `PANGU_USER_PATH`, `PANGU_USER_QT_PLUGIN_PATH`,
`PANGU_USER_QML2_IMPORT_PATH` and `PANGU_USER_QML_IMPORT_PATH` before prepending
internal runtime dependencies so `ApplicationLauncher` spawns user applications
with their clean session environment. It accepts `PANGU_SHELL_DIR` for
development; ordinary startup uses its immutable packaged source. `pangu run`,
`lock` and `brightness` use IPC, `pangu screen on|off` dispatches Hyprland DPMS
directly for `after_sleep_cmd`, and `pangu reload` and `quit` control the
installed service. Do not use service restart commands to reload a manual
development instance.

```sh
systemctl --user status pangu.service
journalctl --user -u pangu.service -b -n 100 --no-pager
hyprctl configerrors
pangu help
```

Package checks do not prove live interactions. After activating a consumer,
exercise multi-monitor surfaces, lock/unlock, suspend/resume, DDC brightness,
recording/replay, macros, wallpaper palettes and any desktop preset layouts.
Build the consuming system before activation; activation remains the user's
decision.
