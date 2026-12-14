use std::collections::VecDeque;
use std::fs::{OpenOptions, read_dir, read_to_string};
use std::io::{self, Write};
use std::net::{TcpListener, TcpStream};
use std::os::fd::AsRawFd;
use std::path::Path;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream as TokioTcpStream;
use tokio::sync::mpsc::{self, UnboundedReceiver, UnboundedSender};
use tokio::task::JoinHandle;

use crate::protocol::{
    FLAG_ERASER, FLAG_IN_RANGE, FLAG_PEN_BUTTON_1, FLAG_PEN_BUTTON_2, FLAG_TIP_CONTACT,
    PencilReport,
};
use crate::tablets::{ReportEncoder, TabletProfile};

const VHCI_ATTACH_PATH: &str = "/sys/devices/platform/vhci_hcd.0/attach";
const VHCI_DETACH_PATH: &str = "/sys/devices/platform/vhci_hcd.0/detach";
const VHCI_STATUS_PATH: &str = "/sys/devices/platform/vhci_hcd.0/status";

const USBIP_CMD_SUBMIT: u32 = 0x0001;
const USBIP_CMD_UNLINK: u32 = 0x0002;
const USBIP_RET_SUBMIT: u32 = 0x0003;
const USBIP_RET_UNLINK: u32 = 0x0004;

const USBIP_DIR_IN: u32 = 0x01;
const USBIP_HEADER_LEN: usize = 48;

const USB_SPEED_HIGH: u32 = 3;
const VIRTUAL_DEVID: u32 = (1 << 16) | 1;

const ECONNRESET_NEG: i32 = -104;
const EPIPE_NEG: i32 = -32;

fn push_report_count(rd: &mut Vec<u8>, count: u16) {
    if count <= 255 {
        rd.push(0x95);
        rd.push(count as u8);
    } else {
        rd.push(0x96);
        rd.extend_from_slice(&count.to_le_bytes());
    }
}

pub fn build_hid_report_descriptor(profile: &TabletProfile) -> Vec<u8> {
    let report_id = match profile.encoder {
        ReportEncoder::IntuosV2 => 0x10,
        ReportEncoder::XpPen | ReportEncoder::XpPenGen2 | ReportEncoder::Tablet => 0x02,
    };

    let mut rd = vec![
        0x06, 0x00, 0xFF, 0x09, 0x01, 0xA1, 0x01, 0x85, report_id, 0x15, 0x00, 0x26, 0xFF, 0x00,
        0x75, 0x08,
    ];
    push_report_count(&mut rd, profile.input_report_len.saturating_sub(1));
    rd.extend_from_slice(&[0x81, 0x02]);

    if profile.output_report_len > 0 {
        rd.extend_from_slice(&[0x85, 0x02, 0x75, 0x08]);
        push_report_count(&mut rd, profile.output_report_len.saturating_sub(1));
        rd.extend_from_slice(&[0x91, 0x02]);
    }

    if profile.has_feature_init {
        rd.extend_from_slice(&[0x85, 0x02, 0x75, 0x08, 0x95, 0x01, 0xB1, 0x02]);
    }

    rd.push(0xC0);
    rd
}

fn build_config_descriptor(profile: &TabletProfile, rd_len: u16) -> Vec<u8> {
    let rd_bytes = rd_len.to_le_bytes();
    let max_pkt = profile.input_report_len.min(1024).to_le_bytes();
    vec![
        9,
        0x02,
        34,
        0,
        1,
        1,
        0,
        0x80,
        50,
        9,
        0x04,
        0,
        0,
        1,
        0x03,
        0x00,
        0x00,
        0,
        9,
        0x21,
        0x11,
        0x01,
        0,
        1,
        0x22,
        rd_bytes[0],
        rd_bytes[1],
        7,
        0x05,
        0x81,
        0x03,
        max_pkt[0],
        max_pkt[1],
        1,
    ]
}

fn device_descriptor(profile: &TabletProfile) -> [u8; 18] {
    [
        18,
        0x01,
        0x00,
        0x02,
        0x00,
        0x00,
        0x00,
        64,
        (profile.vid & 0xFF) as u8,
        (profile.vid >> 8) as u8,
        (profile.pid & 0xFF) as u8,
        (profile.pid >> 8) as u8,
        0x00,
        0x01,
        1,
        2,
        3,
        1,
    ]
}

fn encode_string_descriptor(text: &str) -> Vec<u8> {
    let utf16: Vec<u16> = text.encode_utf16().collect();
    let byte_len = 2 + utf16.len() * 2;
    let mut out = Vec::with_capacity(byte_len);
    out.push(byte_len as u8);
    out.push(0x03);
    for unit in utf16 {
        out.extend_from_slice(&unit.to_le_bytes());
    }
    out
}

fn find_free_vhci_port() -> io::Result<u32> {
    let status = read_to_string(VHCI_STATUS_PATH)?;
    for line in status.lines().skip(1) {
        let mut parts = line.split_whitespace();
        let Some(hub) = parts.next() else { continue };
        let Some(port_str) = parts.next() else {
            continue;
        };
        let Some(sta_str) = parts.next() else {
            continue;
        };
        if hub == "hs"
            && sta_str == "004"
            && let Ok(port) = port_str.parse::<u32>()
        {
            return Ok(port);
        }
    }
    Err(io::Error::new(
        io::ErrorKind::ResourceBusy,
        "No free vhci_hcd high-speed port available",
    ))
}

#[derive(Debug, Clone, Copy)]
struct PendingInUrb {
    seqnum: u32,
    max_len: usize,
}

#[derive(Debug, Clone, Copy)]
struct UsbipCmd {
    command: u32,
    seqnum: u32,
    direction: u32,
    ep: u32,
    transfer_buffer_length: i32,
    setup: [u8; 8],
    unlink_seqnum: u32,
}

fn decode_usbip_cmd(buf: &[u8; USBIP_HEADER_LEN]) -> UsbipCmd {
    let command = u32::from_be_bytes([buf[0], buf[1], buf[2], buf[3]]);
    let seqnum = u32::from_be_bytes([buf[4], buf[5], buf[6], buf[7]]);
    let direction = u32::from_be_bytes([buf[12], buf[13], buf[14], buf[15]]);
    let ep = u32::from_be_bytes([buf[16], buf[17], buf[18], buf[19]]);
    let transfer_buffer_length = i32::from_be_bytes([buf[24], buf[25], buf[26], buf[27]]);
    let mut setup = [0u8; 8];
    setup.copy_from_slice(&buf[40..48]);
    let unlink_seqnum = u32::from_be_bytes([buf[20], buf[21], buf[22], buf[23]]);

    UsbipCmd {
        command,
        seqnum,
        direction,
        ep,
        transfer_buffer_length,
        setup,
        unlink_seqnum,
    }
}

fn encode_ret_submit(seqnum: u32, status: i32, data: &[u8]) -> Vec<u8> {
    let mut pkt = Vec::with_capacity(USBIP_HEADER_LEN + data.len());
    pkt.extend_from_slice(&USBIP_RET_SUBMIT.to_be_bytes());
    pkt.extend_from_slice(&seqnum.to_be_bytes());
    pkt.extend_from_slice(&0u32.to_be_bytes());
    pkt.extend_from_slice(&0u32.to_be_bytes());
    pkt.extend_from_slice(&0u32.to_be_bytes());
    pkt.extend_from_slice(&status.to_be_bytes());
    pkt.extend_from_slice(&(data.len() as i32).to_be_bytes());
    pkt.extend_from_slice(&0i32.to_be_bytes());
    pkt.extend_from_slice(&0i32.to_be_bytes());
    pkt.extend_from_slice(&0i32.to_be_bytes());
    pkt.extend_from_slice(&[0u8; 8]);
    pkt.extend_from_slice(data);
    pkt
}

fn encode_ret_unlink(seqnum: u32, status: i32) -> [u8; USBIP_HEADER_LEN] {
    let mut pkt = [0u8; USBIP_HEADER_LEN];
    pkt[0..4].copy_from_slice(&USBIP_RET_UNLINK.to_be_bytes());
    pkt[4..8].copy_from_slice(&seqnum.to_be_bytes());
    pkt[20..24].copy_from_slice(&status.to_be_bytes());
    pkt
}

fn handle_control_request(
    profile: &TabletProfile,
    setup: &[u8; 8],
    max_len: usize,
) -> (i32, Vec<u8>) {
    let bm_request_type = setup[0];
    let b_request = setup[1];
    let w_value = u16::from_le_bytes([setup[2], setup[3]]);

    match (bm_request_type, b_request) {
        (0x80, 0x06) | (0x81, 0x06) => {
            let desc_type = (w_value >> 8) as u8;
            let desc_index = (w_value & 0xFF) as u8;
            let rd = build_hid_report_descriptor(profile);
            let cfg = build_config_descriptor(profile, rd.len() as u16);
            let full: Option<Vec<u8>> = match desc_type {
                0x01 => Some(device_descriptor(profile).to_vec()),
                0x02 => Some(cfg),
                0x03 => match desc_index {
                    0 => Some(vec![4, 0x03, 0x09, 0x04]),
                    1 => Some(encode_string_descriptor("uPad")),
                    2 => Some(encode_string_descriptor(profile.otd_name)),
                    3 => Some(encode_string_descriptor("uPad-0001")),
                    _ => Some(encode_string_descriptor("uPad")),
                },
                0x21 => Some(cfg[18..27].to_vec()),
                0x22 => Some(rd),
                _ => None,
            };
            match full {
                Some(mut bytes) => {
                    bytes.truncate(max_len);
                    (0, bytes)
                }
                None => (EPIPE_NEG, Vec::new()),
            }
        }
        (0x80, 0x00) => {
            let mut bytes = vec![0x00, 0x00];
            bytes.truncate(max_len);
            (0, bytes)
        }
        (0x80, 0x08) => {
            let mut bytes = vec![0x01];
            bytes.truncate(max_len);
            (0, bytes)
        }
        (0x00, 0x05) | (0x00, 0x09) | (0x01, 0x0B) | (0x21, 0x0A) | (0x21, 0x0B) | (0x21, 0x09) => {
            (0, Vec::new())
        }
        (0xA1, 0x01) => {
            let rnum = (w_value & 0xFF) as u8;
            let mut bytes = vec![rnum, 0x02];
            bytes.truncate(max_len);
            (0, bytes)
        }
        (0xA1, 0x03) => {
            let mut bytes = vec![0x01];
            bytes.truncate(max_len);
            (0, bytes)
        }
        _ => (EPIPE_NEG, Vec::new()),
    }
}

pub struct VirtualTablet {
    port: u32,
    profile: &'static TabletProfile,
    last_x_norm: f32,
    last_y_norm: f32,
    report_tx: UnboundedSender<Vec<u8>>,
    worker_handle: JoinHandle<()>,
}

impl VirtualTablet {
    pub fn create(profile: &'static TabletProfile) -> io::Result<Self> {
        check_vhci_accessible()?;
        let port = find_free_vhci_port()?;

        let listener = TcpListener::bind(("127.0.0.1", 0))?;
        let local_addr = listener.local_addr()?;

        let client_stream = TcpStream::connect(local_addr)?;
        let _ = client_stream.set_nodelay(true);
        let (server_stream, _) = listener.accept()?;
        let _ = server_stream.set_nodelay(true);
        server_stream.set_nonblocking(true)?;
        let tokio_stream = TokioTcpStream::from_std(server_stream)?;

        let mut attach_file = OpenOptions::new().write(true).open(VHCI_ATTACH_PATH)?;
        let attach_cmd = format!(
            "{port} {} {} {USB_SPEED_HIGH}",
            client_stream.as_raw_fd(),
            VIRTUAL_DEVID
        );
        attach_file.write_all(attach_cmd.as_bytes())?;
        attach_file.flush()?;
        drop(client_stream);

        let (report_tx, report_rx) = mpsc::unbounded_channel::<Vec<u8>>();
        let worker_handle = tokio::spawn(run_usbip_worker(profile, tokio_stream, report_rx));

        Ok(Self {
            port,
            profile,
            last_x_norm: 0.5,
            last_y_norm: 0.5,
            report_tx,
            worker_handle,
        })
    }

    pub fn profile(&self) -> &'static TabletProfile {
        self.profile
    }

    pub fn send_pencil_report(&mut self, report: &PencilReport) -> io::Result<()> {
        if (report.flags & FLAG_IN_RANGE) != 0 {
            self.last_x_norm = report.x_norm.clamp(0.0, 1.0);
            self.last_y_norm = report.y_norm.clamp(0.0, 1.0);
        }
        let raw = encode_tablet_report(self.profile, report);
        let _ = self.report_tx.send(raw);
        Ok(())
    }

    pub fn send_proximity_leave(&mut self) -> io::Result<()> {
        let report = PencilReport {
            seq: 0,
            timestamp_us: 0,
            x_norm: self.last_x_norm,
            y_norm: self.last_y_norm,
            pressure: 0.0,
            tilt_x_deg: 0.0,
            tilt_y_deg: 0.0,
            hover_distance: 0.0,
            roll_deg: 0.0,
            flags: 0,
        };
        self.send_pencil_report(&report)
    }
}

impl Drop for VirtualTablet {
    fn drop(&mut self) {
        let _ = self.send_proximity_leave();
        if let Ok(mut detach) = OpenOptions::new().write(true).open(VHCI_DETACH_PATH) {
            let _ = detach.write_all(self.port.to_string().as_bytes());
            let _ = detach.flush();
        }
        self.worker_handle.abort();
    }
}

async fn run_usbip_worker(
    profile: &'static TabletProfile,
    mut stream: TokioTcpStream,
    mut report_rx: UnboundedReceiver<Vec<u8>>,
) {
    let mut pending_in: VecDeque<PendingInUrb> = VecDeque::new();
    let mut queued_reports: VecDeque<Vec<u8>> = VecDeque::new();
    let mut header_buf = [0u8; USBIP_HEADER_LEN];

    loop {
        while !pending_in.is_empty() && !queued_reports.is_empty() {
            let urb = pending_in.pop_front().unwrap();
            let raw = queued_reports.pop_front().unwrap();
            let send_len = urb.max_len.min(raw.len());
            let pkt = encode_ret_submit(urb.seqnum, 0, &raw[..send_len]);
            if stream.write_all(&pkt).await.is_err() {
                return;
            }
        }

        tokio::select! {
            maybe_report = report_rx.recv() => {
                let Some(raw) = maybe_report else {
                    return;
                };
                if queued_reports.len() >= 8 {
                    queued_reports.pop_front();
                }
                queued_reports.push_back(raw);
            }
            read_res = stream.read_exact(&mut header_buf) => {
                if read_res.is_err() {
                    return;
                }
                let cmd = decode_usbip_cmd(&header_buf);
                match cmd.command {
                    USBIP_CMD_SUBMIT => {
                        if cmd.direction != USBIP_DIR_IN && cmd.transfer_buffer_length > 0 {
                            let mut out_buf = vec![0u8; cmd.transfer_buffer_length as usize];
                            if stream.read_exact(&mut out_buf).await.is_err() {
                                return;
                            }
                        }

                        if cmd.ep == 0 {
                            let max_len = cmd.transfer_buffer_length.max(0) as usize;
                            let (status, payload) =
                                handle_control_request(profile, &cmd.setup, max_len);
                            let pkt = encode_ret_submit(cmd.seqnum, status, &payload);
                            if stream.write_all(&pkt).await.is_err() {
                                return;
                            }
                        } else if cmd.ep == 1 && cmd.direction == USBIP_DIR_IN {
                            let urb = PendingInUrb {
                                seqnum: cmd.seqnum,
                                max_len: cmd.transfer_buffer_length.max(0) as usize,
                            };
                            if let Some(raw) = queued_reports.pop_front() {
                                let send_len = urb.max_len.min(raw.len());
                                let pkt = encode_ret_submit(urb.seqnum, 0, &raw[..send_len]);
                                if stream.write_all(&pkt).await.is_err() {
                                    return;
                                }
                            } else {
                                pending_in.push_back(urb);
                            }
                        } else {
                            let pkt = encode_ret_submit(cmd.seqnum, 0, &[]);
                            if stream.write_all(&pkt).await.is_err() {
                                return;
                            }
                        }
                    }
                    USBIP_CMD_UNLINK => {
                        let mut unlinked = false;
                        if let Some(pos) = pending_in
                            .iter()
                            .position(|u| u.seqnum == cmd.unlink_seqnum)
                        {
                            pending_in.remove(pos);
                            unlinked = true;
                        }
                        let status = if unlinked { ECONNRESET_NEG } else { 0 };
                        let pkt = encode_ret_unlink(cmd.seqnum, status);
                        if stream.write_all(&pkt).await.is_err() {
                            return;
                        }
                    }
                    _ => {}
                }
            }
        }
    }
}

pub fn encode_tablet_report(profile: &TabletProfile, report: &PencilReport) -> Vec<u8> {
    let len = profile.input_report_len as usize;
    let mut out = vec![0u8; len];

    let x_clamped = report.x_norm.clamp(0.0, 1.0);
    let y_clamped = report.y_norm.clamp(0.0, 1.0);
    let x = (x_clamped * profile.max_x).round() as u32;
    let y = (y_clamped * profile.max_y).round() as u32;
    let in_range = (report.flags & FLAG_IN_RANGE) != 0;
    let tip = (report.flags & FLAG_TIP_CONTACT) != 0;
    let btn1 = (report.flags & FLAG_PEN_BUTTON_1) != 0;
    let btn2 = (report.flags & FLAG_PEN_BUTTON_2) != 0;
    let eraser = (report.flags & FLAG_ERASER) != 0;

    let pressure_val = if tip {
        (report.pressure.clamp(0.0, 1.0) * profile.max_pressure).round() as u16
    } else {
        0
    };
    let tilt_x = report.tilt_x_deg.round().clamp(-90.0, 90.0) as i8;
    let tilt_y = report.tilt_y_deg.round().clamp(-90.0, 90.0) as i8;

    match profile.encoder {
        ReportEncoder::IntuosV2 => {
            out[0] = 0x10;
            let x_bytes = x.to_le_bytes();
            out[2] = x_bytes[0];
            out[3] = x_bytes[1];
            out[4] = x_bytes[2];
            let y_bytes = y.to_le_bytes();
            out[5] = y_bytes[0];
            out[6] = y_bytes[1];
            out[7] = y_bytes[2];
            if !in_range {
                return out;
            }
            let mut pen_byte: u8 = 0x20 | 0x40;
            if tip {
                pen_byte |= 0x01;
            }
            if btn1 {
                pen_byte |= 0x02;
            }
            if btn2 {
                pen_byte |= 0x04;
            }
            if eraser {
                pen_byte |= 0x10;
            }
            out[1] = pen_byte;
            let p_bytes = pressure_val.to_le_bytes();
            out[8] = p_bytes[0];
            out[9] = p_bytes[1];
            if len > 11 {
                out[10] = tilt_x as u8;
                out[11] = tilt_y as u8;
            }
            if profile.supports_rotation && len > 13 {
                let rot = ((report.roll_deg / 180.0) * 900.0)
                    .round()
                    .clamp(-899.0, 900.0) as i16;
                let r_bytes = rot.to_le_bytes();
                out[12] = r_bytes[0];
                out[13] = r_bytes[1];
            }
            if len > 16 {
                out[16] = (report.hover_distance.clamp(0.0, 1.0) * 255.0).round() as u8;
            }
        }
        ReportEncoder::XpPen => {
            out[0] = 0x02;
            if !in_range {
                out[1] = 0xC0;
                return out;
            }
            let mut pen_byte: u8 = 0xA0;
            if tip {
                pen_byte |= 0x01;
            }
            if btn1 {
                pen_byte |= 0x02;
            }
            if btn2 {
                pen_byte |= 0x04;
            }
            if eraser {
                pen_byte |= 0x08;
            }
            out[1] = pen_byte;
            let x_bytes = x.to_le_bytes();
            let y_bytes = y.to_le_bytes();
            out[2] = x_bytes[0];
            out[3] = x_bytes[1];
            out[4] = y_bytes[0];
            out[5] = y_bytes[1];
            let p_bytes = pressure_val.to_le_bytes();
            out[6] = p_bytes[0];
            out[7] = p_bytes[1];
            if len >= 10 {
                out[8] = tilt_x as u8;
                out[9] = tilt_y as u8;
            }
            if len >= 12 {
                out[10] = x_bytes[2];
                out[11] = y_bytes[2];
            }
        }
        ReportEncoder::XpPenGen2 => {
            out[0] = 0x02;
            if !in_range {
                out[1] = 0xC0;
                return out;
            }
            let mut pen_byte: u8 = 0xA0;
            if tip {
                pen_byte |= 0x01;
            }
            if btn1 {
                pen_byte |= 0x02;
            }
            if btn2 {
                pen_byte |= 0x04;
            }
            if eraser {
                pen_byte |= 0x08;
            }
            out[1] = pen_byte;
            let x_bytes = x.to_le_bytes();
            let y_bytes = y.to_le_bytes();
            out[2] = x_bytes[0];
            out[3] = x_bytes[1];
            out[4] = y_bytes[0];
            out[5] = y_bytes[1];
            let low_p = pressure_val & 0x1FFF;
            let p_bytes = low_p.to_le_bytes();
            out[6] = p_bytes[0];
            out[7] = p_bytes[1];
            if len > 9 {
                out[8] = tilt_x as u8;
                out[9] = tilt_y as u8;
            }
            if len > 11 {
                out[10] = x_bytes[2];
                out[11] = y_bytes[2];
            }
            if len > 13 {
                out[13] = ((pressure_val >> 13) & 0x01) as u8;
            }
        }
        ReportEncoder::Tablet => {
            out[0] = 0x02;
            if !in_range {
                out[1] = 0xC0;
                return out;
            }
            let mut pen_byte: u8 = 0x80;
            if tip {
                pen_byte |= 0x01;
            }
            if btn1 {
                pen_byte |= 0x02;
            }
            if btn2 {
                pen_byte |= 0x04;
            }
            out[1] = pen_byte;
            let x_bytes = (x as u16).to_le_bytes();
            let y_bytes = (y as u16).to_le_bytes();
            let p_bytes = pressure_val.to_le_bytes();
            out[2] = x_bytes[0];
            out[3] = x_bytes[1];
            out[4] = y_bytes[0];
            out[5] = y_bytes[1];
            out[6] = p_bytes[0];
            out[7] = p_bytes[1];
        }
    }

    out
}

pub fn check_vhci_accessible() -> io::Result<()> {
    if !Path::new(VHCI_ATTACH_PATH).exists() {
        return Err(io::Error::new(
            io::ErrorKind::NotFound,
            "vhci_hcd is not loaded (/sys/devices/platform/vhci_hcd.0/attach missing)",
        ));
    }
    OpenOptions::new().write(true).open(VHCI_ATTACH_PATH)?;
    OpenOptions::new().write(true).open(VHCI_DETACH_PATH)?;
    Ok(())
}

pub fn find_hidraw_path(profile: &TabletProfile) -> Option<String> {
    let entries = read_dir("/sys/class/hidraw").ok()?;
    let pattern = format!("0003:{:08X}:{:08X}", profile.vid, profile.pid);
    for entry in entries.flatten() {
        let name = entry.file_name();
        let uevent_path = entry.path().join("device/uevent");
        if let Ok(uevent) = read_to_string(uevent_path)
            && uevent.contains(&pattern)
        {
            let dev_path = format!("/dev/{}", name.to_string_lossy());
            if Path::new(&dev_path).exists() {
                return Some(dev_path);
            }
        }
    }
    None
}

pub fn is_otd_virtual_device_present() -> bool {
    let Ok(entries) = read_dir("/sys/class/input") else {
        return false;
    };
    for entry in entries.flatten() {
        let name_path = entry.path().join("name");
        if let Ok(name) = read_to_string(name_path)
            && name.trim().starts_with("OpenTabletDriver")
        {
            return true;
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::tablets::resolve_tablet_profile;

    #[test]
    fn encodes_intuos_v2_report_fields() {
        let profile = resolve_tablet_profile("pth-860").unwrap();
        let report = PencilReport {
            seq: 1,
            timestamp_us: 100,
            x_norm: 0.5,
            y_norm: 0.25,
            pressure: 1.0,
            tilt_x_deg: -15.0,
            tilt_y_deg: 30.0,
            hover_distance: 0.5,
            roll_deg: 90.0,
            flags: FLAG_IN_RANGE | FLAG_TIP_CONTACT | FLAG_PEN_BUTTON_1 | FLAG_ERASER,
        };
        let raw = encode_tablet_report(profile, &report);

        assert_eq!(raw.len(), 192);
        assert_eq!(raw[0], 0x10);
        assert_eq!(raw[1], 0x20 | 0x40 | 0x01 | 0x02 | 0x10);

        let x = u32::from_le_bytes([raw[2], raw[3], raw[4], 0]);
        let y = u32::from_le_bytes([raw[5], raw[6], raw[7], 0]);
        assert_eq!(x, 31100);
        assert_eq!(y, 10800);

        let pressure = u16::from_le_bytes([raw[8], raw[9]]);
        assert_eq!(pressure, 8191);

        assert_eq!(raw[10] as i8, -15);
        assert_eq!(raw[11] as i8, 30);

        let rot = i16::from_le_bytes([raw[12], raw[13]]);
        assert_eq!(rot, 450);
        assert_eq!(raw[16], 128);
    }

    #[test]
    fn encodes_proximity_leave_preserves_position() {
        let profile = resolve_tablet_profile("pth-860").unwrap();
        let report = PencilReport {
            seq: 2,
            timestamp_us: 200,
            x_norm: 0.5,
            y_norm: 0.5,
            pressure: 0.8,
            tilt_x_deg: 20.0,
            tilt_y_deg: 20.0,
            hover_distance: 0.1,
            roll_deg: 45.0,
            flags: 0,
        };
        let raw = encode_tablet_report(profile, &report);
        assert_eq!(raw[0], 0x10);
        assert_eq!(raw[1], 0);
        let x = u32::from_le_bytes([raw[2], raw[3], raw[4], 0]);
        let y = u32::from_le_bytes([raw[5], raw[6], raw[7], 0]);
        assert_eq!(x, 31100);
        assert_eq!(y, 21600);
        assert!(raw[8..].iter().all(|&b| b == 0));
    }

    #[test]
    fn encodes_xppen_and_control_descriptors() {
        let profile = resolve_tablet_profile("xp-pen-deco-01-v3").unwrap();
        let report = PencilReport {
            seq: 3,
            timestamp_us: 300,
            x_norm: 0.5,
            y_norm: 0.5,
            pressure: 1.0,
            tilt_x_deg: -10.0,
            tilt_y_deg: 10.0,
            hover_distance: 0.0,
            roll_deg: 0.0,
            flags: FLAG_IN_RANGE | FLAG_TIP_CONTACT | FLAG_ERASER,
        };
        let raw = encode_tablet_report(profile, &report);
        assert_eq!(raw.len(), 12);
        assert_eq!(raw[0], 0x02);
        assert_eq!(raw[1], 0xA0 | 0x01 | 0x08);
        assert_eq!(u16::from_le_bytes([raw[6], raw[7]]), 16383);

        let (status, dev) =
            handle_control_request(profile, &[0x80, 0x06, 0x00, 0x01, 0, 0, 18, 0], 18);
        assert_eq!(status, 0);
        assert_eq!(u16::from_le_bytes([dev[8], dev[9]]), profile.vid);
        assert_eq!(u16::from_le_bytes([dev[10], dev[11]]), profile.pid);
    }
}
