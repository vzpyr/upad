mod otd;
mod protocol;
mod smoother;
mod tablets;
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
use tokio::sync::{Mutex, RwLock};
use tokio::time::{interval, sleep};

use crate::otd::{TabletArea, query_active_tablet_area};
use crate::protocol::{
    FLAG_IN_RANGE, FLAG_TIP_CONTACT, Frame, HostStatusPayload, PencilReport, PongPayload,
    read_frame, write_frame,
};
use crate::smoother::{CursorSmoother, SmoothingMode};
use crate::tablets::{TABLET_PROFILES, TabletProfile, resolve_tablet_profile};
use crate::usbip::{VirtualTablet, find_hidraw_path, is_otd_virtual_device_present};
use crate::usbmuxd::{AttachedDevice, UsbmuxEvent, connect_device, next_event, open_listener};

const USBMUXD_SOCKET_PATH: &str = "/var/run/usbmuxd";

#[derive(Parser, Debug)]
#[command(
    name = "upad-host",
    version,
    about = "Bridge iPadOS Apple Pencil input over usbmuxd to OpenTabletDriver"
)]
struct Cli {
    #[arg(
        short,
        long,
        value_name = "PORT",
        default_value_t = 49200,
        value_parser = clap::value_parser!(u16).range(1..=65535),
        help = "TCP port on the iPadOS device"
    )]
    port: u16,

    #[arg(
        short,
        long,
        value_name = "ID",
        default_value = "pth-860",
        help = "OpenTabletDriver tablet profile to emulate"
    )]
    tablet: String,

    #[arg(
        short,
        long,
        value_enum,
        value_name = "MODE",
        default_value_t = SmoothingMode::Off,
        help = "Output cursor smoothing preset"
    )]
    smooth: SmoothingMode,

    #[arg(
        short,
        long,
        value_name = "HZ",
        default_value_t = 240,
        value_parser = clap::value_parser!(u16).range(60..=500),
        help = "Output resampling rate in Hz when smoothing is active"
    )]
    rate: u16,

    #[arg(
        short,
        long,
        help = "List supported OpenTabletDriver tablet profiles and exit"
    )]
    list_tablets: bool,
}

struct HostState {
    profile: &'static TabletProfile,
    tablet: Mutex<VirtualTablet>,
    area: RwLock<TabletArea>,
    smoother: Mutex<CursorSmoother>,
    smoothing_mode: SmoothingMode,
    output_rate_hz: u16,
    packets_forwarded: AtomicU64,
}

impl HostState {
    fn new(
        tablet: VirtualTablet,
        initial_area: TabletArea,
        smoothing_mode: SmoothingMode,
        output_rate_hz: u16,
    ) -> Self {
        let profile = tablet.profile();
        Self {
            profile,
            tablet: Mutex::new(tablet),
            area: RwLock::new(initial_area),
            smoother: Mutex::new(CursorSmoother::default()),
            smoothing_mode,
            output_rate_hz: output_rate_hz.clamp(60, 500),
            packets_forwarded: AtomicU64::new(0),
        }
    }

    async fn build_status(&self) -> HostStatusPayload {
        let hidraw_path = find_hidraw_path(self.profile).unwrap_or_else(|| "none".to_string());
        let otd_detected = is_otd_virtual_device_present();
        let active_aspect_ratio = self.area.read().await.aspect_ratio();
        HostStatusPayload {
            uhid_active: true,
            otd_detected,
            active_aspect_ratio,
            packets_forwarded: self.packets_forwarded.load(Ordering::Relaxed),
            hidraw_path,
            tablet_name: self.profile.otd_name.to_string(),
        }
    }
}

fn run_list_tablets() {
    let stdout = io::stdout();
    let mut out = io::BufWriter::new(stdout.lock());
    if let Err(e) = writeln!(
        out,
        "{:<32} {:<30} {:<18} {:<7} Pressure",
        "ID", "Tablet", "Dimensions", "Ratio"
    ) {
        if e.kind() == io::ErrorKind::BrokenPipe {
            return;
        }
        eprintln!("Could not write tablet list: {e}");
        std::process::exit(1);
    }
    for profile in TABLET_PROFILES {
        let dims = format!("{:.1} × {:.1} mm", profile.width_mm, profile.height_mm);
        if let Err(e) = writeln!(
            out,
            "{:<32} {:<30} {:<18} {:<7.3} {}",
            profile.id,
            profile.otd_name,
            dims,
            profile.width_mm / profile.height_mm,
            profile.max_pressure
        ) {
            if e.kind() == io::ErrorKind::BrokenPipe {
                return;
            }
            eprintln!("Could not write tablet list: {e}");
            std::process::exit(1);
        }
    }
    let _ = out.flush();
}

async fn run_smoother_loop(state: Arc<HostState>) {
    let dt = 1.0 / f32::from(state.output_rate_hz);
    let mut tick = interval(Duration::from_secs_f32(dt));
    loop {
        tick.tick().await;
        let next_report = {
            let mut smoother = state.smoother.lock().await;
            smoother.tick(dt, state.smoothing_mode)
        };
        if let Some(report) = next_report {
            let mut tablet = state.tablet.lock().await;
            if tablet.send_pencil_report(&report).is_ok() {
                state.packets_forwarded.fetch_add(1, Ordering::Relaxed);
            }
        }
    }
}

async fn run_otd_area_sync(state: Arc<HostState>) {
    let mut tick = interval(Duration::from_secs(2));
    loop {
        tick.tick().await;
        let next_area = query_active_tablet_area(state.profile).await;
        let mut guard = state.area.write().await;
        if *guard != next_area {
            *guard = next_area;
        }
    }
}

async fn handle_stream<S>(stream: S, state: Arc<HostState>) -> io::Result<()>
where
    S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
{
    let (mut reader, mut writer) = tokio::io::split(stream);
    let initial_status = Frame::HostStatus(state.build_status().await);
    write_frame(&mut writer, &initial_status).await?;

    let writer = Arc::new(Mutex::new(writer));
    let mut status_tick = interval(Duration::from_secs(1));

    loop {
        tokio::select! {
            _ = status_tick.tick() => {
                let status = Frame::HostStatus(state.build_status().await);
                let mut guard = writer.lock().await;
                write_frame(&mut *guard, &status).await?;
            }
            frame_res = read_frame(&mut reader) => {
                let frame = frame_res?;
                match frame {
                    Frame::Hello(hello) => {
                        println!(
                            "Client ready: {} (protocol v{}, aspect {:.3}, capabilities {:#06x})",
                            hello.device_name,
                            hello.protocol_version,
                            hello.aspect_ratio,
                            hello.capabilities
                        );
                        let status = Frame::HostStatus(state.build_status().await);
                        let mut guard = writer.lock().await;
                        write_frame(&mut *guard, &status).await?;
                    }
                    Frame::PencilReport(mut report) => {
                        let area = *state.area.read().await;
                        let (x_mapped, y_mapped) =
                            area.map_norm(state.profile, report.x_norm, report.y_norm);
                        report.x_norm = x_mapped;
                        report.y_norm = y_mapped;
                        let immediate = {
                            let mut smoother = state.smoother.lock().await;
                            smoother.push_target(report, state.smoothing_mode)
                        };
                        if let Some(out) = immediate {
                            {
                                let mut tablet = state.tablet.lock().await;
                                tablet.send_pencil_report(&out)?;
                            }
                            state.packets_forwarded.fetch_add(1, Ordering::Relaxed);
                        }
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
                            let area = *state.area.read().await;
                            let (cx, cy) = area.map_norm(state.profile, 0.5, 0.5);
                            let mut tablet = state.tablet.lock().await;
                            let hover = PencilReport {
                                seq: 0,
                                timestamp_us: 0,
                                x_norm: cx,
                                y_norm: cy,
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
                        let status = Frame::HostStatus(state.build_status().await);
                        let mut guard = writer.lock().await;
                        write_frame(&mut *guard, &status).await?;
                    }
                    Frame::Pong(_) | Frame::HostStatus(_) => {}
                }
            }
        }
    }
}

async fn run_device_session(
    socket_path: PathBuf,
    device: AttachedDevice,
    port: u16,
    state: Arc<HostState>,
) {
    println!(
        "Device attached (ID {}, serial {}, {})",
        device.device_id, device.serial, device.connection_type
    );
    loop {
        match connect_device(&socket_path, device.device_id, port).await {
            Ok(stream) => {
                println!(
                    "Connected to iPadOS port {port} (device {})",
                    device.device_id
                );
                if let Err(e) = handle_stream(stream, Arc::clone(&state)).await {
                    println!("Session ended for device {}: {e}", device.device_id);
                }
                state.smoother.lock().await.reset();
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
                    "Listening on {} for iPadOS port {port}",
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
                                println!("Device detached (ID {device_id})");
                            }
                        }
                        Err(e) => {
                            eprintln!("Could not read usbmuxd events: {e}");
                            break;
                        }
                    }
                }
                for (_, handle) in active_tasks.drain() {
                    handle.abort();
                }
            }
            Err(e) => {
                eprintln!("Waiting for usbmuxd at {}: {e}", socket_path.display());
            }
        }
        sleep(Duration::from_secs(2)).await;
    }
}

#[tokio::main]
async fn main() {
    let cli = Cli::parse();

    if cli.list_tablets {
        run_list_tablets();
        return;
    }

    let Some(profile) = resolve_tablet_profile(&cli.tablet) else {
        eprintln!(
            "Unknown tablet '{}'. Run --list-tablets to see all {} supported profiles.",
            cli.tablet,
            TABLET_PROFILES.len()
        );
        std::process::exit(1);
    };

    let tablet = match VirtualTablet::create(profile) {
        Ok(tablet) => tablet,
        Err(e) => {
            eprintln!(
                "Could not attach virtual USB tablet via vhci_hcd: {e}. Load vhci-hcd and install host/99-vhci.rules to /etc/udev/rules.d/99-vhci.rules."
            );
            std::process::exit(1);
        }
    };

    for _ in 0..10 {
        if find_hidraw_path(profile).is_some() {
            break;
        }
        sleep(Duration::from_millis(50)).await;
    }

    let initial_area = query_active_tablet_area(profile).await;
    println!(
        "Virtual tablet active: {} (HID {}, area {:.1} × {:.1} mm)",
        profile.otd_name,
        find_hidraw_path(profile).unwrap_or_else(|| "pending".to_string()),
        initial_area.width,
        initial_area.height
    );

    let state = Arc::new(HostState::new(tablet, initial_area, cli.smooth, cli.rate));
    let area_sync = tokio::spawn(run_otd_area_sync(Arc::clone(&state)));
    let smoother_task = (cli.smooth != SmoothingMode::Off)
        .then(|| tokio::spawn(run_smoother_loop(Arc::clone(&state))));

    let runner = tokio::spawn(run_usbmuxd_loop(
        Path::new(USBMUXD_SOCKET_PATH).to_path_buf(),
        cli.port,
        Arc::clone(&state),
    ));

    let _ = tokio::signal::ctrl_c().await;
    if let Some(task) = smoother_task {
        task.abort();
    }
    area_sync.abort();
    runner.abort();
    println!("Shutting down");
    let _ = io::stdout().flush();
}
