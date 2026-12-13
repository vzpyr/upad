# uPad Linux Host

Rust host bridging Apple Pencil data from the iPadOS uPad app over `usbmuxd` into a virtual `/dev/uhid` tablet (`Wacom PTH-860`) recognized natively by OpenTabletDriver.

## Prerequisites

1. Install and start `usbmuxd` so `/var/run/usbmuxd` is available.
2. Install OpenTabletDriver (`otd-daemon`) and ensure your user is in the `input` group (or using `uaccess` desktop session).
3. Load the `uhid` kernel module and install the udev rule so `/dev/uhid` and the virtual `hidraw` device are accessible without root:

```bash
echo uhid | sudo tee /etc/modules-load.d/uhid.conf
sudo modprobe uhid
sudo cp host/99-uhid.rules /etc/udev/rules.d/99-uhid.rules
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=misc --subsystem-match=hidraw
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
- `--check`: Verify `/dev/uhid`, `usbmuxd`, and OpenTabletDriver virtual device status.
