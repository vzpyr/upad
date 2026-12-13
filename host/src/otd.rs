use std::env;
use std::fs::read_to_string;
use std::path::PathBuf;

use serde::Deserialize;
use tokio::process::Command;

use crate::tablets::TabletProfile;

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct TabletArea {
    pub width: f32,
    pub height: f32,
    pub x: f32,
    pub y: f32,
    pub rotation_deg: f32,
}

impl TabletArea {
    pub fn full_for(profile: &TabletProfile) -> Self {
        Self {
            width: profile.width_mm,
            height: profile.height_mm,
            x: profile.width_mm * 0.5,
            y: profile.height_mm * 0.5,
            rotation_deg: 0.0,
        }
    }

    pub fn aspect_ratio(&self) -> f32 {
        if self.height > 0.0 && self.width > 0.0 {
            self.width / self.height
        } else {
            1.0
        }
    }

    pub fn map_norm(&self, profile: &TabletProfile, x_norm: f32, y_norm: f32) -> (f32, f32) {
        let xn = x_norm.clamp(0.0, 1.0);
        let yn = y_norm.clamp(0.0, 1.0);
        let dx = (xn - 0.5) * self.width;
        let dy = (yn - 0.5) * self.height;

        let (tx, ty) = if self.rotation_deg.abs() < f32::EPSILON {
            (self.x + dx, self.y + dy)
        } else {
            let rad = self.rotation_deg.to_radians();
            let c = rad.cos();
            let s = rad.sin();
            (self.x + dx * c - dy * s, self.y + dx * s + dy * c)
        };

        (
            (tx / profile.width_mm).clamp(0.0, 1.0),
            (ty / profile.height_mm).clamp(0.0, 1.0),
        )
    }
}

#[derive(Deserialize)]
struct OtdSettingsFile {
    #[serde(rename = "Profiles")]
    profiles: Option<Vec<OtdProfileEntry>>,
}

#[derive(Deserialize)]
struct OtdProfileEntry {
    #[serde(rename = "Tablet")]
    tablet: Option<String>,
    #[serde(rename = "AbsoluteModeSettings")]
    absolute_mode_settings: Option<OtdAbsoluteModeSettings>,
}

#[derive(Deserialize)]
struct OtdAbsoluteModeSettings {
    #[serde(rename = "Tablet")]
    tablet: Option<OtdAreaEntry>,
}

#[derive(Deserialize)]
struct OtdAreaEntry {
    #[serde(rename = "Width")]
    width: f32,
    #[serde(rename = "Height")]
    height: f32,
    #[serde(rename = "X")]
    x: f32,
    #[serde(rename = "Y")]
    y: f32,
    #[serde(rename = "Rotation")]
    rotation: Option<f32>,
}

pub fn parse_otd_getareas_output(output: &str) -> Option<TabletArea> {
    for line in output.lines() {
        let Some(rest) = line.trim().strip_prefix("Tablet area:") else {
            continue;
        };
        let start = rest.find('[')?;
        let end = rest.rfind(']')?;
        if end <= start {
            continue;
        }
        let inner = &rest[start + 1..end];
        let (dims_part, pos_rot_part) = inner.split_once('@')?;
        let (w_str, h_str) = dims_part.split_once('x')?;
        let (pos_part, rot_part) = pos_rot_part.rsplit_once(':')?;
        let pos_clean = pos_part
            .trim()
            .trim_start_matches(['<', '('])
            .trim_end_matches(['>', ')']);
        let (x_str, y_str) = pos_clean.split_once(',')?;
        let rot_clean = rot_part.trim().trim_end_matches('°');

        let width: f32 = w_str.trim().replace(',', ".").parse().ok()?;
        let height: f32 = h_str.trim().replace(',', ".").parse().ok()?;
        let x: f32 = x_str.trim().replace(',', ".").parse().ok()?;
        let y: f32 = y_str.trim().replace(',', ".").parse().ok()?;
        let rotation_deg: f32 = rot_clean.replace(',', ".").parse().ok()?;

        if width > 0.0 && height > 0.0 {
            return Some(TabletArea {
                width,
                height,
                x,
                y,
                rotation_deg,
            });
        }
    }
    None
}

fn otd_settings_path() -> Option<PathBuf> {
    if let Ok(xdg) = env::var("XDG_CONFIG_HOME")
        && !xdg.is_empty()
    {
        return Some(PathBuf::from(xdg).join("OpenTabletDriver/settings.json"));
    }
    let home = env::var("HOME").ok()?;
    Some(PathBuf::from(home).join(".config/OpenTabletDriver/settings.json"))
}

pub fn parse_settings_json(json_str: &str, tablet_name: &str) -> Option<TabletArea> {
    let settings: OtdSettingsFile = serde_json::from_str(json_str).ok()?;
    for profile in settings.profiles? {
        if profile.tablet.as_deref() == Some(tablet_name)
            && let Some(abs) = profile.absolute_mode_settings
            && let Some(area) = abs.tablet
            && area.width > 0.0
            && area.height > 0.0
        {
            return Some(TabletArea {
                width: area.width,
                height: area.height,
                x: area.x,
                y: area.y,
                rotation_deg: area.rotation.unwrap_or(0.0),
            });
        }
    }
    None
}

pub async fn query_active_tablet_area(profile: &TabletProfile) -> TabletArea {
    if let Ok(output) = Command::new("otd")
        .arg("getareas")
        .arg(profile.otd_name)
        .output()
        .await
        && output.status.success()
        && let Ok(text) = String::from_utf8(output.stdout)
        && let Some(area) = parse_otd_getareas_output(&text)
    {
        return area;
    }

    if let Some(path) = otd_settings_path()
        && let Ok(json_str) = read_to_string(path)
        && let Some(area) = parse_settings_json(&json_str, profile.otd_name)
    {
        return area;
    }

    TabletArea::full_for(profile)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::tablets::resolve_tablet_profile;

    #[test]
    fn parses_otd_getareas_output() {
        let sample = "\
Display area: [3440x1440@<1720, 720>:0°],
Tablet area: [311x130.18605@<155.5, 108>:0°],
";
        let area = parse_otd_getareas_output(sample).unwrap();
        assert!((area.width - 311.0).abs() < 1e-4);
        assert!((area.height - 130.18605).abs() < 1e-4);
        assert!((area.x - 155.5).abs() < 1e-4);
        assert!((area.y - 108.0).abs() < 1e-4);
        assert_eq!(area.rotation_deg, 0.0);
    }

    #[test]
    fn parses_settings_json_tablet_area() {
        let sample = r#"{
          "Profiles": [
            {
              "Tablet": "Wacom PTH-860",
              "AbsoluteModeSettings": {
                "Tablet": { "Width": 200.0, "Height": 100.0, "X": 155.5, "Y": 108.0, "Rotation": 15.0 }
              }
            }
          ]
        }"#;
        let area = parse_settings_json(sample, "Wacom PTH-860").unwrap();
        assert_eq!(area.width, 200.0);
        assert_eq!(area.height, 100.0);
        assert_eq!(area.rotation_deg, 15.0);
    }

    #[test]
    fn maps_norm_into_active_otd_subrectangle() {
        let profile = resolve_tablet_profile("pth-860").unwrap();
        let area = TabletArea {
            width: 311.0,
            height: 108.0,
            x: 155.5,
            y: 108.0,
            rotation_deg: 0.0,
        };
        let (x0, y0) = area.map_norm(profile, 0.0, 0.0);
        let (x1, y1) = area.map_norm(profile, 1.0, 1.0);
        assert!((x0 - 0.0).abs() < 1e-5);
        assert!((y0 - 0.25).abs() < 1e-5);
        assert!((x1 - 1.0).abs() < 1e-5);
        assert!((y1 - 0.75).abs() < 1e-5);
    }
}
