# Spotify Cava Sync

Spotify Cava Sync automatically colors Cava's gradient from the artwork of the currently playing Spotify track. It reads Spotify's local MPRIS metadata through `playerctl`, extracts a small cover palette with ImageMagick, and updates Cava's configuration. It needs no Spotify API key.

## Requirements

- Linux with a systemd user session
- Spotify desktop with MPRIS metadata
- Cava
- `playerctl`
- ImageMagick 7 (`magick` command)
- Python 3 and Bash

## Install

Install the requirements with your Linux distribution's package manager, then run:

```bash
./install.sh
```

The installer checks that Cava has `gradient_color_1` through `gradient_color_8` and a `theme` setting. Before replacing files, it saves copies in `~/.local/state/spotify-cava-sync/backups/`. It installs and starts a systemd user service that checks for Spotify artwork every three seconds.

For Cava to pick up changes without restarting, enable live configuration in `~/.config/cava/config`:

```ini
live_config = 1
```

If your config is elsewhere, use `$XDG_CONFIG_HOME/cava/config`. Restart Cava after changing this setting.

## Check status and logs

```bash
systemctl --user status spotify-cava-sync.service
tail -f "${XDG_CACHE_HOME:-$HOME/.cache}/spotify-theme/sync.log"
```

To apply the currently playing cover once:

```bash
~/.local/bin/spotify-cava-sync.py --once
```

## How it works

The script reads the Spotify artwork URL from MPRIS, downloads the cover when needed, and uses ImageMagick to reduce it to a compact palette. It filters out tiny color specks and near-gray image noise, then builds an eight-stop gradient from the strongest distinct hues. While Spotify is paused, it keeps the last track's colors.

The cover cache, state, and log are stored under `${XDG_CACHE_HOME:-$HOME/.cache}/spotify-theme/`. The service only edits Cava's gradient colors and its named theme setting.

## Uninstall

```bash
./uninstall.sh
```

Uninstall stops and removes the service and script. Cava keeps the last applied colors. To restore your previous Cava configuration, copy `config` from the newest backup directory to its original location.

## License

No license has been selected yet. Until one is added, all rights remain with the author.
