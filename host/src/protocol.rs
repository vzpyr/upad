use std::io;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};

pub const FRAME_MAGIC: u16 = 0x5055;
pub const PROTOCOL_VERSION: u8 = 1;
pub const HEADER_LEN: usize = 6;
pub const MAX_PAYLOAD_LEN: usize = 4096;

pub const FLAG_IN_RANGE: u16 = 1 << 0;
pub const FLAG_TIP_CONTACT: u16 = 1 << 1;
pub const FLAG_ERASER: u16 = 1 << 2;
pub const FLAG_PEN_BUTTON_1: u16 = 1 << 3;
pub const FLAG_PEN_BUTTON_2: u16 = 1 << 4;

#[derive(Debug, Clone, PartialEq)]
pub struct HelloPayload {
    pub protocol_version: u8,
    pub capabilities: u16,
    pub aspect_ratio: f32,
    pub device_name: String,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct PencilReport {
    pub seq: u32,
    pub timestamp_us: u64,
    pub x_norm: f32,
    pub y_norm: f32,
    pub pressure: f32,
    pub tilt_x_deg: f32,
    pub tilt_y_deg: f32,
    pub hover_distance: f32,
    pub roll_deg: f32,
    pub flags: u16,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PingPayload {
    pub seq: u32,
    pub client_time_us: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PongPayload {
    pub seq: u32,
    pub client_time_us: u64,
    pub otd_ready: bool,
    pub uhid_active: bool,
}

#[derive(Debug, Clone, PartialEq)]
pub struct HostStatusPayload {
    pub uhid_active: bool,
    pub otd_detected: bool,
    pub active_aspect_ratio: f32,
    pub packets_forwarded: u64,
    pub hidraw_path: String,
    pub tablet_name: String,
}

#[derive(Debug, Clone, PartialEq)]
pub enum Frame {
    Hello(HelloPayload),
    PencilReport(PencilReport),
    Ping(PingPayload),
    Pong(PongPayload),
    TestPulse { mode: u8 },
    HostStatus(HostStatusPayload),
}

impl Frame {
    pub fn encode(&self) -> Vec<u8> {
        let mut payload = Vec::with_capacity(64);
        let kind: u8 = match self {
            Frame::Hello(hello) => {
                payload.push(hello.protocol_version);
                payload.extend_from_slice(&hello.capabilities.to_le_bytes());
                payload.extend_from_slice(&hello.aspect_ratio.to_le_bytes());
                let name_bytes = hello.device_name.as_bytes();
                let name_len = name_bytes.len().min(255);
                payload.push(name_len as u8);
                payload.extend_from_slice(&name_bytes[..name_len]);
                0x01
            }
            Frame::PencilReport(report) => {
                payload.extend_from_slice(&report.seq.to_le_bytes());
                payload.extend_from_slice(&report.timestamp_us.to_le_bytes());
                payload.extend_from_slice(&report.x_norm.to_le_bytes());
                payload.extend_from_slice(&report.y_norm.to_le_bytes());
                payload.extend_from_slice(&report.pressure.to_le_bytes());
                payload.extend_from_slice(&report.tilt_x_deg.to_le_bytes());
                payload.extend_from_slice(&report.tilt_y_deg.to_le_bytes());
                payload.extend_from_slice(&report.hover_distance.to_le_bytes());
                payload.extend_from_slice(&report.roll_deg.to_le_bytes());
                payload.extend_from_slice(&report.flags.to_le_bytes());
                0x02
            }
            Frame::Ping(ping) => {
                payload.extend_from_slice(&ping.seq.to_le_bytes());
                payload.extend_from_slice(&ping.client_time_us.to_le_bytes());
                0x03
            }
            Frame::Pong(pong) => {
                payload.extend_from_slice(&pong.seq.to_le_bytes());
                payload.extend_from_slice(&pong.client_time_us.to_le_bytes());
                payload.push(u8::from(pong.otd_ready));
                payload.push(u8::from(pong.uhid_active));
                0x04
            }
            Frame::TestPulse { mode } => {
                payload.push(*mode);
                0x05
            }
            Frame::HostStatus(status) => {
                payload.push(u8::from(status.uhid_active));
                payload.push(u8::from(status.otd_detected));
                payload.extend_from_slice(&status.active_aspect_ratio.to_le_bytes());
                payload.extend_from_slice(&status.packets_forwarded.to_le_bytes());
                let hidraw_bytes = status.hidraw_path.as_bytes();
                let hidraw_len = hidraw_bytes.len().min(255);
                payload.push(hidraw_len as u8);
                payload.extend_from_slice(&hidraw_bytes[..hidraw_len]);
                let tablet_bytes = status.tablet_name.as_bytes();
                let tablet_len = tablet_bytes.len().min(255);
                payload.push(tablet_len as u8);
                payload.extend_from_slice(&tablet_bytes[..tablet_len]);
                0x06
            }
        };

        let mut frame = Vec::with_capacity(HEADER_LEN + payload.len());
        frame.extend_from_slice(&FRAME_MAGIC.to_le_bytes());
        frame.push(PROTOCOL_VERSION);
        frame.push(kind);
        frame.extend_from_slice(&(payload.len() as u16).to_le_bytes());
        frame.extend_from_slice(&payload);
        frame
    }

    pub fn decode(kind: u8, payload: &[u8]) -> io::Result<Self> {
        match kind {
            0x01 => {
                if payload.len() < 8 {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "short hello payload",
                    ));
                }
                let protocol_version = payload[0];
                let capabilities = u16::from_le_bytes([payload[1], payload[2]]);
                let aspect_ratio =
                    f32::from_le_bytes([payload[3], payload[4], payload[5], payload[6]]);
                let name_len = payload[7] as usize;
                if payload.len() < 8 + name_len {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "truncated hello device name",
                    ));
                }
                let device_name = String::from_utf8_lossy(&payload[8..8 + name_len]).into_owned();
                Ok(Frame::Hello(HelloPayload {
                    protocol_version,
                    capabilities,
                    aspect_ratio,
                    device_name,
                }))
            }
            0x02 => {
                if payload.len() < 42 {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "short pencil report payload",
                    ));
                }
                let seq = u32::from_le_bytes(payload[0..4].try_into().unwrap());
                let timestamp_us = u64::from_le_bytes(payload[4..12].try_into().unwrap());
                let x_norm = f32::from_le_bytes(payload[12..16].try_into().unwrap());
                let y_norm = f32::from_le_bytes(payload[16..20].try_into().unwrap());
                let pressure = f32::from_le_bytes(payload[20..24].try_into().unwrap());
                let tilt_x_deg = f32::from_le_bytes(payload[24..28].try_into().unwrap());
                let tilt_y_deg = f32::from_le_bytes(payload[28..32].try_into().unwrap());
                let hover_distance = f32::from_le_bytes(payload[32..36].try_into().unwrap());
                let roll_deg = f32::from_le_bytes(payload[36..40].try_into().unwrap());
                let flags = u16::from_le_bytes(payload[40..42].try_into().unwrap());
                Ok(Frame::PencilReport(PencilReport {
                    seq,
                    timestamp_us,
                    x_norm,
                    y_norm,
                    pressure,
                    tilt_x_deg,
                    tilt_y_deg,
                    hover_distance,
                    roll_deg,
                    flags,
                }))
            }
            0x03 => {
                if payload.len() < 12 {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "short ping payload",
                    ));
                }
                Ok(Frame::Ping(PingPayload {
                    seq: u32::from_le_bytes(payload[0..4].try_into().unwrap()),
                    client_time_us: u64::from_le_bytes(payload[4..12].try_into().unwrap()),
                }))
            }
            0x04 => {
                if payload.len() < 14 {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "short pong payload",
                    ));
                }
                Ok(Frame::Pong(PongPayload {
                    seq: u32::from_le_bytes(payload[0..4].try_into().unwrap()),
                    client_time_us: u64::from_le_bytes(payload[4..12].try_into().unwrap()),
                    otd_ready: payload[12] != 0,
                    uhid_active: payload[13] != 0,
                }))
            }
            0x05 => {
                if payload.is_empty() {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "short test pulse payload",
                    ));
                }
                Ok(Frame::TestPulse { mode: payload[0] })
            }
            0x06 => {
                if payload.len() < 16 {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "short host status payload",
                    ));
                }
                let uhid_active = payload[0] != 0;
                let otd_detected = payload[1] != 0;
                let active_aspect_ratio =
                    f32::from_le_bytes([payload[2], payload[3], payload[4], payload[5]]);
                let packets_forwarded = u64::from_le_bytes(payload[6..14].try_into().unwrap());
                let hidraw_len = payload[14] as usize;
                let offset = 15 + hidraw_len;
                if payload.len() <= offset {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "truncated host status hidraw path",
                    ));
                }
                let hidraw_path = String::from_utf8_lossy(&payload[15..offset]).into_owned();
                let tablet_len = payload[offset] as usize;
                if payload.len() < offset + 1 + tablet_len {
                    return Err(io::Error::new(
                        io::ErrorKind::InvalidData,
                        "truncated host status tablet name",
                    ));
                }
                let tablet_name =
                    String::from_utf8_lossy(&payload[offset + 1..offset + 1 + tablet_len])
                        .into_owned();
                Ok(Frame::HostStatus(HostStatusPayload {
                    uhid_active,
                    otd_detected,
                    active_aspect_ratio,
                    packets_forwarded,
                    hidraw_path,
                    tablet_name,
                }))
            }
            _ => Err(io::Error::new(
                io::ErrorKind::InvalidData,
                format!("unknown frame kind: {kind:#x}"),
            )),
        }
    }
}

pub async fn read_frame<R: AsyncRead + Unpin>(reader: &mut R) -> io::Result<Frame> {
    let mut header = [0u8; HEADER_LEN];
    reader.read_exact(&mut header).await?;
    let magic = u16::from_le_bytes([header[0], header[1]]);
    if magic != FRAME_MAGIC {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            format!("invalid frame magic: {magic:#06x}"),
        ));
    }
    let version = header[2];
    if version != PROTOCOL_VERSION {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            format!("unsupported protocol version: {version}"),
        ));
    }
    let kind = header[3];
    let len = u16::from_le_bytes([header[4], header[5]]) as usize;
    if len > MAX_PAYLOAD_LEN {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            format!("frame payload too large: {len}"),
        ));
    }
    let mut payload = vec![0u8; len];
    if len > 0 {
        reader.read_exact(&mut payload).await?;
    }
    Frame::decode(kind, &payload)
}

pub async fn write_frame<W: AsyncWrite + Unpin>(writer: &mut W, frame: &Frame) -> io::Result<()> {
    let bytes = frame.encode();
    writer.write_all(&bytes).await?;
    writer.flush().await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn roundtrip_pencil_report() {
        let report = PencilReport {
            seq: 42,
            timestamp_us: 1_234_567,
            x_norm: 0.25,
            y_norm: 0.75,
            pressure: 0.5,
            tilt_x_deg: -12.5,
            tilt_y_deg: 24.0,
            hover_distance: 0.3,
            roll_deg: -45.0,
            flags: FLAG_IN_RANGE | FLAG_TIP_CONTACT | FLAG_PEN_BUTTON_1,
        };
        let encoded = Frame::PencilReport(report).encode();
        let len = u16::from_le_bytes([encoded[4], encoded[5]]) as usize;
        assert_eq!(len, 42);
        let decoded = Frame::decode(encoded[3], &encoded[HEADER_LEN..]).unwrap();
        assert_eq!(decoded, Frame::PencilReport(report));
    }

    #[test]
    fn roundtrip_host_status() {
        let status = HostStatusPayload {
            uhid_active: true,
            otd_detected: true,
            active_aspect_ratio: 2.388889,
            packets_forwarded: 9001,
            hidraw_path: "/dev/hidraw3".to_string(),
            tablet_name: "Wacom PTH-860".to_string(),
        };
        let encoded = Frame::HostStatus(status.clone()).encode();
        let decoded = Frame::decode(encoded[3], &encoded[HEADER_LEN..]).unwrap();
        assert_eq!(decoded, Frame::HostStatus(status));
    }
}
