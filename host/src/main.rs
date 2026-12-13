mod protocol;
mod usbip;
mod usbmuxd;

use std::collections::HashMap;
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

use clap::Parser;
use tokio::io::{AsyncRead, AsyncWrite};
use tokio::net::TcpStream;
use tokio::sync::Mutex;
use tokio::time::{interval, sleep};

use crate::protocol::{
    FLAG_IN_RANGE, FLAG_TIP_CONTACT, Frame, HostStatusPayload, PencilReport, PongPayload,
    read_frame, write_frame,
};
use crate::usbip::{
    TABLET_NAME, VirtualTablet, check_vhci_accessible, find_hidraw_path,
    is_otd_virtual_device_present,
};
use crate::usbmuxd::{AttachedDevice, UsbmuxEvent, connect_device, next_event, open_listener};

#[derive(Parser, Debug)]
#[command(
    name = "upad-host",
    version,
    about = "uPad Linux host for usbmuxd and OpenTabletDriver"
)]
struct Cli {
    #[arg(long, default_value_t = 49200)]
    port: u16,

    #[arg(long, default_value = "/var/run/usbmuxd")]
    usbmuxd_socket: PathBuf,

    #[arg(long)]
    tcp: Option<String>,

    #[arg(long)]
    check: bool,
}

struct HostState {
    tablet: Mutex<VirtualTablet>,
    packets_forwarded: AtomicU64,
}

impl HostState {
    fn new(tablet: VirtualTablet) -> Self {
        Self {
            tablet: Mutex::new(tablet),
            packets_forwarded: AtomicU64::new(0),
        }
    }

    fn build_status(&self) -> HostStatusPayload {
        let hidraw_path = find_hidraw_path().unwrap_or_else(|| "none".to_string());
        let otd_detected = is_otd_virtual_device_present();
        HostStatusPayload {
            uhid_active: true,
            otd_detected,
            packets_forwarded: self.packets_forwarded.load(Ordering::Relaxed),
            hidraw_path,
            tablet_name: TABLET_NAME.to_string(),
        }
    }
}

fn run_check(usbmuxd_socket: &Path) -> i32 {
    let mut exit_code = 0;

    match check_vhci_accessible() {
        Ok(()) => println!("vhci_hcd: ok (/sys/devices/platform/vhci_hcd.0 accessible)"),
        Err(e) => {
            println!("vhci_hcd: error ({e})");
            println!("hint: load vhci-hcd and install host/99-vhci.rules to /etc/udev/rules.d/");
            exit_code = 1;
        }
    }

    if usbmuxd_socket.exists() {
        println!("usbmuxd: ok ({})", usbmuxd_socket.display());
    } else {
        println!("usbmuxd: missing ({})", usbmuxd_socket.display());
        exit_code = 1;
    }

    match find_hidraw_path() {
        Some(path) => println!("hidraw: active ({path})"),
        None => println!("hidraw: not created (start upad-host first)"),
    }

    if is_otd_virtual_device_present() {
        println!("otd: virtual tablet detected");
    } else {
        println!("otd: virtual tablet not present");
    }

    exit_code
}

async fn handle_stream<S>(stream: S, state: Arc<HostState>) -> io::Result<()>
where
    S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
{
    let (mut reader, mut writer) = tokio::io::split(stream);
    let initial_status = Frame::HostStatus(state.build_status());
    write_frame(&mut writer, &initial_status).await?;

    let writer = Arc::new(Mutex::new(writer));
    let mut status_tick = interval(Duration::from_secs(1));

    loop {
        tokio::select! {
            _ = status_tick.tick() => {
                let status = Frame::HostStatus(state.build_status());
                let mut guard = writer.lock().await;
                write_frame(&mut *guard, &status).await?;
            }
            frame_res = read_frame(&mut reader) => {
                let frame = frame_res?;
                match frame {
                    Frame::Hello(hello) => {
                        println!(
                            "connected: {} (proto v{}, aspect {:.3}, caps {:#06x})",
                            hello.device_name,
                            hello.protocol_version,
                            hello.aspect_ratio,
                            hello.capabilities
                        );
                        let status = Frame::HostStatus(state.build_status());
                        let mut guard = writer.lock().await;
                        write_frame(&mut *guard, &status).await?;
                    }
                    Frame::PencilReport(report) => {
                        {
                            let mut tablet = state.tablet.lock().await;
                            tablet.send_pencil_report(&report)?;
                        }
                        state.packets_forwarded.fetch_add(1, Ordering::Relaxed);
                    }
                    Frame::Ping(ping) => {
                        let pong = Frame::Pong(PongPayload {
                            seq: ping.seq,
                            client_time_us: ping.client_time_us,
                            otd_ready: is_otd_virtual_device_present(),
                            uhid_active: true,
                        });
                        let mut guard = writer.lock().await;
                        write_frame(&mut *guard, &pong).await?;
                    }
                    Frame::TestPulse { mode } => {
                        if mode == 1 {
                            let mut tablet = state.tablet.lock().await;
                            let hover = PencilReport {
                                seq: 0,
                                timestamp_us: 0,
                                x_norm: 0.5,
                                y_norm: 0.5,
                                pressure: 0.0,
                                tilt_x_deg: 0.0,
                                tilt_y_deg: 0.0,
                                hover_distance: 0.25,
                                roll_deg: 0.0,
                                flags: FLAG_IN_RANGE,
                            };
                            tablet.send_pencil_report(&hover)?;
                            let tap = PencilReport {
                                pressure: 0.25,
                                hover_distance: 0.0,
                                flags: FLAG_IN_RANGE | FLAG_TIP_CONTACT,
                                ..hover
                            };
                            tablet.send_pencil_report(&tap)?;
                            tablet.send_proximity_leave()?;
                            state.packets_forwarded.fetch_add(3, Ordering::Relaxed);
                        }
                        let status = Frame::HostStatus(state.build_status());
                        let mut guard = writer.lock().await;
                        write_frame(&mut *guard, &status).await?;
                    }
                    Frame::Pong(_) | Frame::HostStatus(_) => {}
                }
            }
        }
    }
}

async fn run_tcp_loop(addr: String, state: Arc<HostState>) {
    loop {
        match TcpStream::connect(&addr).await {
            Ok(stream) => {
                let _ = stream.set_nodelay(true);
                println!("tcp connected to {addr}");
                if let Err(e) = handle_stream(stream, Arc::clone(&state)).await {
                    println!("tcp session ended: {e}");
                }
                let mut tablet = state.tablet.lock().await;
                let _ = tablet.send_proximity_leave();
            }
            Err(e) => {
                eprintln!("tcp connect to {addr} failed: {e}");
            }
        }
        sleep(Duration::from_millis(750)).await;
    }
}

async fn run_device_session(
    socket_path: PathBuf,
    device: AttachedDevice,
    port: u16,
    state: Arc<HostState>,
) {
    println!(
        "device attached: id={} serial={} type={}",
        device.device_id, device.serial, device.connection_type
    );
    loop {
        match connect_device(&socket_path, device.device_id, port).await {
            Ok(stream) => {
                println!(
                    "usbmuxd tunnel open: device={} port={port}",
                    device.device_id
                );
                if let Err(e) = handle_stream(stream, Arc::clone(&state)).await {
                    println!("device {} session ended: {e}", device.device_id);
                }
                let mut tablet = state.tablet.lock().await;
                let _ = tablet.send_proximity_leave();
                sleep(Duration::from_millis(400)).await;
            }
            Err(_) => {
                sleep(Duration::from_millis(500)).await;
            }
        }
    }
}

async fn run_usbmuxd_loop(socket_path: PathBuf, port: u16, state: Arc<HostState>) {
    let mut active_tasks: HashMap<u32, tokio::task::JoinHandle<()>> = HashMap::new();

    loop {
        match open_listener(&socket_path).await {
            Ok(mut listener) => {
                println!(
                    "listening on {} for iPadOS port {port}",
                    socket_path.display()
                );
                loop {
                    match next_event(&mut listener).await {
                        Ok(UsbmuxEvent::Attached(device)) => {
                            if device.connection_type != "USB" {
                                continue;
                            }
                            if let Some(old) = active_tasks.remove(&device.device_id) {
                                old.abort();
                            }
                            let id = device.device_id;
                            let sock = socket_path.clone();
                            let st = Arc::clone(&state);
                            let handle = tokio::spawn(async move {
                                run_device_session(sock, device, port, st).await;
                            });
                            active_tasks.insert(id, handle);
                        }
                        Ok(UsbmuxEvent::Detached { device_id }) => {
                            if let Some(handle) = active_tasks.remove(&device_id) {
                                handle.abort();
                                println!("device detached: id={device_id}");
                            }
                        }
                        Err(e) => {
                            eprintln!("usbmuxd listener error: {e}");
                            break;
                        }
                    }
                }
                for (_, handle) in active_tasks.drain() {
                    handle.abort();
                }
            }
            Err(e) => {
                eprintln!("waiting for usbmuxd at {}: {e}", socket_path.display());
            }
        }
        sleep(Duration::from_secs(2)).await;
    }
}

#[tokio::main]
async fn main() {
    let cli = Cli::parse();

    if cli.check {
        std::process::exit(run_check(&cli.usbmuxd_socket));
    }

    let tablet = match VirtualTablet::create() {
        Ok(tablet) => tablet,
        Err(e) => {
            eprintln!("failed to attach virtual USB tablet via vhci_hcd: {e}");
            eprintln!(
                "load vhci-hcd and install host/99-vhci.rules to /etc/udev/rules.d/99-vhci.rules"
            );
            std::process::exit(1);
        }
    };

    for _ in 0..10 {
        if find_hidraw_path().is_some() {
            break;
        }
        sleep(Duration::from_millis(50)).await;
    }

    println!(
        "virtual tablet active: {TABLET_NAME} (hidraw: {})",
        find_hidraw_path().unwrap_or_else(|| "pending".to_string())
    );

    let state = Arc::new(HostState::new(tablet));

    let runner = if let Some(addr) = cli.tcp {
        tokio::spawn(run_tcp_loop(addr, Arc::clone(&state)))
    } else {
        tokio::spawn(run_usbmuxd_loop(
            cli.usbmuxd_socket,
            cli.port,
            Arc::clone(&state),
        ))
    };

    let _ = tokio::signal::ctrl_c().await;
    runner.abort();
    println!("shutting down");
    let _ = io::stdout().flush();
}
