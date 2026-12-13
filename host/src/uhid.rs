use std::fs::{File, OpenOptions, read_dir, read_to_string};
use std::io::{self, Read, Write};
use std::path::Path;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;

use crate::protocol::{
    FLAG_ERASER, FLAG_IN_RANGE, FLAG_PEN_BUTTON_1, FLAG_PEN_BUTTON_2, FLAG_TIP_CONTACT,
    PencilReport,
};

const UHID_PATH: &str = "/dev/uhid";

const UHID_DESTROY: u32 = 1;
const UHID_START: u32 = 2;
const UHID_STOP: u32 = 3;
const UHID_OPEN: u32 = 4;
const UHID_CLOSE: u32 = 5;
const UHID_GET_REPORT: u32 = 9;
const UHID_GET_REPORT_REPLY: u32 = 10;
const UHID_CREATE2: u32 = 11;
const UHID_INPUT2: u32 = 12;
const UHID_SET_REPORT: u32 = 13;
const UHID_SET_REPORT_REPLY: u32 = 14;

const BUS_USB: u16 = 0x0003;
pub const WACOM_VID: u32 = 0x056a;
pub const PTH_860_PID: u32 = 0x0358;
pub const TABLET_NAME: &str = "Wacom PTH-860";

const MAX_X: f32 = 62200.0;
const MAX_Y: f32 = 43200.0;
const MAX_PRESSURE: f32 = 8191.0;
const REPORT_LEN: usize = 192;
const UHID_DATA_MAX: usize = 4096;
const HID_MAX_DESCRIPTOR_SIZE: usize = 4096;
const UHID_EVENT_BUF_SIZE: usize =
    4 + 128 + 64 + 64 + 2 + 2 + 4 + 4 + 4 + 4 + HID_MAX_DESCRIPTOR_SIZE;

const REPORT_DESCRIPTOR: [u8; 20] = [
    0x06, 0x00, 0xFF, 0x09, 0x01, 0xA1, 0x01, 0x85, 0x10, 0x15, 0x00, 0x26, 0xFF, 0x00, 0x75, 0x08,
    0x95, 0xBF, 0x81, 0x02,
];

fn build_report_descriptor() -> Vec<u8> {
    let mut rd = REPORT_DESCRIPTOR.to_vec();
    rd.push(0xC0);
    rd
}

#[repr(C, packed)]
struct UhidCreate2Req {
    name: [u8; 128],
    phys: [u8; 64],
    uniq: [u8; 64],
    rd_size: u16,
    bus: u16,
    vendor: u32,
    product: u32,
    version: u32,
    country: u32,
    rd_data: [u8; HID_MAX_DESCRIPTOR_SIZE],
}

#[repr(C, packed)]
struct UhidCreate2Event {
    ev_type: u32,
    req: UhidCreate2Req,
}

#[repr(C, packed)]
struct UhidInput2Event {
    ev_type: u32,
    size: u16,
    data: [u8; UHID_DATA_MAX],
}

#[repr(C, packed)]
struct UhidDestroyEvent {
    ev_type: u32,
}

#[repr(C, packed)]
struct UhidGetReportReplyEvent {
    ev_type: u32,
    id: u32,
    err: u16,
    size: u16,
    data: [u8; UHID_DATA_MAX],
}

#[repr(C, packed)]
struct UhidSetReportReplyEvent {
    ev_type: u32,
    id: u32,
    err: u16,
}

fn copy_str_to_fixed<const N: usize>(src: &str) -> [u8; N] {
    let mut buf = [0u8; N];
    let bytes = src.as_bytes();
    let count = bytes.len().min(N.saturating_sub(1));
    buf[..count].copy_from_slice(&bytes[..count]);
    buf
}

fn as_bytes<T>(val: &T) -> &[u8] {
    unsafe { std::slice::from_raw_parts((val as *const T) as *const u8, size_of::<T>()) }
}

pub struct VirtualTablet {
    writer: File,
    running: Arc<AtomicBool>,
    reader_handle: Option<thread::JoinHandle<()>>,
}

impl VirtualTablet {
    pub fn create() -> io::Result<Self> {
        let mut writer = OpenOptions::new().read(true).write(true).open(UHID_PATH)?;
        let mut reader = writer.try_clone()?;

        let rd = build_report_descriptor();
        let mut rd_data = [0u8; HID_MAX_DESCRIPTOR_SIZE];
        rd_data[..rd.len()].copy_from_slice(&rd);

        let create_event = UhidCreate2Event {
            ev_type: UHID_CREATE2,
            req: UhidCreate2Req {
                name: copy_str_to_fixed("Wacom Intuos Pro L"),
                phys: copy_str_to_fixed("usb-upad/input0"),
                uniq: copy_str_to_fixed("upad-virtual-tablet"),
                rd_size: rd.len() as u16,
                bus: BUS_USB,
                vendor: WACOM_VID,
                product: PTH_860_PID,
                version: 0x0100,
                country: 0,
                rd_data,
            },
        };

        writer.write_all(as_bytes(&create_event))?;
        writer.flush()?;

        let running = Arc::new(AtomicBool::new(true));
        let running_clone = Arc::clone(&running);
        let mut reply_writer = writer.try_clone()?;

        let reader_handle = thread::spawn(move || {
            let mut buf = vec![0u8; UHID_EVENT_BUF_SIZE];
            while running_clone.load(Ordering::Relaxed) {
                match reader.read(&mut buf) {
                    Ok(n) if n >= 4 => {
                        let ev_type = u32::from_ne_bytes([buf[0], buf[1], buf[2], buf[3]]);
                        match ev_type {
                            UHID_GET_REPORT if n >= 10 => {
                                let req_id = u32::from_ne_bytes([buf[4], buf[5], buf[6], buf[7]]);
                                let rnum = buf[8];
                                let mut data = [0u8; UHID_DATA_MAX];
                                data[0] = rnum;
                                data[1] = 0x02;
                                let reply = UhidGetReportReplyEvent {
                                    ev_type: UHID_GET_REPORT_REPLY,
                                    id: req_id,
                                    err: 0,
                                    size: 2,
                                    data,
                                };
                                let _ = reply_writer.write_all(as_bytes(&reply));
                            }
                            UHID_SET_REPORT if n >= 10 => {
                                let req_id = u32::from_ne_bytes([buf[4], buf[5], buf[6], buf[7]]);
                                let reply = UhidSetReportReplyEvent {
                                    ev_type: UHID_SET_REPORT_REPLY,
                                    id: req_id,
                                    err: 0,
                                };
                                let _ = reply_writer.write_all(as_bytes(&reply));
                            }
                            UHID_START | UHID_STOP | UHID_OPEN | UHID_CLOSE => {}
                            _ => {}
                        }
                    }
                    Ok(_) => break,
                    Err(e) if e.kind() == io::ErrorKind::Interrupted => continue,
                    Err(_) => break,
                }
            }
        });

        Ok(Self {
            writer,
            running,
            reader_handle: Some(reader_handle),
        })
    }

    pub fn send_pencil_report(&mut self, report: &PencilReport) -> io::Result<()> {
        let mut raw = [0u8; REPORT_LEN];
        encode_intuos_v2_report(report, &mut raw);
        let mut data = [0u8; UHID_DATA_MAX];
        data[..REPORT_LEN].copy_from_slice(&raw);

        let ev = UhidInput2Event {
            ev_type: UHID_INPUT2,
            size: REPORT_LEN as u16,
            data,
        };
        let header_and_payload = 4 + 2 + REPORT_LEN;
        self.writer
            .write_all(&as_bytes(&ev)[..header_and_payload])?;
        Ok(())
    }

    pub fn send_proximity_leave(&mut self) -> io::Result<()> {
        let report = PencilReport {
            seq: 0,
            timestamp_us: 0,
            x_norm: 0.0,
            y_norm: 0.0,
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
        self.running.store(false, Ordering::Relaxed);
        let _ = self.send_proximity_leave();
        let destroy = UhidDestroyEvent {
            ev_type: UHID_DESTROY,
        };
        let _ = self.writer.write_all(as_bytes(&destroy));
        let _ = self.writer.flush();
        if let Some(handle) = self.reader_handle.take() {
            let _ = handle.join();
        }
    }
}

pub fn encode_intuos_v2_report(report: &PencilReport, out: &mut [u8; REPORT_LEN]) {
    out.fill(0);
    out[0] = 0x10;

    let in_range = (report.flags & FLAG_IN_RANGE) != 0;
    if !in_range {
        return;
    }

    let tip = (report.flags & FLAG_TIP_CONTACT) != 0;
    let btn1 = (report.flags & FLAG_PEN_BUTTON_1) != 0;
    let btn2 = (report.flags & FLAG_PEN_BUTTON_2) != 0;
    let eraser = (report.flags & FLAG_ERASER) != 0;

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

    let x_clamped = report.x_norm.clamp(0.0, 1.0);
    let y_clamped = report.y_norm.clamp(0.0, 1.0);
    let x = (x_clamped * MAX_X).round() as u32;
    let y = (y_clamped * MAX_Y).round() as u32;

    let x_bytes = x.to_le_bytes();
    out[2] = x_bytes[0];
    out[3] = x_bytes[1];
    out[4] = x_bytes[2];

    let y_bytes = y.to_le_bytes();
    out[5] = y_bytes[0];
    out[6] = y_bytes[1];
    out[7] = y_bytes[2];

    let pressure_val = if tip {
        (report.pressure.clamp(0.0, 1.0) * MAX_PRESSURE).round() as u16
    } else {
        0
    };
    let p_bytes = pressure_val.to_le_bytes();
    out[8] = p_bytes[0];
    out[9] = p_bytes[1];

    let tilt_x = report.tilt_x_deg.round().clamp(-90.0, 90.0) as i8;
    let tilt_y = report.tilt_y_deg.round().clamp(-90.0, 90.0) as i8;
    out[10] = tilt_x as u8;
    out[11] = tilt_y as u8;

    let rot = ((report.roll_deg / 180.0) * 900.0)
        .round()
        .clamp(-899.0, 900.0) as i16;
    let r_bytes = rot.to_le_bytes();
    out[12] = r_bytes[0];
    out[13] = r_bytes[1];

    let hover = (report.hover_distance.clamp(0.0, 1.0) * 255.0).round() as u8;
    out[16] = hover;
}

pub fn check_uhid_accessible() -> io::Result<()> {
    OpenOptions::new().read(true).write(true).open(UHID_PATH)?;
    Ok(())
}

pub fn find_hidraw_path() -> Option<String> {
    let entries = read_dir("/sys/class/hidraw").ok()?;
    for entry in entries.flatten() {
        let name = entry.file_name();
        let uevent_path = entry.path().join("device/uevent");
        if let Ok(uevent) = read_to_string(uevent_path)
            && uevent.contains("0003:0000056A:00000358")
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

    #[test]
    fn encodes_intuos_v2_report_fields() {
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
        let mut raw = [0u8; REPORT_LEN];
        encode_intuos_v2_report(&report, &mut raw);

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
    fn encodes_proximity_leave_zeroed() {
        let report = PencilReport {
            seq: 2,
            timestamp_us: 200,
            x_norm: 0.9,
            y_norm: 0.9,
            pressure: 0.8,
            tilt_x_deg: 20.0,
            tilt_y_deg: 20.0,
            hover_distance: 0.1,
            roll_deg: 45.0,
            flags: 0,
        };
        let mut raw = [0xffu8; REPORT_LEN];
        encode_intuos_v2_report(&report, &mut raw);
        assert_eq!(raw[0], 0x10);
        assert!(raw[1..].iter().all(|&b| b == 0));
    }
}
