#!/usr/bin/env python3
"""Keep Cava's gradient in step with Spotify's current album artwork."""

from __future__ import annotations

import colorsys
import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request
from pathlib import Path

HOME = Path.home()
CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
CACHE_HOME = Path(os.environ.get("XDG_CACHE_HOME", HOME / ".cache"))
CAVA = CONFIG_HOME / "cava/config"
STATE_DIR = CACHE_HOME / "spotify-theme"
STATE = STATE_DIR / "state.json"
LOCK = STATE_DIR / "sync.lock"
LOG = STATE_DIR / "sync.log"
POLL_SECONDS = 3


def log(message: str) -> None:
    with LOG.open("a", encoding="utf-8") as handle:
        handle.write(f"{time.strftime('%Y-%m-%d %H:%M:%S')} {message}\n")


def run_playerctl(*args: str) -> str:
    result = subprocess.run(
        ["playerctl", *args], capture_output=True, text=True, timeout=4, check=False
    )
    return result.stdout.strip() if result.returncode == 0 else ""


def current_art() -> tuple[str, str] | None:
    players = run_playerctl("-l").splitlines()
    spotify = [name for name in players if "spotify" in name.lower()]
    for player in spotify:
        if run_playerctl("-p", player, "status").lower() != "playing":
            continue
        art = run_playerctl("-p", player, "metadata", "mpris:artUrl")
        title = run_playerctl("-p", player, "metadata", "--format", "{{artist}} — {{title}}")
        if art:
            return art, title
    # Keep the last track's colors while Spotify is paused.
    for player in spotify:
        art = run_playerctl("-p", player, "metadata", "mpris:artUrl")
        title = run_playerctl("-p", player, "metadata", "--format", "{{artist}} — {{title}}")
        if art:
            return art, title
    return None


def fetch_art(art_url: str) -> Path:
    parsed = urllib.parse.urlparse(art_url)
    if parsed.scheme in ("", "file"):
        source = Path(urllib.request.url2pathname(parsed.path) if parsed.scheme == "file" else art_url)
        if not source.is_file():
            raise FileNotFoundError(source)
        return source

    suffix = Path(parsed.path).suffix.lower()
    if suffix not in (".jpg", ".jpeg", ".png", ".webp"):
        suffix = ".img"
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    target = STATE_DIR / f"cover{suffix}"
    if parsed.scheme not in ("http", "https"):
        raise ValueError(f"unsupported artwork URL scheme: {parsed.scheme or '(none)'}")
    request = urllib.request.Request(art_url, headers={"User-Agent": "spotify-cava-sync/1.0"})
    with urllib.request.urlopen(request, timeout=12) as response:
        data = response.read(12 * 1024 * 1024 + 1)
    if len(data) > 12 * 1024 * 1024:
        raise ValueError("cover image is unexpectedly large")
    temp = target.with_suffix(target.suffix + ".tmp")
    temp.write_bytes(data)
    os.replace(temp, target)
    return target


def palette(image: Path) -> list[str]:
    # Quantize first, following the median-cut palette approach used by Color Thief.
    # This avoids magnifying JPEG noise into a fake, fully-saturated hue.
    image_tool = shutil.which("magick") or shutil.which("convert")
    if image_tool is None:
        raise FileNotFoundError("ImageMagick was not found (need magick or convert)")
    histogram = subprocess.run(
        [
            image_tool, str(image), "-resize", "64x64!", "-alpha", "remove",
            "-colors", "24", "-depth", "8", "-format", "%c", "histogram:info:-",
        ],
        capture_output=True,
        text=True,
        check=True,
        timeout=15,
    ).stdout
    entries: list[tuple[int, float, float, float]] = []
    for line in histogram.splitlines():
        match = re.search(r"\s*(\d+):\s*\((\d+),\s*(\d+),\s*(\d+)", line)
        if not match:
            continue
        count = int(match.group(1))
        rgb = tuple(int(match.group(i)) / 255 for i in (2, 3, 4))
        hue, saturation, value = colorsys.rgb_to_hsv(*rgb)
        entries.append((count, hue, saturation, value))
    if not entries:
        raise ValueError("could not read cover colors")

    total = sum(entry[0] for entry in entries)
    chromatic = [
        entry for entry in entries
        if entry[2] >= .18 and .08 <= entry[3] <= .98
        and entry[0] >= max(10, int(total * .006))
    ]
    if not chromatic:
        shades = ["#34343A", "#484850", "#60606A", "#7A7A84", "#9696A0", "#B2B2BC", "#D0D0D8", "#EEEEF4"]
        return shades

    primary_entry = max(chromatic, key=lambda e: e[0] * e[2] ** .35)
    _, primary, primary_sat, _ = primary_entry
    distinct = [e for e in chromatic if min(abs(e[1] - primary), 1 - abs(e[1] - primary)) >= .09]
    secondary_entry = max(distinct, key=lambda e: e[0] * e[2] ** .35, default=primary_entry)
    _, secondary, secondary_sat, _ = secondary_entry
    primary_sat = min(.88, max(.32, primary_sat))
    secondary_sat = min(.88, max(.32, secondary_sat))
    stops = [
        (primary, .14), (primary, .27), (primary, .42), (primary, .60),
        (secondary, .42), (secondary, .60), (secondary, .78), (secondary, .98),
    ]
    gradient = []
    for index, (hue, value) in enumerate(stops):
        saturation = primary_sat if index < 4 else secondary_sat
        rgb = colorsys.hsv_to_rgb(hue, saturation, value)
        gradient.append("#{:02X}{:02X}{:02X}".format(*(round(channel * 255) for channel in rgb)))
    return gradient


def update_cava(colors: list[str]) -> None:
    text = CAVA.read_text(encoding="utf-8")
    for index, color in enumerate(colors, 1):
        text, count = re.subn(
            rf"(?m)^[ \t]*gradient_color_{index}\s*=.*$",
            f"gradient_color_{index} = '{color}'", text, count=1,
        )
        if count != 1:
            raise RuntimeError(f"Cava gradient_color_{index} setting was not found")
    text, theme_count = re.subn(r"(?m)^[ \t]*;?[ \t]*theme[ \t]*=.*$", "; theme = 'none'", text, count=1)
    if theme_count != 1:
        raise RuntimeError("Cava theme setting was not found")
    fd, temp_name = tempfile.mkstemp(prefix=".config.", dir=CAVA.parent, text=True)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.replace(temp_name, CAVA)
    except Exception:
        try:
            os.unlink(temp_name)
        except OSError:
            pass
        raise


def sync_once() -> bool:
    track = current_art()
    if track is None:
        return False
    art_url, title = track
    key = hashlib.sha256(art_url.encode("utf-8")).hexdigest()
    try:
        existing = json.loads(STATE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        existing = {}
    if existing.get("art_key") == key and existing.get("colors"):
        current = CAVA.read_text(encoding="utf-8")
        already_applied = bool(re.search(r"(?m)^; theme = 'none'\s*$", current)) and all(
            re.search(rf"(?m)^gradient_color_{index}\s*=\s*'{re.escape(color)}'\s*$", current)
            for index, color in enumerate(existing["colors"], 1)
        )
        if already_applied:
            return False
        colors = existing["colors"]
    else:
        image = fetch_art(art_url)
        colors = palette(image)
    update_cava(colors)
    temp = STATE.with_suffix(".json.tmp")
    temp.write_text(
        json.dumps({"art_key": key, "title": title, "colors": colors}) + "\n",
        encoding="utf-8",
    )
    os.replace(temp, STATE)
    log(f"applied cover palette for {title or 'current track'}")
    return True


def main() -> int:
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    with LOCK.open("w") as lock_handle:
        try:
            fcntl.flock(lock_handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return 0
        if "--once" in sys.argv:
            try:
                sync_once()
            except Exception as error:
                log(f"update failed: {error}")
                return 1
            return 0
        while True:
            try:
                sync_once()
            except Exception as error:
                log(f"update failed: {error}")
            time.sleep(POLL_SECONDS)


if __name__ == "__main__":
    raise SystemExit(main())
