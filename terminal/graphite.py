#!/usr/bin/env python3
"""Generate the "Graphite" Terminal.app profile (Graphite.terminal next to this file).

Run terminal/install-profile.sh rather than this file directly: it generates the
profile, imports it, makes it the default and verifies what Terminal stored.
(Terminal imports a profile whose name already exists as "Graphite 1"; the installer
swaps it in. AppleScript must never set the background color: Terminal's scripting
bridge silently drops the alpha channel.)

Design constraints, all measured on screen (macOS 27, Terminal 2.15, 2026-12-15):

* Background is exactly the stock "Basic" dark-mode color, #1E1E1E (sampled from a
  window capture). Translucency is a trade-off: Terminal composites
  perceived = alpha * base + (1 - alpha) * desktop, so the tone follows what is behind.
  A darker base to compensate (tried: #030303 at 0.65) turns the window black over
  dark backdrops and when inactive, so the base stays at the stock color and the
  translucency comes from opacity 0.75 with maximum blur, which keeps the animated
  wallpaper from shifting the tone.
* Every text color has WCAG contrast >= 4.5:1 on #1E1E1E and >= 5.0:1 on a
  worst-case #303030 backdrop; bright black (secondary text, prompt frame)
  is 4.96:1 / 3.92:1. ANSI black is lifted to #3C3C3C so "black" output
  stays visible on a near-black window.
* Window size and font match the stock profile: SF Mono 11 pt, 80x24.
"""
from __future__ import annotations  # PEP 604 hints on the system Python 3.9

import plistlib
from pathlib import Path
from plistlib import UID

NAME = "Graphite"
OPACITY = 0.75
BLUR = 1.0
BACKGROUND = "#1e1e1e"
FOREGROUND = "#dcdcdc"
SELECTION = "#4a4a4a"
CURSOR = "#dcdcdc"
FONT = ("SFMonoTerminal-Regular", 11.0)
COLUMNS, ROWS = 80, 24

# ANSI 0-7 then bright 8-15.
# Cyan sits at hue 184, 37 degrees from blue (221), as far apart as GNOME's Tango pair,
# so directories (blue) and symlinks (cyan) in `ls` are distinguishable at a glance.
PALETTE = [
    "#3c3c3c", "#f7768e", "#9ece6a", "#e0af68", "#7aa2f7", "#bb9af7", "#5fd7e0", "#c8c8c8",
    "#8c8c8c", "#ff899d", "#9fe044", "#faba4a", "#8db0ff", "#c7a9ff", "#86e6ef", "#ededed",
]
ANSI_NAMES = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]


def _archive(root: dict, extra: list | None = None, classname: str = "NSColor") -> bytes:
    """NSKeyedArchiver payload, the format Terminal.app stores colors and fonts in."""
    objects = ["$null", root, *(extra or []),
               {"$classes": [classname, "NSObject"], "$classname": classname}]
    root["$class"] = UID(len(objects) - 1)
    return plistlib.dumps({"$archiver": "NSKeyedArchiver", "$version": 100000,
                           "$top": {"root": UID(1)}, "$objects": objects},
                          fmt=plistlib.FMT_BINARY)


def _srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def color(hexstr: str, alpha: float | None = None) -> bytes:
    """Archive an sRGB #rrggbb so Terminal displays exactly that value.

    Terminal decodes NSColorSpace 1 (calibrated RGB) with a 1.8 gamma, not sRGB's
    curve: storing #1E1E1E verbatim displayed as #282828 (measured 30 -> 40, which
    the 1.8-gamma model predicts as 40.0). So each channel is re-encoded:
    linear-light from sRGB, then raised to 1/1.8.
    """
    h = hexstr.lstrip("#")
    if len(h) != 6:
        raise ValueError(f"expected #rrggbb, got {hexstr!r}")
    rgb = [_srgb_to_linear(int(h[i:i + 2], 16) / 255) ** (1 / 1.8) for i in (0, 2, 4)]
    comps = " ".join(f"{c:.6f}" for c in rgb) + (f" {alpha:.4f}" if alpha is not None else "")
    return _archive({"NSColorSpace": 1, "NSRGB": comps.encode() + b"\x00"})


def font(name: str, size: float) -> bytes:
    return _archive({"NSName": UID(2), "NSSize": float(size), "NSfFlags": 16}, [name], "NSFont")


def profile() -> dict:
    p = {
        "name": NAME, "type": "Window Settings", "ProfileCurrentVersion": 2.09,
        "Font": font(*FONT), "FontAntialias": True,
        "FontWidthSpacing": 1.0, "FontHeightSpacing": 1.0,
        "BackgroundColor": color(BACKGROUND, OPACITY),
        # Inactive windows must use the same opacity/blur: with separate inactive settings
        # Terminal paints them opaque in BACKGROUND, i.e. near-black (measured #010101).
        "BackgroundBlur": BLUR, "BackgroundBlurInactive": BLUR,
        "BackgroundAlphaInactive": OPACITY,
        "BackgroundSettingsForInactiveWindows": False,
        "TextColor": color(FOREGROUND), "TextBoldColor": color(FOREGROUND),
        "SelectionColor": color(SELECTION), "CursorColor": color(CURSOR),
        "CursorType": 2, "CursorBlink": False,           # steady vertical bar
        "UseBrightBold": False,                         # bold = heavier glyphs, not a different color
        "DynamicANSIForegroundColors": False,           # render the palette exactly as specified
        "Bell": False, "shellExitAction": 1,            # close the window when the shell exits cleanly
        "ShowWindowSettingsNameInTitle": False,
        "columnCount": COLUMNS, "rowCount": ROWS,
    }
    if len(PALETTE) != 16:
        raise ValueError("palette needs exactly 16 colors")
    for i, c in enumerate(PALETTE):
        p[f"ANSI{'Bright' if i >= 8 else ''}{ANSI_NAMES[i % 8]}Color"] = color(c)
    return p


if __name__ == "__main__":
    out = Path(__file__).with_name(f"{NAME}.terminal")
    with out.open("wb") as f:
        plistlib.dump(profile(), f, fmt=plistlib.FMT_XML)
    print(out)
