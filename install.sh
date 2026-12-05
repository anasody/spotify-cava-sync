#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
home_dir="${HOME:?HOME must be set}"
config_home="${XDG_CONFIG_HOME:-$home_dir/.config}"
local_bin="$home_dir/.local/bin"
service_dir="$config_home/systemd/user"
backup_dir="$home_dir/.local/state/spotify-cava-sync/backups/$(date +%Y%m%d-%H%M%S)"
cava_config="$config_home/cava/config"
service_file="$service_dir/spotify-cava-sync.service"
legacy_service_file="$service_dir/spotify-theme-sync.service"

missing_packages=()
for pair in 'cava:cava' 'playerctl:playerctl' 'python3:python3' 'systemctl:systemd'; do
    command_name="${pair%%:*}"
    package_name="${pair#*:}"
    command -v "$command_name" >/dev/null 2>&1 || missing_packages+=("$package_name")
done
if ! command -v magick >/dev/null 2>&1 && ! command -v convert >/dev/null 2>&1; then
    missing_packages+=(imagemagick)
fi
if ((${#missing_packages[@]})); then
    distro_id=""
    if [[ -r /etc/os-release ]]; then
        distro_id="$(. /etc/os-release; printf '%s %s' "${ID:-}" "${ID_LIKE:-}")"
    fi
    case "${distro_id,,}" in
        *arch*) package_command='sudo pacman -S --needed cava playerctl imagemagick python' ;;
        *fedora*|*rhel*) package_command='sudo dnf install cava playerctl ImageMagick python3' ;;
        *debian*|*ubuntu*) package_command='sudo apt install cava playerctl imagemagick python3' ;;
        *) package_command="Install these packages with your distro's package manager: ${missing_packages[*]}" ;;
    esac
    printf 'Some requirements are missing: %s\n' "${missing_packages[*]}" >&2
    printf 'Install them, then run this installer again:\n  %s\n' "$package_command" >&2
    exit 1
fi
if [[ ! -f "$cava_config" ]]; then
    printf 'Cava config not found at %s. Launch Cava once to create it, quit Cava, then rerun this installer.\n' "$cava_config" >&2
    exit 1
fi
for index in {1..8}; do
    if ! grep -Eq "^[[:space:]]*gradient_color_${index}[[:space:]]*=" "$cava_config"; then
        printf 'Cava config is missing gradient_color_%s.\n' "$index" >&2
        exit 1
    fi
done
if ! grep -Eq '^[[:space:]]*;?[[:space:]]*theme[[:space:]]*=' "$cava_config"; then
    printf 'Cava config is missing a theme setting.\n' >&2
    exit 1
fi

mkdir -p "$local_bin" "$service_dir" "$backup_dir"
for path in "$cava_config" "$local_bin/spotify-cava-sync.py" "$local_bin/spotify-theme-sync.py" "$service_file" "$legacy_service_file"; do
    if [[ -e "$path" ]]; then
        cp -a -- "$path" "$backup_dir/$(basename "$path")"
    fi
done

# Cava needs live-config enabled to reload the changing gradient automatically.
python3 - "$cava_config" <<'PY'
import os
import re
import sys
import tempfile
from pathlib import Path

config_path = Path(sys.argv[1])
text = config_path.read_text(encoding="utf-8")
general = re.search(r"(?m)^[ \t]*\[general\][ \t]*$", text)
if general is None:
    raise SystemExit("Cava config has no [general] section; add live-config = 1 there.")
next_section = re.search(r"(?m)^[ \t]*\[", text[general.end():])
section_end = general.end() + next_section.start() if next_section else len(text)
section = text[general.end():section_end]
setting = re.compile(r"(?m)^[ \t]*;?[ \t]*live[-_]config[ \t]*=.*$")
if setting.search(section):
    section = setting.sub("live-config = 1", section, count=1)
else:
    section = "\nlive-config = 1\n" + section
updated = text[:general.end()] + section + text[section_end:]
fd, temporary_name = tempfile.mkstemp(prefix=".cava-config.", dir=config_path.parent)
try:
    os.fchmod(fd, config_path.stat().st_mode & 0o777)
    with os.fdopen(fd, "w", encoding="utf-8") as handle:
        handle.write(updated)
    os.replace(temporary_name, config_path)
except Exception:
    try:
        os.unlink(temporary_name)
    except OSError:
        pass
    raise
PY

# Replace the earlier Cava service without leaving two palette writers running.
systemctl --user disable --now spotify-theme-sync.service 2>/dev/null || true
systemctl --user disable --now spotify-cava-sync.service 2>/dev/null || true
rm -f "$legacy_service_file"
rm -f "$local_bin/spotify-theme-sync.py"
install -m 755 "$project_dir/bin/spotify-cava-sync.py" "$local_bin/spotify-cava-sync.py"
install -m 644 "$project_dir/systemd/spotify-cava-sync.service" "$service_file"
systemctl --user daemon-reload
systemctl --user enable --now spotify-cava-sync.service

printf 'Cava Spotify sync installed. Live config enabled. Backup: %s\n' "$backup_dir"
printf 'Log: %s/spotify-theme/sync.log\n' "${XDG_CACHE_HOME:-$home_dir/.cache}"
