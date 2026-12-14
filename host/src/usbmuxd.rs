use std::io;
use std::path::Path;

use plist::{Dictionary, Value};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::UnixStream;

const USBMUXD_PROTOCOL_PLIST: u32 = 1;
const USBMUXD_MESSAGE_PLIST: u32 = 8;
const USBMUXD_HEADER_LEN: usize = 16;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AttachedDevice {
    pub device_id: u32,
    pub serial: String,
    pub connection_type: String,
    pub product_id: u32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum UsbmuxEvent {
    Attached(AttachedDevice),
    Detached { device_id: u32 },
}

fn encode_plist_packet(dict: Dictionary, tag: u32) -> io::Result<Vec<u8>> {
    let mut xml = Vec::new();
    Value::Dictionary(dict)
        .to_writer_xml(&mut xml)
        .map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;

    let total_len = (USBMUXD_HEADER_LEN + xml.len()) as u32;
    let mut packet = Vec::with_capacity(total_len as usize);
    packet.extend_from_slice(&total_len.to_le_bytes());
    packet.extend_from_slice(&USBMUXD_PROTOCOL_PLIST.to_le_bytes());
    packet.extend_from_slice(&USBMUXD_MESSAGE_PLIST.to_le_bytes());
    packet.extend_from_slice(&tag.to_le_bytes());
    packet.extend_from_slice(&xml);
    Ok(packet)
}

async fn read_plist_packet(stream: &mut UnixStream) -> io::Result<(u32, Dictionary)> {
    let mut header = [0u8; USBMUXD_HEADER_LEN];
    stream.read_exact(&mut header).await?;

    let total_len = u32::from_le_bytes([header[0], header[1], header[2], header[3]]) as usize;
    let tag = u32::from_le_bytes([header[12], header[13], header[14], header[15]]);
    if total_len < USBMUXD_HEADER_LEN {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "Invalid usbmuxd packet length",
        ));
    }
    let payload_len = total_len - USBMUXD_HEADER_LEN;
    let mut payload = vec![0u8; payload_len];
    stream.read_exact(&mut payload).await?;

    let value = Value::from_reader_xml(payload.as_slice())
        .map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;
    let dict = value.into_dictionary().ok_or_else(|| {
        io::Error::new(
            io::ErrorKind::InvalidData,
            "usbmuxd plist is not a dictionary",
        )
    })?;
    Ok((tag, dict))
}

fn make_base_request(message_type: &str) -> Dictionary {
    let mut dict = Dictionary::new();
    dict.insert(
        "MessageType".to_string(),
        Value::String(message_type.to_string()),
    );
    dict.insert(
        "ProgName".to_string(),
        Value::String("upad-host".to_string()),
    );
    dict.insert(
        "ClientVersionString".to_string(),
        Value::String("1.0".to_string()),
    );
    dict
}

pub fn port_to_usbmux_number(port: u16) -> u64 {
    u64::from(port.to_be())
}

pub async fn open_listener(socket_path: &Path) -> io::Result<UnixStream> {
    let mut stream = UnixStream::connect(socket_path).await?;
    let req = encode_plist_packet(make_base_request("Listen"), 1)?;
    stream.write_all(&req).await?;
    stream.flush().await?;

    let (_, resp) = read_plist_packet(&mut stream).await?;
    match resp.get("MessageType").and_then(Value::as_string) {
        Some("Result") => {
            let number = resp
                .get("Number")
                .and_then(Value::as_signed_integer)
                .unwrap_or(-1);
            if number != 0 {
                return Err(io::Error::other(format!(
                    "usbmuxd Listen failed with code {number}"
                )));
            }
        }
        other => {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                format!("Unexpected usbmuxd Listen response: {other:?}"),
            ));
        }
    }

    Ok(stream)
}

pub async fn next_event(stream: &mut UnixStream) -> io::Result<UsbmuxEvent> {
    loop {
        let (_, dict) = read_plist_packet(stream).await?;
        let Some(msg_type) = dict.get("MessageType").and_then(Value::as_string) else {
            continue;
        };
        match msg_type {
            "Attached" => {
                let device_id = dict
                    .get("DeviceID")
                    .and_then(Value::as_unsigned_integer)
                    .unwrap_or(0) as u32;
                let props = dict.get("Properties").and_then(Value::as_dictionary);
                let connection_type = props
                    .and_then(|p| p.get("ConnectionType"))
                    .and_then(Value::as_string)
                    .unwrap_or("Unknown")
                    .to_string();
                let serial = props
                    .and_then(|p| p.get("SerialNumber"))
                    .and_then(Value::as_string)
                    .unwrap_or("")
                    .to_string();
                let product_id = props
                    .and_then(|p| p.get("ProductID"))
                    .and_then(Value::as_unsigned_integer)
                    .unwrap_or(0) as u32;
                return Ok(UsbmuxEvent::Attached(AttachedDevice {
                    device_id,
                    serial,
                    connection_type,
                    product_id,
                }));
            }
            "Detached" => {
                let device_id = dict
                    .get("DeviceID")
                    .and_then(Value::as_unsigned_integer)
                    .unwrap_or(0) as u32;
                return Ok(UsbmuxEvent::Detached { device_id });
            }
            _ => continue,
        }
    }
}

pub async fn connect_device(
    socket_path: &Path,
    device_id: u32,
    port: u16,
) -> io::Result<UnixStream> {
    let mut stream = UnixStream::connect(socket_path).await?;
    let mut req = make_base_request("Connect");
    req.insert(
        "DeviceID".to_string(),
        Value::Integer(i64::from(device_id).into()),
    );
    req.insert(
        "PortNumber".to_string(),
        Value::Integer(port_to_usbmux_number(port).into()),
    );

    let packet = encode_plist_packet(req, 2)?;
    stream.write_all(&packet).await?;
    stream.flush().await?;

    let (_, resp) = read_plist_packet(&mut stream).await?;
    match resp.get("MessageType").and_then(Value::as_string) {
        Some("Result") => {
            let number = resp
                .get("Number")
                .and_then(Value::as_signed_integer)
                .unwrap_or(-1);
            if number == 0 {
                Ok(stream)
            } else {
                Err(io::Error::new(
                    io::ErrorKind::ConnectionRefused,
                    format!("usbmuxd Connect failed with code {number}"),
                ))
            }
        }
        other => Err(io::Error::new(
            io::ErrorKind::InvalidData,
            format!("Unexpected usbmuxd Connect response: {other:?}"),
        )),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encodes_network_order_port() {
        let port: u16 = 49200;
        let encoded = port_to_usbmux_number(port);
        assert_eq!(encoded, u64::from(port.to_be()));
    }

    #[test]
    fn plist_packet_header_has_exact_length() {
        let packet = encode_plist_packet(make_base_request("Listen"), 7).unwrap();
        let len = u32::from_le_bytes(packet[0..4].try_into().unwrap()) as usize;
        let version = u32::from_le_bytes(packet[4..8].try_into().unwrap());
        let msg = u32::from_le_bytes(packet[8..12].try_into().unwrap());
        let tag = u32::from_le_bytes(packet[12..16].try_into().unwrap());
        assert_eq!(len, packet.len());
        assert_eq!(version, 1);
        assert_eq!(msg, 8);
        assert_eq!(tag, 7);
    }
}
