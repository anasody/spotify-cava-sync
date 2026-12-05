#!/usr/bin/env bash
set -euo pipefail

home_dir="${HOME:?HOME must be set}"
config_home="${XDG_CONFIG_HOME:-$home_dir/.config}"
systemctl --user disable --now spotify-cava-sync.service 2>/dev/null || true
systemctl --user disable --now spotify-theme-sync.service 2>/dev/null || true
rm -f -- "$config_home/systemd/user/spotify-cava-sync.service" \
    "$config_home/systemd/user/spotify-theme-sync.service" \
    "$home_dir/.local/bin/spotify-cava-sync.py" \
    "$home_dir/.local/bin/spotify-theme-sync.py"
systemctl --user daemon-reload
printf 'Removed the Spotify Cava sync service.\n'
printf 'Cava keeps its last palette; restore a prior config from ~/.local/state/spotify-cava-sync/backups/ if desired.\n'
