#!/usr/bin/env python3

import colorsys
import os
import shutil
import subprocess
import sys
from pathlib import Path


def cmd(*args, input=None, timeout=15):
    return subprocess.check_output(args, input=input, timeout=timeout)


def parse_ppm_pixel(raw: bytes):
    idx = 0
    tokens = []
    n = len(raw)
    while len(tokens) < 4 and idx < n:
        while idx < n and raw[idx] in b" \t\r\n":
            idx += 1
        if idx < n and raw[idx] == ord("#"):
            while idx < n and raw[idx] != ord("\n"):
                idx += 1
            continue
        start = idx
        while idx < n and raw[idx] not in b" \t\r\n#":
            idx += 1
        if start < idx:
            tokens.append(raw[start:idx])
    if len(tokens) < 4 or tokens[0] != b"P6":
        raise ValueError("Invalid PPM header")
    maxval = int(tokens[3])
    while idx < n and raw[idx] == ord("#"):
        while idx < n and raw[idx] != ord("\n"):
            idx += 1
    if idx < n and raw[idx] in b" \t\r\n":
        idx += 1
    if maxval > 255:
        if idx + 6 > n:
            raise ValueError("Truncated 16-bit PPM pixel data")
        r = int.from_bytes(raw[idx:idx + 2], "big") * 255 // maxval
        g = int.from_bytes(raw[idx + 2:idx + 4], "big") * 255 // maxval
        b = int.from_bytes(raw[idx + 4:idx + 6], "big") * 255 // maxval
        return r, g, b
    if idx + 3 > n:
        raise ValueError("Truncated PPM pixel data")
    return raw[idx], raw[idx + 1], raw[idx + 2]


def main():
    for dep in ("grim", "slurp", "magick", "wl-copy", "notify-send"):
        if shutil.which(dep) is None:
            print(f"Color picker missing dependency: {dep}", file=sys.stderr)
            if shutil.which("notify-send"):
                subprocess.call(
                    ["notify-send", "Color Picker", f"Missing dependency: {dep}", "-u", "critical"],
                    timeout=5,
                )
            sys.exit(1)

    selection = subprocess.run(["slurp", "-p"], capture_output=True, text=True, timeout=60)
    coords = selection.stdout.strip()
    if selection.returncode != 0 or not coords:
        sys.exit(0)

    pixels = cmd("grim", "-g", coords, "-t", "ppm", "-", timeout=10)
    r, g, b = parse_ppm_pixel(pixels)

    hex_color = f"#{r:02X}{g:02X}{b:02X}"
    rgb_color = f"rgb({r}, {g}, {b})"

    rn, gn, bn = r / 255, g / 255, b / 255
    h, s, v = colorsys.rgb_to_hsv(rn, gn, bn)
    hsv_color = f"hsv({round(h * 360)}, {round(s * 100)}%, {round(v * 100)}%)"

    runtime_dir = Path(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}") / "pangu"
    runtime_dir.mkdir(parents=True, exist_ok=True)
    icon = runtime_dir / f"colorpicker-swatch-{os.getpid()}.png"
    try:
        cmd("magick", "-size", "64x64", f"xc:{hex_color}", str(icon), timeout=10)
        subprocess.run(["wl-copy"], input=hex_color.encode(), check=True, timeout=5)

        proc = subprocess.Popen(
            [
                "notify-send",
                "Color Picked",
                f"{hex_color} copied to clipboard",
                "-i",
                str(icon),
                "-a",
                "ColorPicker",
                "-u",
                "normal",
                "--action=hex=Copy HEX",
                "--action=rgb=Copy RGB",
                "--action=hsv=Copy HSV",
            ],
            stdout=subprocess.PIPE,
        )

        try:
            stdout, _ = proc.communicate(timeout=60)
            action = stdout.decode(errors="replace").strip()
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            return

        chosen = {"rgb": ("RGB", rgb_color), "hsv": ("HSV", hsv_color), "hex": ("HEX", hex_color)}.get(action)
        if chosen:
            label, value = chosen
            subprocess.run(["wl-copy"], input=value.encode(), check=True, timeout=5)
            subprocess.call(
                ["notify-send", "Color Picker", f"{label} copied: {value}", "-i", str(icon), "-u", "low"],
                timeout=5,
            )
    finally:
        icon.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError, subprocess.TimeoutExpired, ValueError) as error:
        print(f"Color picker failed: {error}", file=sys.stderr)
        if shutil.which("notify-send"):
            subprocess.run(
                ["notify-send", "Color Picker", "Could not capture or copy the color", "-u", "critical"],
                timeout=5,
            )
        sys.exit(1)
