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

for command_name in python3 playerctl magick systemctl; do
    if ! command -v "$command_name" >/dev/null 2>&1; then
        printf 'Missing required command: %s\n' "$command_name" >&2
        exit 1
    fi
done
if [[ ! -f "$cava_config" ]]; then
    printf 'Cava config not found at %s. Install/configure Cava first.\n' "$cava_config" >&2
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

# Replace the earlier Cava service without leaving two palette writers running.
systemctl --user disable --now spotify-theme-sync.service 2>/dev/null || true
systemctl --user disable --now spotify-cava-sync.service 2>/dev/null || true
rm -f "$legacy_service_file"
rm -f "$local_bin/spotify-theme-sync.py"
install -m 755 "$project_dir/bin/spotify-cava-sync.py" "$local_bin/spotify-cava-sync.py"
install -m 644 "$project_dir/systemd/spotify-cava-sync.service" "$service_file"
systemctl --user daemon-reload
systemctl --user enable --now spotify-cava-sync.service

printf 'Cava Spotify sync installed. Backup: %s\n' "$backup_dir"
printf 'Log: %s/spotify-theme/sync.log\n' "${XDG_CACHE_HOME:-$home_dir/.cache}"
