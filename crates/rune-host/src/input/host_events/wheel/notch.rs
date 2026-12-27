//! Browser `DOM_DELTA_PIXEL` discrete mouse-wheel notch classification and raw `WheelEvent`
//! metadata decoding.

use winit::event::MouseScrollDelta;

use super::{clean_zero, is_pinch_wheel_mods};

/// Raw browser `WheelEvent` metadata captured before winit maps `DOM_DELTA_PIXEL` into
/// `MouseScrollDelta::PixelDelta` and discards legacy `wheelDeltaX`/`wheelDeltaY` tick units.
#[derive(Clone, Copy, Debug, PartialEq)]
#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
#[doc(hidden)] pub struct WebWheelMeta {
    /// `WheelEvent.deltaMode` (`0` = `DOM_DELTA_PIXEL`, `1` = `DOM_DELTA_LINE`, `2` = `DOM_DELTA_PAGE`).
    pub delta_mode: u8,
    /// Raw `WheelEvent.deltaX` in CSS pixels (or lines/pages per `delta_mode`).
    pub delta_x: f32,
    /// Raw `WheelEvent.deltaY` in CSS pixels (or lines/pages per `delta_mode`).
    pub delta_y: f32,
    /// Raw `WheelEvent.wheelDeltaX` when exposed by the browser.
    pub wheel_delta_x: Option<f32>,
    /// Raw `WheelEvent.wheelDeltaY` when exposed by the browser.
    pub wheel_delta_y: Option<f32>,
}

/// Decodes the 5-lane `[deltaMode, deltaX, deltaY, wheelDeltaX, wheelDeltaY]` buffer written by
/// `bridge.js`'s `takeWheelMeta` into a [`WebWheelMeta`].
#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
#[doc(hidden)] pub fn decode_web_wheel_meta(buf: &[f64; 5]) -> Option<WebWheelMeta> {
    let [mode, dx, dy, wdx, wdy] = *buf;
    if !(0.0..=f64::from(u8::MAX)).contains(&mode) || !dx.is_finite() || !dy.is_finite() {
        return None;
    }
    Some(WebWheelMeta {
        delta_mode: mode as u8,
        delta_x: dx as f32,
        delta_y: dy as f32,
        wheel_delta_x: wdx.is_finite().then_some(wdx as f32),
        wheel_delta_y: wdy.is_finite().then_some(wdy as f32),
    })
}

/// Result of classifying a browser `DOM_DELTA_PIXEL` event as a discrete mouse-wheel notch.
///
/// `ticks` and `ticks_x` carry the signed integer vertical and horizontal notch counts (`0.0`
/// on the inactive axis) only when the integer notch count is uniquely determined across all
/// plausible `(os_scale, browser_zoom)` factorizations of `window.devicePixelRatio`, and both
/// are `None` when multiple integer notch counts remain consistent (while still classifying the
/// event as discrete for smooth `WheelEase`).
#[derive(Clone, Copy, Debug, PartialEq)]
#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
#[doc(hidden)] pub struct WebNotch {
    pub ticks: Option<f32>,
    pub ticks_x: Option<f32>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
#[doc(hidden)] pub enum UniqueK {
    None,
    One(i32),
    Ambiguous,
}

impl UniqueK {
    #[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
    fn record(&mut self, k: i32) {
        *self = match *self {
            Self::None => Self::One(k),
            Self::One(prev) if prev == k => Self::One(k),
            Self::One(_) | Self::Ambiguous => Self::Ambiguous,
        };
    }
}

#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
#[doc(hidden)] pub const BROWSER_ZOOMS: [f64; 26] = [
    0.25,
    0.30,
    0.33,
    1.0 / 3.0,
    0.50,
    0.67,
    2.0 / 3.0,
    0.75,
    0.80,
    0.90,
    1.00,
    1.10,
    1.20,
    1.25,
    1.33,
    4.0 / 3.0,
    1.40,
    1.50,
    1.60,
    1.75,
    2.00,
    2.25,
    2.50,
    3.00,
    4.00,
    5.00,
];

#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
fn snap_browser_zoom(raw_zoom: f64) -> Option<f64> {
    BROWSER_ZOOMS
        .into_iter()
        .find(|&p| (raw_zoom - p).abs() <= p * 5e-5)
}

/// Records every positive integer notch count `k >= 1` whose Blink zoom-truncated tick magnitude
/// `trunc(120 * k / zoom)` equals `ai`, returning `true` if at least one `k` matched.
#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
fn record_zoom_notch_counts(ai: f64, zoom: f64, unique: &mut UniqueK) -> bool {
    if !zoom.is_finite() || !(0.25 - 1e-5..=5.0 + 1e-5).contains(&zoom) {
        return false;
    }
    let eps = if (zoom * 64.0).fract() == 0.0 {
        0.0
    } else {
        zoom * 5e-7
    };
    let z_lo = zoom - eps;
    let z_hi = zoom + eps;
    let k_min = ((ai * z_lo) / 120.0).floor().max(1.0) as i32;
    let k_max = (((ai + 1.0) * z_hi) / 120.0).ceil().min(10_000.0) as i32;
    let mut hit = false;
    for k in k_min..=k_max {
        let lo = (120.0 * f64::from(k) / z_hi).trunc();
        let hi = (120.0 * f64::from(k) / z_lo).trunc();
        if (lo..=hi).contains(&ai) {
            unique.record(k);
            hit = true;
        }
    }
    hit
}

/// Validates that the zoom-invariant scroll distance per 120-unit tick (`120 * |delta| / |wheelDelta|`,
/// bounded across `wheelDelta` truncation `[ai, ai + 1)`) is plausible for a discrete mouse wheel
/// rather than a tiny/fractional high-resolution wheel delta or a continuous touchpad ratio.
///
/// On non-macOS platforms, accepts any `32.0..=4000.0` DIP step per 120-unit tick so Linux
/// Wayland / KDE Plasma scroll-speed multipliers (e.g. `50`, `80`, `120`, `150` DIPs at
/// `wheelDeltaY = -120`) ease smoothly alongside standard Windows `100/3` line multiples and
/// GTK `53.33` px steps, while still rejecting tiny `< 32` DIP deltas; Blink/WebKit's
/// `wheelDelta ≈ -3 * delta` continuous trackpad formula is rejected upstream before this check.
#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
fn is_plausible_discrete_step_dips(ad: f64, ai: f64, is_mac: bool) -> bool {
    let tol = 0.05_f64.max(ad * 1e-4);
    let d_lo = (ad - tol).max(0.0);
    let d_hi = ad + tol;
    let step_lo = (120.0 * d_lo) / (ai + 1.0);
    let step_hi = (120.0 * d_hi) / ai;
    if is_mac {
        step_hi >= 4.0 && step_lo <= 4000.0
    } else {
        step_hi >= 32.0 && step_lo <= 4000.0
    }
}

/// Classifies whether a browser `MouseScrollDelta::PixelDelta` came from a discrete notched mouse
/// wheel (as Chromium and WebKit/Safari emit with `deltaMode === 0`) rather than a continuous
/// touchpad/trackpad or high-resolution free-spinning wheel.
///
/// Requires single-axis motion (`delta_x == 0.0` XOR `delta_y == 0.0`), opposite-sign integer
/// legacy `wheelDeltaX`/`wheelDeltaY`, rejection of Blink/WebKit's `trunc(-3 * delta)` continuous
/// formula, a zoom-invariant plausible discrete step distance per tick, and at least one matching
/// `(os_scale, browser_zoom)` factorization of `scale`.
///
/// Returns `Some(WebNotch { ticks, ticks_x })` when discrete (with `Some(±k)` on the active
/// axis and `Some(0.0)` on the inactive axis when uniquely determined across all plausible
/// OS/zoom pairs, or both `None` when multiple notch counts remain consistent), or `None` to
/// keep the event pixel-precise.
#[cfg_attr(not(any(target_arch = "wasm32", test, feature = "test-hooks")), allow(dead_code))]
#[doc(hidden)] pub fn web_pixel_delta_notch(
    delta: MouseScrollDelta,
    scale: f32,
    is_mac: bool,
    mods: crate::Mods,
    meta: Option<WebWheelMeta>,
) -> Option<WebNotch> {
    let MouseScrollDelta::PixelDelta(_) = delta else {
        return None;
    };
    if is_pinch_wheel_mods(mods) || !scale.is_finite() || scale <= 0.0 {
        return None;
    }
    let meta = meta?;
    if meta.delta_mode != 0 || !meta.delta_x.is_finite() || !meta.delta_y.is_finite() {
        return None;
    }
    // Require strictly single-axis CSS pixel delta so dual-axis diagonal events such as
    // `(100, 100)` / `(-120, -120)` or sub-pixel diagonals never classify as a mouse notch.
    if (meta.delta_x == 0.0) == (meta.delta_y == 0.0) {
        return None;
    }
    // Require legacy `wheelDeltaX`/`wheelDeltaY` to be present (Chromium & WebKit/Safari expose
    // them on `DOM_DELTA_PIXEL`; Firefox uses `DOM_DELTA_LINE`).
    let (wdx, wdy) = match (meta.wheel_delta_x, meta.wheel_delta_y) {
        (Some(x), Some(y)) if x.is_finite() && y.is_finite() => (x, y),
        (Some(x), None) if x.is_finite() && meta.delta_y == 0.0 => (x, 0.0),
        (None, Some(y)) if y.is_finite() && meta.delta_x == 0.0 => (0.0, y),
        _ => return None,
    };
    // Require single-axis `wheelDelta` aligned with the active CSS delta axis.
    if (wdx == 0.0) == (wdy == 0.0) {
        return None;
    }
    if (meta.delta_x != 0.0 && wdx == 0.0) || (meta.delta_y != 0.0 && wdy == 0.0) {
        return None;
    }
    let (d, wd) = if meta.delta_y != 0.0 {
        (meta.delta_y, wdy)
    } else {
        (meta.delta_x, wdx)
    };
    // Browser `delta{X,Y}` and legacy `wheelDelta{X,Y}` always have opposite signs.
    if (d > 0.0) != (wd < 0.0) {
        return None;
    }
    // WebIDL `wheelDelta{X,Y}` are signed integers (`long`).
    let a = f64::from(wd.abs());
    let ai = a.round();
    if !(1.0..=120_000.0).contains(&ai) || (a - ai).abs() >= 0.01 {
        return None;
    }
    // Reject Blink/WebKit's continuous trackpad formula (`static_cast<int>(-3.0 * delta)`,
    // whose truncation error is in `[0.0, 1.0)`), except on non-macOS when the event lands on
    // Linux Ozone/Wayland's discrete mouse-wheel lattice: integer CSS pixel delta `|d| >= 4.0`
    // (`|d - round(d)| <= 0.05`) and `|wd|` an exact multiple of `15` within `0.01` (`1/8` of a
    // 120-unit detent, covering `40/-120`, `120/-360`, and `REL_WHEEL_HI_RES` `5/-15`, `10/-30`,
    // `20/-60`), while still rejecting fractional trackpad deltas, non-15 `wd`, dual-axis
    // diagonals, and all macOS trackpads.
    let near_neg3 = (f64::from(wd) + 3.0 * f64::from(d)).abs() <= 1.25;
    let lattice_wheel = if near_neg3 {
        if is_mac {
            return None;
        }
        let ad = f64::from(d.abs());
        let is_int_delta = ad >= 4.0 && (ad - ad.round()).abs() <= 0.05;
        let is_mul_15 = (a - (a / 15.0).round() * 15.0).abs() <= 0.01;
        if !(is_int_delta && is_mul_15) {
            return None;
        }
        true
    } else {
        false
    };
    // Reject implausible zoom-invariant scroll distances per 120-unit tick (`120 * |d| / |wd|`),
    // filtering tiny `< 32` DIP deltas (or `< 4` on macOS) and extreme outliers (`> 4000` DIPs).
    if !is_plausible_discrete_step_dips(f64::from(d.abs()), ai, is_mac) {
        return None;
    }
    let s = f64::from(scale);
    let mut unique = UniqueK::None;
    let mut matched = false;
    if is_mac || s >= 1.0 - 1e-6 {
        matched |= record_zoom_notch_counts(ai, 1.0, &mut unique);
    }
    // Note: without browser-exposed OS scale vs. page zoom, `(dy = 50, wd = -60, dpr = 2)` on
    // Windows/Linux (`1×` OS `200%` zoom full 3-line notch vs. `2×` HiDPI `100%` zoom half-notch)
    // and `(dy = 30, wd = -60, dpr = 2)` on macOS (AppKit discrete clicks span `[4..4000]` DIPs)
    // are bit-for-bit identical in the DOM; a high-res wheel's next non-matching delta latches
    // `WheelLock::DeltaKind::Precise` for the rest of the run.
    if is_mac {
        for os in [1.0, 2.0, 3.0] {
            let raw = s / os;
            if let Some(z) = snap_browser_zoom(raw) {
                matched |= record_zoom_notch_counts(ai, z, &mut unique);
            }
            // Keep un-snapped `raw` as an ambiguity detector only so arbitrary Retina/non-Retina
            // splits cannot manufacture false matches while still catching ambiguous `k`.
            let _ = record_zoom_notch_counts(ai, raw, &mut unique);
        }
    } else {
        // Support direct `1×`-OS custom zoom factors (e.g. `115%` -> `wd = -104`); discrete
        // Windows/Linux step-size bounds (`32..=4000` DIPs/tick) are enforced above.
        matched |= record_zoom_notch_counts(ai, s, &mut unique);
        for n in 8..=40 {
            let os = f64::from(n) * 0.125;
            if let Some(z) = snap_browser_zoom(s / os) {
                matched |= record_zoom_notch_counts(ai, z, &mut unique);
            }
        }
        // Allow non-macOS `1/8`-notch multiples of `15` on the Linux Ozone/Wayland mouse-wheel
        // lattice (`5/-15`, `10/-30`, `20/-60`, etc.). Sub-detent steps (`ai % 120 != 0`) leave
        // `ticks = None` so they ease smoothly without fabricating an integer full-notch count.
        if lattice_wheel {
            matched = true;
            if (ai as i64) % 120 != 0 {
                unique = UniqueK::Ambiguous;
            }
        }
    }
    if !matched {
        return None;
    }
    // O(1) closed-form continuous ambiguity guard on Windows/Linux: if arbitrary OS/zoom pairs
    // consistent with `scale` can produce more than one integer notch count `k`, keep
    // `notch = true` for smooth WheelEase while leaving `ticks = None`.
    if !is_mac && matches!(unique, UniqueK::One(_)) {
        let z_min = (s / 5.0).max(0.25) - 1e-5;
        let z_max = s.min(5.0) + 1e-5;
        if z_min <= z_max {
            let k_lo = ((ai * z_min) / 120.0).ceil().max(1.0) as i32;
            let k_hi = (((ai + 1.0) * z_max) / 120.0).ceil() as i32 - 1;
            if k_lo < k_hi {
                unique = UniqueK::Ambiguous;
            } else if k_lo == k_hi {
                unique.record(k_lo);
            }
        }
    }
    let (ticks, ticks_x) = match unique {
        UniqueK::One(k) if meta.delta_y != 0.0 => {
            let sign_y = if wdy < 0.0 { -1.0 } else { 1.0 };
            (Some(clean_zero(sign_y * (k as f32))), Some(0.0))
        }
        UniqueK::One(k) => {
            let sign_x = if wdx < 0.0 { -1.0 } else { 1.0 };
            (Some(0.0), Some(clean_zero(sign_x * (k as f32))))
        }
        UniqueK::None | UniqueK::Ambiguous => (None, None),
    };
    Some(WebNotch { ticks, ticks_x })
}
