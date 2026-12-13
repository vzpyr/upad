# uPad Linux Host

Rust host bridging Apple Pencil data from the iPadOS uPad app over `usbmuxd` into a virtual USB tablet via Linux `vhci_hcd` (USB/IP), recognized natively by OpenTabletDriver and automatically mapped to OTD's active tablet area.

## Prerequisites

1. Install and start `usbmuxd` so `/var/run/usbmuxd` is available.
2. Install OpenTabletDriver (`otd-daemon`) and ensure your user is in the `input` group.
3. Load the `vhci-hcd` kernel module and install [99-vhci.rules](99-vhci.rules) so `/sys/devices/platform/vhci_hcd.0/attach` and `detach` are accessible without root:

```bash
echo vhci-hcd | sudo tee /etc/modules-load.d/vhci-hcd.conf
sudo modprobe vhci-hcd
sudo cp host/99-vhci.rules /etc/udev/rules.d/99-vhci.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=platform --attr-match=driver=vhci_hcd
```

## Build and Run

```bash
cd host
cargo build --release
cargo run --release -- --check
cargo run --release
```

### Options

- `--tablet <id>`: Emulated OTD tablet profile (e.g. `wacom-pth-860`, `wacom-pth-660`, `wacom-ctl-6100`, `xp-pen-star-g960`).
- `--list-tablets [FILTER]`: List all 97 supported emulated tablet profiles (optionally filtered).
- `--smooth <off|low|balanced|smooth>`: Enable host-side cursor smoothing (One Euro Filter resampled at `--rate` Hz, default `off`).
- `--rate <hz>`: Output resampling rate in Hz when smoothing is enabled (default `240`).
- `--port 49200`: TCP port forwarded to the iPadOS app over `usbmuxd`.
- `--usbmuxd-socket /var/run/usbmuxd`: Path to the `usbmuxd` Unix socket.
- `--tcp 127.0.0.1:49200`: Connect over direct TCP instead of `usbmuxd` for local testing.
- `--check`: Verify `vhci_hcd`, `usbmuxd`, `/dev/hidraw*`, and OpenTabletDriver virtual device status.
