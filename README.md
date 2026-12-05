<div align="center">
  <img src="assets/banner.png" alt="Spotify Cava Sync — match Cava colors to Spotify artwork" width="100%">
  <p><strong>Your currently playing album art, turned into a live Cava gradient.</strong></p>
  <p>Small · automatic · no Spotify API key</p>
  <p><a href="#install">Install</a> · <a href="#screenshots">Screenshots</a> · <a href="#troubleshooting">Troubleshooting</a></p>
</div>

Spotify Cava Sync reads the current Spotify artwork from Linux's MPRIS player metadata, builds a smooth eight-color palette, and updates Cava for you. It runs quietly in the background and keeps the last palette when Spotify is paused.

## Screenshots

<div align="center">
  <table>
    <tr>
      <td width="50%"><img src="assets/screenshots/01-blue-palette.png" alt="Cava gradient matched to blue Spotify artwork"><br><sub>Cool blue artwork</sub></td>
      <td width="50%"><img src="assets/screenshots/02-warm-palette.png" alt="Cava gradient matched to warm Spotify artwork"><br><sub>Warm artwork</sub></td>
    </tr>
    <tr>
      <td width="50%"><img src="assets/screenshots/03-gold-palette.png" alt="Cava gradient matched to gold Spotify artwork"><br><sub>Gold artwork</sub></td>
      <td width="50%"><img src="assets/screenshots/04-rose-palette.png" alt="Cava gradient matched to rose Spotify artwork"><br><sub>Rose artwork</sub></td>
    </tr>
  </table>
</div>

## Install

### CachyOS or Arch Linux

1. Install the requirements:

   ```bash
   sudo pacman -S --needed cava playerctl imagemagick python github-cli git
   ```

2. Sign in to GitHub CLI if needed, then clone and install:

   ```bash
   gh auth login -h github.com
   gh repo clone anasody/spotify-cava-sync
   cd spotify-cava-sync
   ./install.sh
   ```

   Skip the sign-in command if `gh auth status` already shows your account. The project is private while it is being reviewed, so GitHub access is needed to clone it.

If this is your first time using Cava, launch `cava` once and quit it so it creates its config. Then run the installer. Arch packages for [Cava](https://archlinux.org/packages/extra/x86_64/cava/), [playerctl](https://archlinux.org/packages/extra/x86_64/playerctl/), and [ImageMagick](https://archlinux.org/packages/extra/x86_64/imagemagick/) are available in the official repositories.

The installer checks your Cava config, backs it up, enables Cava's live config reload, installs the background user service, and starts it. You do not need `sudo` for the installer itself. Your backup is saved under `~/.local/state/spotify-cava-sync/backups/`.

### Other Linux distributions

Install Cava, `playerctl`, ImageMagick, Python 3, and systemd using your distribution's package manager, then run the same `gh repo clone` and `./install.sh` steps. The color picker accepts either ImageMagick 7's `magick` command or ImageMagick 6's `convert` command.

## Check that it is running

Start Spotify and play a track, then check the service:

```bash
systemctl --user status spotify-cava-sync.service
```

Watch updates and errors:

```bash
tail -f "${XDG_CACHE_HOME:-$HOME/.cache}/spotify-theme/sync.log"
```

To apply the current cover once without waiting for the background service:

```bash
~/.local/bin/spotify-cava-sync.py --once
```

## Troubleshooting

- **No colors change:** make sure Spotify is playing and appears in `playerctl -l`.
- **The service will not start:** check `systemctl --user status spotify-cava-sync.service` and the sync log above.
- **Cava does not refresh:** confirm `live-config = 1` is in the `[general]` section of your Cava config. The installer sets it automatically.
- **A Cava setting is missing:** the config needs `gradient_color_1` through `gradient_color_8` and a `theme` setting. The installer reports which setting it cannot find.
- **Artwork download fails:** check the sync log and make sure Spotify can load the album artwork.

## Uninstall

From the cloned project folder, run:

```bash
./uninstall.sh
```

This stops and removes the sync service and script. Cava keeps the last colors. To restore your previous Cava config, copy `config` from the newest directory under `~/.local/state/spotify-cava-sync/backups/` to `~/.config/cava/config` (or `$XDG_CONFIG_HOME/cava/config`).

## What it does

Every few seconds, the service reads Spotify's artwork URL through `playerctl`. ImageMagick reduces the cover to a small color palette; the script ignores tiny color specks and near-gray JPEG noise, then builds an eight-stop gradient from the strongest distinct hues. The gradient is written into Cava's config, which Cava reloads automatically.

Artwork, state, and logs stay in your local cache at `~/.cache/spotify-theme/` (or `$XDG_CACHE_HOME/spotify-theme/`). Spotify account credentials are not used or stored.

## License

No license has been selected yet. Until one is added, all rights remain with the author.
