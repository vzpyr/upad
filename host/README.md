# uPad Linux Host

Rust host bridging Apple Pencil data from the iPadOS uPad app over `usbmuxd` into a virtual USB tablet via Linux `vhci_hcd` (USB/IP), recognized natively by OpenTabletDriver and automatically mapped to OTD's active tablet area.

## Prerequisites

1. Install and start `usbmuxd` so `/var/run/usbmuxd` is available.
2. Install OpenTabletDriver (`otd-daemon`) and ensure your user is in the `input` group.
3. Generate and install the `vhci_hcd` module-load config and udev rule:

```bash
cd host
cargo run --release -- --generate-rules /tmp/upad-rules
sudo cp /tmp/upad-rules/vhci-hcd.conf /etc/modules-load.d/vhci-hcd.conf
sudo modprobe vhci-hcd
sudo cp /tmp/upad-rules/99-vhci.rules /etc/udev/rules.d/99-vhci.rules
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

- `--tablet <id>`: Emulated OTD tablet profile (e.g. `wacom-pth-860`, `wacom-pth-660`, `wacom-ctl-6100`, `xp-pen-deco-01-v3`).
- `--list-tablets [FILTER]`: List all 97 supported emulated tablet profiles (optionally filtered).
- `--generate-rules [DIR]`: Generate `99-vhci.rules` and `vhci-hcd.conf` into `DIR` (defaults to `.`) and print install commands.
- `--port 49200`: TCP port forwarded to the iPadOS app over `usbmuxd`.
- `--usbmuxd-socket /var/run/usbmuxd`: Path to the `usbmuxd` Unix socket.
- `--tcp 127.0.0.1:49200`: Connect over direct TCP instead of `usbmuxd` for local testing.
- `--check`: Verify `vhci_hcd`, `usbmuxd`, `/dev/hidraw*`, and OpenTabletDriver virtual device status.
