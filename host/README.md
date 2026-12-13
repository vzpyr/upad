# uPad Linux Host

Rust host bridging Apple Pencil data from the iPadOS uPad app over `usbmuxd` into a virtual USB `Wacom PTH-860` tablet via Linux `vhci_hcd` (USB/IP), recognized natively by OpenTabletDriver.

## Prerequisites

1. Install and start `usbmuxd` so `/var/run/usbmuxd` is available.
2. Install OpenTabletDriver (`otd-daemon`) and ensure your user is in the `input` group.
3. Load the `vhci-hcd` kernel module and install the udev rule so `/sys/devices/platform/vhci_hcd.0/attach` and `detach` are accessible without root:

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

- `--port 49200`: TCP port forwarded to the iPadOS app over `usbmuxd`.
- `--usbmuxd-socket /var/run/usbmuxd`: Path to the `usbmuxd` Unix socket.
- `--tcp 127.0.0.1:49200`: Connect over direct TCP instead of `usbmuxd` for local testing.
- `--check`: Verify `vhci_hcd`, `usbmuxd`, `/dev/hidraw*`, and OpenTabletDriver virtual device status.
