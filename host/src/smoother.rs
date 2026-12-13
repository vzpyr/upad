use std::f32::consts::PI;

use clap::ValueEnum;

use crate::protocol::{FLAG_IN_RANGE, FLAG_TIP_CONTACT, PencilReport};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, ValueEnum)]
pub enum SmoothingMode {
    #[default]
    Off,
    Low,
    Balanced,
    Smooth,
}

fn alpha(cutoff_hz: f32, dt: f32) -> f32 {
    let tau = 1.0 / (2.0 * PI * cutoff_hz);
    1.0 / (1.0 + tau / dt)
}

#[derive(Debug, Clone, Copy, Default)]
struct OneEuro1D {
    initialized: bool,
    x_prev: f32,
    dx_prev: f32,
}

impl OneEuro1D {
    fn reset(&mut self, x: f32) {
        self.initialized = true;
        self.x_prev = x;
        self.dx_prev = 0.0;
    }

    fn clear(&mut self) {
        self.initialized = false;
        self.x_prev = 0.0;
        self.dx_prev = 0.0;
    }

    fn step(&mut self, x: f32, dt: f32, min_cutoff: f32, beta: f32, d_cutoff: f32) -> f32 {
        if !self.initialized || dt <= 0.0 {
            self.reset(x);
            return x;
        }
        let dx = (x - self.x_prev) / dt;
        let a_d = alpha(d_cutoff, dt);
        let dx_hat = a_d * dx + (1.0 - a_d) * self.dx_prev;
        let cutoff = min_cutoff + beta * dx_hat.abs();
        let a = alpha(cutoff, dt);
        let x_hat = a * x + (1.0 - a) * self.x_prev;
        self.x_prev = x_hat;
        self.dx_prev = dx_hat;
        x_hat
    }
}

#[derive(Debug, Clone, Copy)]
struct FilterParams {
    min_cutoff: f32,
    beta: f32,
    d_cutoff: f32,
}

fn params_for(mode: SmoothingMode) -> Option<FilterParams> {
    match mode {
        SmoothingMode::Off => None,
        SmoothingMode::Low => Some(FilterParams {
            min_cutoff: 12.0,
            beta: 25.0,
            d_cutoff: 10.0,
        }),
        SmoothingMode::Balanced => Some(FilterParams {
            min_cutoff: 6.0,
            beta: 15.0,
            d_cutoff: 6.0,
        }),
        SmoothingMode::Smooth => Some(FilterParams {
            min_cutoff: 3.0,
            beta: 8.0,
            d_cutoff: 4.0,
        }),
    }
}

#[derive(Debug, Default)]
pub struct CursorSmoother {
    filter_x: OneEuro1D,
    filter_y: OneEuro1D,
    target: Option<PencilReport>,
    last_in_range: bool,
    last_tip: bool,
    settled: bool,
    last_emitted_x: f32,
    last_emitted_y: f32,
}

impl CursorSmoother {
    pub fn push_target(
        &mut self,
        report: PencilReport,
        mode: SmoothingMode,
    ) -> Option<PencilReport> {
        let in_range = (report.flags & FLAG_IN_RANGE) != 0;
        let tip = (report.flags & FLAG_TIP_CONTACT) != 0;

        if mode == SmoothingMode::Off {
            self.reset();
            return Some(report);
        }

        if !in_range {
            self.last_in_range = false;
            self.last_tip = false;
            self.target = None;
            self.settled = true;
            self.filter_x.clear();
            self.filter_y.clear();
            return Some(report);
        }

        let entering = !self.last_in_range || (tip && !self.last_tip && !self.filter_x.initialized);
        if entering {
            self.filter_x.reset(report.x_norm);
            self.filter_y.reset(report.y_norm);
            self.last_emitted_x = report.x_norm;
            self.last_emitted_y = report.y_norm;
        }

        self.last_in_range = true;
        self.last_tip = tip;
        self.settled = false;
        self.target = Some(report);

        if entering {
            return Some(report);
        }
        None
    }

    pub fn tick(&mut self, dt: f32, mode: SmoothingMode) -> Option<PencilReport> {
        let params = params_for(mode)?;
        if self.settled {
            return None;
        }
        let mut report = self.target?;

        let x = self.filter_x.step(
            report.x_norm,
            dt,
            params.min_cutoff,
            params.beta,
            params.d_cutoff,
        );
        let y = self.filter_y.step(
            report.y_norm,
            dt,
            params.min_cutoff,
            params.beta,
            params.d_cutoff,
        );

        let dx_target = (report.x_norm - x).abs();
        let dy_target = (report.y_norm - y).abs();
        let dx_emit = (self.last_emitted_x - x).abs();
        let dy_emit = (self.last_emitted_y - y).abs();

        if dx_target < 1e-5 && dy_target < 1e-5 && dx_emit < 1e-5 && dy_emit < 1e-5 {
            self.settled = true;
            report.x_norm = report.x_norm.clamp(0.0, 1.0);
            report.y_norm = report.y_norm.clamp(0.0, 1.0);
            self.last_emitted_x = report.x_norm;
            self.last_emitted_y = report.y_norm;
            return Some(report);
        }

        report.x_norm = x.clamp(0.0, 1.0);
        report.y_norm = y.clamp(0.0, 1.0);
        self.last_emitted_x = report.x_norm;
        self.last_emitted_y = report.y_norm;
        Some(report)
    }

    pub fn reset(&mut self) {
        self.filter_x.clear();
        self.filter_y.clear();
        self.target = None;
        self.last_in_range = false;
        self.last_tip = false;
        self.settled = true;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample(x: f32, y: f32, flags: u16) -> PencilReport {
        PencilReport {
            seq: 1,
            timestamp_us: 0,
            x_norm: x,
            y_norm: y,
            pressure: 0.5,
            tilt_x_deg: 0.0,
            tilt_y_deg: 0.0,
            hover_distance: 0.0,
            roll_deg: 0.0,
            flags,
        }
    }

    #[test]
    fn resamples_and_converges_without_jump_on_entry() {
        let mut smoother = CursorSmoother::default();
        let entry = smoother.push_target(
            sample(0.2, 0.3, FLAG_IN_RANGE | FLAG_TIP_CONTACT),
            SmoothingMode::Low,
        );
        assert!(entry.is_some());
        assert_eq!(entry.unwrap().x_norm, 0.2);

        let moved = smoother.push_target(
            sample(0.4, 0.3, FLAG_IN_RANGE | FLAG_TIP_CONTACT),
            SmoothingMode::Low,
        );
        assert!(moved.is_none());

        let dt = 1.0 / 240.0;
        let first = smoother.tick(dt, SmoothingMode::Low).unwrap();
        assert!(first.x_norm > 0.2 && first.x_norm < 0.4);

        let mut last = first;
        for _ in 0..48 {
            if let Some(next) = smoother.tick(dt, SmoothingMode::Low) {
                last = next;
            }
        }
        assert!((last.x_norm - 0.4).abs() < 1e-3);
        assert!((last.y_norm - 0.3).abs() < 1e-3);
    }

    #[test]
    fn resets_cleanly_on_proximity_leave() {
        let mut smoother = CursorSmoother::default();
        smoother.push_target(
            sample(0.8, 0.8, FLAG_IN_RANGE | FLAG_TIP_CONTACT),
            SmoothingMode::Balanced,
        );
        smoother.push_target(sample(0.8, 0.8, 0), SmoothingMode::Balanced);

        let re_entry = smoother
            .push_target(
                sample(0.1, 0.1, FLAG_IN_RANGE | FLAG_TIP_CONTACT),
                SmoothingMode::Balanced,
            )
            .unwrap();
        assert_eq!(re_entry.x_norm, 0.1);
        assert_eq!(re_entry.y_norm, 0.1);
    }
}
