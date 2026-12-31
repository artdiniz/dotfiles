# Mullvad VPN

## macOS vmnet (UTM) Routing Sync

Keeps macOS `vmnet` (`Shared Network` / `bridge100`, `192.168.64.0/24`) NAT in sync with Mullvad VPN on UTM (Apple Virtualization).

A root `LaunchDaemon` (`com.artdiniz.vmnet-mullvad-sync`) runs `/usr/local/bin/artdiniz-vmnet-mullvad-sync.sh` at boot and whenever `/Library/Preferences/SystemConfiguration/NetworkInterfaces.plist` or `/var/run/resolv.conf` changes. The script:

1. Ensures kernel IP forwarding is enabled (`net.inet.ip.forwarding=1`).
2. Detects the active interface routing public internet traffic (`route -n get 1.1.1.1`), resolving to `utunX` when Mullvad is connected or the active physical interface (e.g., `en0`/`en1`) when disconnected.
3. Loads `nat on <ACTIVE_IF> from 192.168.64.0/24 to any -> (<ACTIVE_IF>)` into the `com.apple.internet-sharing` `pf` anchor.

### Manual Prerequisites

- **Host (Mullvad VPN):** Enable **Local network sharing** in Mullvad VPN settings.
- **Guest VM (DNS):** Configure DNS servers in exact order:
  1. `10.64.0.1` (Mullvad internal DNS)
  2. `192.168.64.1` (macOS `vmnet` gateway fallback when Mullvad is off)

### Usage

Install or reload:

```sh
./programs/mullvad/postinstall.vmnet-sync.sh
```

Or via the dotfiles runner:

```sh
./.src/postinstall.sh mullvad
```

Uninstall:

```sh
./programs/mullvad/uninstall.vmnet-sync.sh
```

Or via the dotfiles runner:

```sh
./.src/uninstall.sh mullvad
```

Files are copied with `root:wheel` ownership (`0755` for the script, `0644` for the plist) rather than symlinked because macOS `launchd` rejects symlinks for system `LaunchDaemons`.

### Verification

```sh
sudo launchctl print system/com.artdiniz.vmnet-mullvad-sync
sudo pfctl -a com.apple.internet-sharing -s nat
tail -f /var/log/com.artdiniz.vmnet-mullvad-sync.log
```
