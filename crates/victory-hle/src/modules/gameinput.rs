//! `gameinput.dll`: input devices from the host. Gamepads come from XInput
//! (host slots 0-3) and, in the slots XInput leaves empty, from HID
//! ([`playstation`]: DualShock 4, DualSense, DualSense Edge, ported from
//! KyleS98/VIctory-Neo; `VICTORY_DUALSENSE`); while none is connected, the
//! keyboard and the mouse
//! drive one stand-in gamepad: the keys by a PC layout ([`PC_KEYS`] over
//! `FALLBACK_BUTTONS`, `VICTORY_PAD_KEYS`), the captured mouse as its right
//! stick and triggers ([`Look`], `VICTORY_MOUSE_CAPTURE`). The keyboard is a
//! device of its own too. A poll thread turns host state into readings (a new
//! one per change) and runs device callbacks on connect and disconnect.
//!
//! The PC key layout and the mouse look are ported from KyleS98/VIctory-Neo
//! (GPL-3.0-or-later, as this file is); its title hooks (native mouse aiming,
//! key prompts, vehicle seats) are not.
#![allow(non_snake_case)]
// Title code calls these through the objects, passing pointers the real API
// would trust.
#![allow(clippy::not_unsafe_ptr_arg_deref)]

use std::collections::VecDeque;
use std::ffi::c_void;
use std::ops::Deref;
use std::ptr::NonNull;
use std::sync::atomic::{AtomicU32, AtomicU64, Ordering};
use std::sync::{Condvar, LazyLock, Mutex, MutexGuard, PoisonError};
use std::thread::ThreadId;
use std::time::{Duration, Instant};

use super::xasync::{E_INVALIDARG, E_NOTIMPL};
use super::xgameruntime::{HRESULT, S_OK};
use crate::{HleExport, HleModule};

// PlayStation pads (DualShock 4, DualSense, DualSense Edge) read straight
// from HID, USB or Bluetooth; via KyleS98/VIctory-Neo, the DualShock 4 and
// rumble from FrancescoGelosoEterea/VIscosity (d8db7a0, by marquezini).
#[cfg(any(windows, test))]
mod playstation;

/// Stops the motors of the PlayStation pads read over HID, before the
/// process ends (XInput pads stop by themselves when it does).
pub(crate) fn stop_rumble() {
    #[cfg(windows)]
    if playstation::stop_rumble() {
        // Their readers send it with their next report.
        std::thread::sleep(Duration::from_millis(100));
    }
}

/// The documented errors.
pub const DEVICE_DISCONNECTED: HRESULT = 0x838A_0001_u32 as i32;
pub const DEVICE_NOT_FOUND: HRESULT = 0x838A_0002_u32 as i32;
pub const READING_NOT_FOUND: HRESULT = 0x838A_0003_u32 as i32;
pub const REFERENCE_TOO_OLD: HRESULT = 0x838A_0004_u32 as i32;
const E_NOINTERFACE: HRESULT = 0x8000_4002_u32 as i32;

/// Input kinds (bits) our devices have.
const KEYBOARD_KIND: u32 = 0x10;
const GAMEPAD_KIND: u32 = 0x4_0000;
/// Device status of a connected device: connected, input enabled.
const STATUS_CONNECTED: u32 = 0x3;
const ASYNC_ENUMERATION: u32 = 1;

/// Gamepad buttons; the title maps each bit to one of its pad buttons.
const MENU: u32 = 0x1;
const VIEW: u32 = 0x2;
const A: u32 = 0x4;
const B: u32 = 0x8;
const X: u32 = 0x10;
const Y: u32 = 0x20;
const UP: u32 = 0x40;
const DOWN: u32 = 0x80;
const LEFT: u32 = 0x100;
const RIGHT: u32 = 0x200;
const LEFT_SHOULDER: u32 = 0x400;
const RIGHT_SHOULDER: u32 = 0x800;
const LEFT_STICK: u32 = 0x1000;
const RIGHT_STICK: u32 = 0x2000;

/// Devices: host pad slots, the keyboard's stand-in pad, the keyboard.
const PADS: usize = 4;
const FALLBACK: usize = PADS;
const KEYBOARD: usize = PADS + 1;
const DEVICES: usize = PADS + 2;

/// Readings kept per device for next/previous lookups.
const HISTORY: usize = 256;
const POLL: Duration = Duration::from_millis(8);

/// The keyboard's stand-in gamepad (virtual key, button); README lists it.
/// Sticks: W/A/S/D left, I/J/K/L right; triggers Z and C. This is the whole
/// layout with `VICTORY_PAD_KEYS=classic`; by default [`PC_KEYS`] take some
/// of these keys over and the rest stay as here.
const FALLBACK_BUTTONS: [(u8, u32); 14] = [
    (0x1B, MENU), // Esc
    (0x09, VIEW), // Tab
    (0x0D, A),    // Enter
    (0x08, B),    // Backspace
    (b'X', X),
    (b'Y', Y),
    (0x26, UP), // arrows
    (0x28, DOWN),
    (0x25, LEFT),
    (0x27, RIGHT),
    (b'Q', LEFT_SHOULDER),
    (b'E', RIGHT_SHOULDER),
    (b'F', LEFT_STICK),
    (b'H', RIGHT_STICK),
];

/// A gamepad reading: triggers 0 to 1, sticks -1 to 1 (up positive).
#[repr(C)]
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct PadState {
    buttons: u32,
    left_trigger: f32,
    right_trigger: f32,
    left_x: f32,
    left_y: f32,
    right_x: f32,
    right_y: f32,
}

/// One key held down: scan code (0xE0xx when extended), character, key.
#[repr(C)]
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct KeyState {
    scan_code: u32,
    code_point: u32,
    virtual_key: u8,
    dead_key: bool,
}

const _: () = assert!(size_of::<KeyState>() == 12 && size_of::<PadState>() == 28);

/// The captured mouse: where it would be had nothing held it (the sum of
/// its raw motion, y down), and its buttons (0x1 left, 0x2 right, 0x4
/// middle). Not a GameInput mouse reading: the title turns its camera with a
/// pad's right stick alone, so the mouse only feeds [`MouseLook`].
#[derive(Clone, Copy, Debug, Default, PartialEq)]
struct MouseState {
    buttons: u32,
    position_x: i64,
    position_y: i64,
}

/// Host input, or a fake in tests.
trait Source: Send {
    /// The pad in host slot `slot`, `None` when the slot is empty.
    fn pad(&mut self, slot: usize) -> Option<PadState>;
    /// Keys held down; none while the title's window lacks focus.
    fn keys(&mut self) -> Vec<KeyState>;
    /// The captured mouse, `None` while it is not captured. `stand_in`: no
    /// host pad is connected, so the stand-in pad is there to take it; the
    /// host captures the mouse only then.
    fn mouse(&mut self, _stand_in: bool) -> Option<MouseState> {
        None
    }
    /// Motor speeds: low frequency (left), high frequency (right).
    fn rumble(&mut self, slot: usize, low: u16, high: u16);
}

/// What a key of the stand-in pad is, where a layout says so.
#[derive(Clone, Copy, Debug, PartialEq)]
enum PadKey {
    Button(u32),
    LeftTrigger,
    RightTrigger,
}

/// The PC layout, the stand-in pad's default: the keyboard as third-person
/// games on a PC have it, on the pad layout usual for them (A run, X jump, Y
/// into a vehicle, B reload, the left bumper the weapons, the right one
/// cover, a press of the left stick crouch, of the right one a look back).
/// W/A/S/D stay the left stick, Enter A, Backspace B, Esc Menu and the
/// arrows the D-pad ([`FALLBACK_BUTTONS`]); the mouse looks and its buttons
/// are the triggers ([`Look`]). Players here play on the keyboard, so this
/// is what an unset `VICTORY_PAD_KEYS` gives.
const PC_KEYS: &str = "LShift=A,Space=X,F=Y,R=B,Tab=LB,Q=RB,LCtrl=L3,C=R3,V=View";

/// A layout's keys (`<key>=<button>,...`). `pc` puts in [`PC_KEYS`] and
/// `classic` takes out every key named so far, so `pc,G=Y,Space=A` is the PC
/// layout with two keys changed and a list without `pc` changes single keys
/// of [`FALLBACK_BUTTONS`] alone. A key named here is that button alone: what
/// [`FALLBACK_BUTTONS`], the sticks' letters and the triggers' say of it no
/// longer holds. Keys: a letter, a digit, `Space`, `Enter`, `Tab`, `Esc`,
/// `Back`, `Up`, `Down`, `Left`, `Right`, `CapsLock`, `LShift`, `RShift`,
/// `LCtrl`, `RCtrl`, `LAlt`, `RAlt`. Buttons: `A`, `B`, `X`, `Y`, `LB`, `RB`,
/// `LT`, `RT`, `L3`, `R3`, `Menu`, `View`, `Up`, `Down`, `Left`, `Right`.
/// What is not understood is said and left out.
fn parse_pad_keys(text: &str) -> Vec<(u8, PadKey)> {
    let key = |name: &str| -> Option<u8> {
        Some(match name.to_ascii_lowercase().as_str() {
            "space" => 0x20,
            "enter" => 0x0D,
            "tab" => 0x09,
            "esc" => 0x1B,
            "back" => 0x08,
            "up" => 0x26,
            "down" => 0x28,
            "left" => 0x25,
            "right" => 0x27,
            "capslock" => 0x14,
            // The keyboard device reports the left and right modifier keys
            // apart (`Host::keys`), never the shared 0x10-0x12.
            "lshift" | "shift" => 0xA0,
            "rshift" => 0xA1,
            "lctrl" | "ctrl" => 0xA2,
            "rctrl" => 0xA3,
            "lalt" | "alt" => 0xA4,
            "ralt" => 0xA5,
            k if k.len() == 1 && k.as_bytes()[0].is_ascii_alphanumeric() => {
                k.as_bytes()[0].to_ascii_uppercase()
            }
            _ => return None,
        })
    };
    let button = |name: &str| -> Option<PadKey> {
        Some(match name.to_ascii_lowercase().as_str() {
            "a" => PadKey::Button(A),
            "b" => PadKey::Button(B),
            "x" => PadKey::Button(X),
            "y" => PadKey::Button(Y),
            "lb" => PadKey::Button(LEFT_SHOULDER),
            "rb" => PadKey::Button(RIGHT_SHOULDER),
            "l3" => PadKey::Button(LEFT_STICK),
            "r3" => PadKey::Button(RIGHT_STICK),
            "menu" => PadKey::Button(MENU),
            "view" => PadKey::Button(VIEW),
            "up" => PadKey::Button(UP),
            "down" => PadKey::Button(DOWN),
            "left" => PadKey::Button(LEFT),
            "right" => PadKey::Button(RIGHT),
            "lt" => PadKey::LeftTrigger,
            "rt" => PadKey::RightTrigger,
            _ => return None,
        })
    };
    let mut keys: Vec<(u8, PadKey)> = Vec::new();
    // The last word on a key holds.
    let give = |keys: &mut Vec<(u8, PadKey)>, k: u8, b: PadKey| {
        keys.retain(|(known, _)| *known != k);
        keys.push((k, b));
    };
    for part in text.split(',').map(str::trim).filter(|p| !p.is_empty()) {
        if part.eq_ignore_ascii_case("pc") {
            for (k, b) in parse_pad_keys(PC_KEYS) {
                give(&mut keys, k, b);
            }
            continue;
        }
        if part.eq_ignore_ascii_case("classic") {
            keys.clear();
            continue;
        }
        match part
            .split_once('=')
            .and_then(|(k, b)| Some((key(k.trim())?, button(b.trim())?)))
        {
            Some((k, b)) => give(&mut keys, k, b),
            None => tracing::warn!(part, "VICTORY_PAD_KEYS: not a key and a button, left out"),
        }
    }
    keys
}

/// The layout `VICTORY_PAD_KEYS` asks for: unset or empty, the PC layout
/// ([`PC_KEYS`]); `classic`, [`FALLBACK_BUTTONS`] alone (the stand-in pad as
/// it was before the PC layout); otherwise as [`parse_pad_keys`] reads it.
fn layout(value: Option<&str>) -> Vec<(u8, PadKey)> {
    match value.map(str::trim) {
        None | Some("") => parse_pad_keys("pc"),
        Some(text) => parse_pad_keys(text),
    }
}

fn pad_keys() -> &'static [(u8, PadKey)] {
    static KEYS: LazyLock<Vec<(u8, PadKey)>> = LazyLock::new(|| {
        let value = std::env::var("VICTORY_PAD_KEYS").ok();
        let keys = layout(value.as_deref());
        tracing::info!(
            layout = value.as_deref().unwrap_or("pc"),
            keys = keys.len(),
            "the keyboard's stand-in pad layout (VICTORY_PAD_KEYS; classic: the old one)"
        );
        keys
    });
    &KEYS
}

/// The stand-in pad for the keys held, by the start's layout.
fn fallback(keys: &[KeyState]) -> PadState {
    fallback_with(keys, pad_keys())
}

/// The stand-in pad for the keys held, `given` being the layout's own keys
/// ([`layout`]). A key the layout names is that button alone; every other
/// key is what [`FALLBACK_BUTTONS`] and the sticks' and triggers' letters
/// say. W and L, which the scripted runs (`VICTORY_KEYS`) walk and turn
/// with, are in no layout of ours, so they stay the left stick up and the
/// right stick right under every one.
fn fallback_with(keys: &[KeyState], given: &[(u8, PadKey)]) -> PadState {
    let held = |vk: u8| keys.iter().any(|k| k.virtual_key == vk);
    let given_key = |vk: u8| given.iter().any(|(k, _)| *k == vk);
    let on = |vk: u8| {
        if held(vk) && !given_key(vk) {
            1.0
        } else {
            0.0
        }
    };
    let mut pad = PadState {
        buttons: FALLBACK_BUTTONS
            .iter()
            .filter(|(vk, _)| on(*vk) != 0.0)
            .fold(0, |all, (_, bit)| all | bit),
        left_trigger: on(b'Z'),
        right_trigger: on(b'C'),
        left_x: on(b'D') - on(b'A'),
        left_y: on(b'W') - on(b'S'),
        right_x: on(b'L') - on(b'J'),
        right_y: on(b'I') - on(b'K'),
    };
    for (_, key) in given.iter().filter(|(vk, _)| held(*vk)) {
        match key {
            PadKey::Button(bit) => pad.buttons |= bit,
            PadKey::LeftTrigger => pad.left_trigger = 1.0,
            PadKey::RightTrigger => pad.right_trigger = 1.0,
        }
    }
    pad
}

/// Two pads as one: buttons of both, and of each axis and trigger the one
/// pushed further.
fn merged(a: PadState, b: PadState) -> PadState {
    let further = |x: f32, y: f32| if y.abs() > x.abs() { y } else { x };
    PadState {
        buttons: a.buttons | b.buttons,
        left_trigger: further(a.left_trigger, b.left_trigger),
        right_trigger: further(a.right_trigger, b.right_trigger),
        left_x: further(a.left_x, b.left_x),
        left_y: further(a.left_y, b.left_y),
        right_x: further(a.right_x, b.right_x),
        right_y: further(a.right_y, b.right_y),
    }
}

/// The captured mouse as the stand-in pad's right stick and triggers
/// (`VICTORY_MOUSE_LOOK=0`: off, the mouse is left alone and not captured).
/// The title turns its camera with a pad's right stick and with nothing
/// else, so the mouse has to become one.
///
/// A stick is a speed and a mouse a distance. What the mouse has moved is
/// owed to the camera, and the stick is pushed to pay it within
/// [`LOOK_PAY`]: a slow hand holds the stick as far as its speed is of
/// `speed` pixels a second, and what a fast hand asks beyond the whole stick
/// is kept (up to `bank` seconds of the whole stick) and turned after it,
/// not lost. Any motion starts past the title's dead zone. The left button
/// is the right trigger, the right button the left one, the middle button a
/// press of the right stick. The mouse wheel is nothing: Neo gives it work
/// only through its title hooks (the weapon wheel), which we leave out.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Look {
    /// Counts a second that push the stick all the way
    /// (`VICTORY_MOUSE_LOOK_SPEED`, 2400).
    speed: f32,
    /// Where the stick stands as soon as the mouse moves, 0 to 1
    /// (`VICTORY_MOUSE_LOOK_DEADZONE`, in percent, 20).
    dead_zone: f32,
    /// The stick's way past the dead zone is the speed's share to this
    /// power (`VICTORY_MOUSE_LOOK_CURVE`, in percent; 100: in proportion).
    curve: f32,
    /// Up and down against left and right (`VICTORY_MOUSE_LOOK_VERTICAL`,
    /// in percent, 100; negative: the other way up).
    vertical: f32,
    /// How much of a fast hand's motion is kept to be turned after it, in
    /// seconds of the whole stick (`VICTORY_MOUSE_LOOK_BANK`, in
    /// milliseconds, 350; 0: none, the stick follows the mouse's speed
    /// alone).
    bank: f32,
}

/// The seconds within which the stick pays what the mouse has moved: a
/// frame and a half of the title at 30 a second, so each of its frames reads
/// what the mouse did during the one before, and the stick does not flicker
/// between the mouse's steps.
const LOOK_PAY: f32 = 0.05;

impl Look {
    const DEFAULT: Look = Look {
        speed: 2400.0,
        dead_zone: 0.2,
        curve: 1.0,
        vertical: 1.0,
        bank: 0.35,
    };

    /// What `get` (the environment) asks for; `None`: no mouse look.
    fn from(get: impl Fn(&str) -> Option<String>) -> Option<Look> {
        if get("VICTORY_MOUSE_LOOK").is_some_and(|v| v.trim() == "0") {
            return None;
        }
        let number = |name: &str| {
            get(name)
                .and_then(|v| v.trim().parse::<f32>().ok())
                .filter(|v| v.is_finite())
        };
        let d = Look::DEFAULT;
        Some(Look {
            speed: number("VICTORY_MOUSE_LOOK_SPEED").map_or(d.speed, |v| v.clamp(100.0, 100_000.0)),
            dead_zone: number("VICTORY_MOUSE_LOOK_DEADZONE")
                .map_or(d.dead_zone, |v| (v / 100.0).clamp(0.0, 0.9)),
            curve: number("VICTORY_MOUSE_LOOK_CURVE").map_or(d.curve, |v| (v / 100.0).clamp(0.2, 4.0)),
            vertical: number("VICTORY_MOUSE_LOOK_VERTICAL")
                .map_or(d.vertical, |v| (v / 100.0).clamp(-4.0, 4.0)),
            bank: number("VICTORY_MOUSE_LOOK_BANK").map_or(d.bank, |v| (v / 1000.0).clamp(0.0, 3.0)),
        })
    }

    /// The stick for `share` (0 to 1) of the whole speed towards the unit
    /// vector (`x`, `y`), up positive.
    fn stick(&self, share: f32, x: f32, y: f32) -> (f32, f32) {
        let reach =
            self.dead_zone + (1.0 - self.dead_zone) * share.clamp(0.0, 1.0).powf(self.curve);
        (x * reach, y * reach)
    }
}

/// The start's [`Look`], read once.
fn look() -> Option<Look> {
    static LOOK: LazyLock<Option<Look>> = LazyLock::new(|| {
        let look = Look::from(|name| std::env::var(name).ok());
        if let Some(l) = look {
            tracing::info!(
                speed = l.speed,
                dead_zone = l.dead_zone,
                curve = l.curve,
                vertical = l.vertical,
                bank = l.bank,
                "the captured mouse is the stand-in pad's right stick and triggers (VICTORY_MOUSE_LOOK=0: off)"
            );
        }
        look
    });
    *LOOK
}

/// What the camera still owes the mouse.
#[derive(Default)]
struct MouseLook {
    /// Time and position of the sample before.
    last: Option<(u64, i64, i64)>,
    /// Counts the mouse has moved that the stick has not turned yet, up
    /// positive.
    owed: (f32, f32),
}

impl MouseLook {
    /// What the mouse adds to the stand-in pad at `now` (microseconds).
    fn pad(&mut self, look: &Look, mouse: Option<&MouseState>, now: u64) -> PadState {
        let Some(mouse) = mouse else {
            *self = MouseLook::default();
            return PadState::default();
        };
        // Since the sample before: the stick is taken to stand as long again
        // (a long gap is not one long push).
        let (seconds, dx, dy) = match self.last {
            Some((t, x, y)) => (
                (now.saturating_sub(t) as f32 / 1e6).clamp(0.002, 0.032),
                (mouse.position_x - x) as f32,
                (mouse.position_y - y) as f32,
            ),
            None => (POLL.as_secs_f32(), 0.0, 0.0),
        };
        self.last = Some((now, mouse.position_x, mouse.position_y));
        let (mut x, mut y) = (self.owed.0 + dx, self.owed.1 - dy * look.vertical);
        let mut owed = x.hypot(y);
        // No more is kept than the whole stick turns in `bank` seconds.
        let most = look.speed * look.bank.max(LOOK_PAY);
        if owed > most {
            (x, y) = (x * most / owed, y * most / owed);
            owed = most;
        }
        let (right_x, right_y) = if owed < 0.05 {
            self.owed = (0.0, 0.0);
            (0.0, 0.0)
        } else {
            let share = (owed / (LOOK_PAY * look.speed)).min(1.0);
            let left = 1.0 - (share * look.speed * seconds).min(owed) / owed;
            self.owed = (x * left, y * left);
            look.stick(share, x / owed, y / owed)
        };
        let held = |bit: u32| if mouse.buttons & bit != 0 { 1.0 } else { 0.0 };
        PadState {
            buttons: if mouse.buttons & 0x4 != 0 { RIGHT_STICK } else { 0 },
            left_trigger: held(0x2),
            right_trigger: held(0x1),
            right_x,
            right_y,
            ..PadState::default()
        }
    }
}

#[repr(C)]
struct Table<const N: usize>([*const (); N]);
// SAFETY: function addresses only.
unsafe impl<const N: usize> Sync for Table<N> {}

/// The input object; one per hub.
#[repr(C)]
pub struct Object {
    vtable: &'static Table<22>,
    hub: *const Hub,
}

#[repr(C)]
pub struct Device {
    vtable: &'static Table<21>,
    hub: *const Hub,
    index: usize,
    info: DeviceInfo,
}

/// What a device says about itself. The title reads `id` (+0x20); the rest
/// follows the public layout and is zero where we have nothing to say.
#[repr(C)]
#[derive(Default)]
#[allow(dead_code)] // read by title code
struct DeviceInfo {
    size: u32,
    vendor: u16,
    product: u16,
    revision: u16,
    interface: u8,
    collection: u8,
    usage: [u16; 2],
    versions: [u16; 8],
    id: [u8; 32],
    root_id: [u8; 32],
    family: i32,
    capabilities: u32,
    supported_input: u32,
    rumble_motors: u32,
    /// Counts and optional detail pointers.
    rest: [u64; 26],
}

const _: () = assert!(std::mem::offset_of!(DeviceInfo, id) == 0x20);

fn kind(index: usize) -> u32 {
    if index == KEYBOARD {
        KEYBOARD_KIND
    } else {
        GAMEPAD_KIND
    }
}

impl Device {
    fn new(index: usize) -> Device {
        let mut id = [0; 32];
        id[..7].copy_from_slice(b"victory");
        id[31] = index as u8 + 1;
        let info = DeviceInfo {
            size: size_of::<DeviceInfo>() as u32,
            id,
            root_id: id,
            supported_input: kind(index),
            // Low and high frequency.
            rumble_motors: if index < PADS { 0x3 } else { 0 },
            ..Default::default()
        };
        Device {
            vtable: &DEVICE,
            hub: std::ptr::null(),
            index,
            info,
        }
    }

    fn hub(&self) -> &'static Hub {
        // SAFETY: set by `Hub::new`; hubs are never freed.
        unsafe { &*self.hub }
    }
}

#[derive(PartialEq)]
enum Value {
    Pad(PadState),
    Keys(Vec<KeyState>),
}

#[repr(C)]
pub struct Reading {
    vtable: &'static Table<25>,
    refs: AtomicU32,
    device: *const Device,
    sequence: u64,
    timestamp: u64,
    value: Value,
}

impl Reading {
    fn kind(&self) -> u32 {
        match self.value {
            Value::Pad(_) => GAMEPAD_KIND,
            Value::Keys(_) => KEYBOARD_KIND,
        }
    }
}

/// A counted reference to a reading.
struct Ref(NonNull<Reading>);

impl Ref {
    fn new(reading: Reading) -> Ref {
        Ref(NonNull::from(Box::leak(Box::new(reading))))
    }

    /// Another reference, for the title.
    fn share(&self) -> *const Reading {
        reading_add_ref(self.0.as_ptr());
        self.0.as_ptr()
    }
}

impl Deref for Ref {
    type Target = Reading;
    fn deref(&self) -> &Reading {
        // SAFETY: we hold a reference, so it is alive.
        unsafe { self.0.as_ref() }
    }
}

impl Drop for Ref {
    fn drop(&mut self) {
        reading_release(self.0.as_ptr());
    }
}

type DeviceCallback = extern "system" fn(u64, *mut c_void, *const Device, u64, u32, u32);

#[derive(Clone, Copy)]
struct Registration {
    token: u64,
    /// One device's address, or 0 for any.
    device: usize,
    kind: u32,
    status: u32,
    context: usize,
    callback: DeviceCallback,
}

impl Registration {
    fn matches(&self, devices: &[Device; DEVICES], index: usize) -> bool {
        kind(index) & self.kind != 0
            && (self.device == 0 || self.device == &devices[index] as *const Device as usize)
    }

    fn event(&self, device: usize, timestamp: u64, current: u32, previous: u32) -> Event {
        Event {
            registration: *self,
            device,
            timestamp,
            current,
            previous,
        }
    }
}

struct Event {
    registration: Registration,
    device: usize,
    timestamp: u64,
    current: u32,
    previous: u32,
}

#[derive(Default)]
struct Slot {
    connected: bool,
    sequence: u64,
    history: VecDeque<Ref>,
}

struct State {
    slots: [Slot; DEVICES],
    callbacks: Vec<Registration>,
    /// Asynchronous enumerations, delivered by the next poll.
    pending: Vec<Event>,
    /// Device callbacks running now: token and thread.
    running: Vec<(u64, ThreadId)>,
    /// The mouse as the stand-in pad's stick ([`Look`]).
    look: MouseLook,
}

pub struct Hub {
    object: Object,
    devices: [Device; DEVICES],
    /// Apart from the state: XInput can be slow, and the title reads
    /// readings every frame.
    source: Mutex<Box<dyn Source>>,
    state: Mutex<State>,
    /// A device callback returned.
    returned: Condvar,
}

fn lock<T: ?Sized>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

// SAFETY: the back pointers are set before the hub is shared and never
// change; what changes sits behind the mutex or is atomic.
unsafe impl Send for Hub {}
// SAFETY: as above.
unsafe impl Sync for Hub {}

static START: LazyLock<Instant> = LazyLock::new(Instant::now);

/// Microseconds, the clock of every timestamp we hand out.
fn now() -> u64 {
    START.elapsed().as_micros() as u64
}

impl Hub {
    fn new(source: Box<dyn Source>) -> &'static Hub {
        let hub = Box::into_raw(Box::new(Hub {
            object: Object {
                vtable: &INPUT,
                hub: std::ptr::null(),
            },
            devices: std::array::from_fn(Device::new),
            source: Mutex::new(source),
            state: Mutex::new(State {
                slots: Default::default(),
                callbacks: Vec::new(),
                pending: Vec::new(),
                running: Vec::new(),
                look: MouseLook::default(),
            }),
            returned: Condvar::new(),
        }));
        // SAFETY: just allocated and never freed; nothing else sees it yet.
        unsafe {
            (*hub).object.hub = hub;
            for device in &mut (*hub).devices {
                device.hub = hub;
            }
            &*hub
        }
    }

    /// A hub over the host's input, polled from now on.
    fn start(source: Box<dyn Source>) -> &'static Hub {
        let hub = Hub::new(source);
        hub.poll();
        std::thread::spawn(move || {
            loop {
                std::thread::sleep(POLL);
                hub.poll();
            }
        });
        hub
    }

    fn state(&self) -> MutexGuard<'_, State> {
        lock(&self.state)
    }

    /// Reads the host once; device callbacks run on the calling thread.
    fn poll(&self) {
        let (pads, keys, mouse) = {
            let mut source = lock(&self.source);
            let pads: [_; PADS] = std::array::from_fn(|slot| source.pad(slot));
            let stand_in = pads.iter().all(Option::is_none);
            (pads, source.keys(), source.mouse(stand_in))
        };
        let events = self.state().poll(&self.devices, pads, keys, mouse);
        self.deliver(events);
    }

    /// Runs callbacks, never under our lock: they call back into us. One
    /// unregistered since the event was taken does not run, and
    /// `UnregisterCallback` waits for one that runs.
    fn deliver(&self, events: Vec<Event>) {
        let me = std::thread::current().id();
        for e in events {
            let r = e.registration;
            {
                let mut state = self.state();
                if !state.callbacks.iter().any(|c| c.token == r.token) {
                    continue;
                }
                state.running.push((r.token, me));
            }
            (r.callback)(
                r.token,
                r.context as *mut c_void,
                &self.devices[e.device],
                e.timestamp,
                e.current,
                e.previous,
            );
            let mut state = self.state();
            if let Some(i) = state.running.iter().position(|&x| x == (r.token, me)) {
                state.running.swap_remove(i);
            }
            self.returned.notify_all();
        }
    }

    fn index(&self, device: *const Device) -> Option<usize> {
        self.devices.iter().position(|d| std::ptr::eq(d, device))
    }
}

impl State {
    fn poll(
        &mut self,
        devices: &[Device; DEVICES],
        pads: [Option<PadState>; PADS],
        keys: Vec<KeyState>,
        mouse: Option<MouseState>,
    ) -> Vec<Event> {
        let now = now();
        let mut events = std::mem::take(&mut self.pending);
        let any_pad = pads.iter().any(Option::is_some);
        for (slot, pad) in pads.into_iter().enumerate() {
            self.update(devices, slot, pad.map(Value::Pad), now, &mut events);
        }
        // The mouse feeds the stand-in pad only; with a host pad there is
        // none, and the look starts afresh when it is back.
        let looked = match look() {
            Some(l) if !any_pad => self.look.pad(&l, mouse.as_ref(), now),
            _ => self.look.pad(&Look::DEFAULT, None, now),
        };
        let stand_in = (!any_pad).then(|| Value::Pad(merged(fallback(&keys), looked)));
        self.update(devices, FALLBACK, stand_in, now, &mut events);
        self.update(devices, KEYBOARD, Some(Value::Keys(keys)), now, &mut events);
        events
    }

    /// Records a device's state: a reading when it changed, callbacks when
    /// the device came or went.
    fn update(
        &mut self,
        devices: &[Device; DEVICES],
        index: usize,
        value: Option<Value>,
        now: u64,
        events: &mut Vec<Event>,
    ) {
        let slot = &mut self.slots[index];
        let was = slot.connected;
        slot.connected = value.is_some();
        if let Some(value) = value
            && (!was || slot.history.back().is_none_or(|r| r.value != value))
        {
            slot.sequence += 1;
            if slot.history.len() == HISTORY {
                slot.history.pop_front();
            }
            slot.history.push_back(Ref::new(Reading {
                vtable: &READING,
                refs: AtomicU32::new(1),
                device: &devices[index],
                sequence: slot.sequence,
                timestamp: now,
                value,
            }));
        }
        if was != slot.connected {
            tracing::info!(device = index, connected = !was, "input device");
            let (current, previous) = if was {
                (0, STATUS_CONNECTED)
            } else {
                (STATUS_CONNECTED, 0)
            };
            events.extend(
                self.callbacks
                    .iter()
                    .filter(|r| r.matches(devices, index) && r.status & STATUS_CONNECTED != 0)
                    .map(|r| r.event(index, now, current, previous)),
            );
        }
    }
}

#[cfg(windows)]
fn host() -> Box<dyn Source> {
    Box::new(host::Host::default())
}

#[cfg(not(windows))]
fn host() -> Box<dyn Source> {
    struct Nothing;
    impl Source for Nothing {
        fn pad(&mut self, _: usize) -> Option<PadState> {
            None
        }
        fn keys(&mut self) -> Vec<KeyState> {
            Vec::new()
        }
        fn rumble(&mut self, _: usize, _: u16, _: u16) {}
    }
    Box::new(Nothing)
}

static HUB: LazyLock<&'static Hub> = LazyLock::new(|| Hub::start(host()));

type This = *const Object;
type Out = *mut *const c_void;

/// The DLL's only export (ordinal 1): the input object, static and shared.
pub extern "system" fn GameInputCreate(out: *mut This) -> HRESULT {
    tracing::info!("GameInputCreate");
    if out.is_null() {
        return E_INVALIDARG;
    }
    // SAFETY: checked non-null; the title passes room for a pointer.
    unsafe { out.write(&HUB.object) };
    S_OK
}

fn hub(this: This) -> &'static Hub {
    // SAFETY: `this` is a hub's object; hubs are never freed.
    unsafe { &*(*this).hub }
}

/// Clears a COM out pointer and returns `hr`.
fn fail(out: Out, hr: HRESULT) -> HRESULT {
    if !out.is_null() {
        // SAFETY: checked non-null; the title passes room for a pointer.
        unsafe { out.write(std::ptr::null()) };
    }
    hr
}

/// Gives the title a reference to `reading`, or fails as with none.
fn hand(out: Out, reading: Option<&Ref>) -> HRESULT {
    match reading {
        _ if out.is_null() => E_INVALIDARG,
        Some(reading) => {
            // SAFETY: checked non-null; the title passes room for a pointer.
            unsafe { out.write(reading.share().cast()) };
            S_OK
        }
        None => fail(out, READING_NOT_FOUND),
    }
}

extern "system" fn no_interface(_: *const c_void, _iid: *const c_void, out: Out) -> HRESULT {
    tracing::warn!("input QueryInterface not implemented");
    fail(out, E_NOINTERFACE)
}
/// The input object and devices live as long as the process.
extern "system" fn add_ref(_: *const c_void) -> u32 {
    1
}

extern "system" fn timestamp(_: This) -> u64 {
    now()
}

extern "system" fn current_reading(
    this: This,
    kind: u32,
    device: *const Device,
    out: Out,
) -> HRESULT {
    let hub = hub(this);
    let state = hub.state();
    let newest = |i: usize| {
        state.slots[i]
            .history
            .back()
            .filter(|r| r.kind() & kind != 0)
    };
    let found = if device.is_null() {
        (0..DEVICES)
            .filter(|&i| state.slots[i].connected)
            .filter_map(newest)
            .max_by_key(|r| r.timestamp)
    } else {
        match hub.index(device) {
            None => return fail(out, E_INVALIDARG),
            Some(i) if !state.slots[i].connected => return fail(out, DEVICE_DISCONNECTED),
            Some(i) => newest(i),
        }
    };
    tracing::trace!(
        kind = format_args!("{kind:#x}"),
        device = ?hub.index(device),
        sequence = found.map(|r| r.sequence),
        "current reading"
    );
    hand(out, found)
}

/// The reading after (`forward`) or before `reference` on its device.
fn relative(
    this: This,
    reference: *const Reading,
    kind: u32,
    device: *const Device,
    out: Out,
    forward: bool,
) -> HRESULT {
    if reference.is_null() {
        return fail(out, E_INVALIDARG);
    }
    let hub = hub(this);
    // SAFETY: a reading we handed out and the title still holds.
    let reference = unsafe { &*reference };
    // shortcut: with no device given only the reference's device is walked,
    // not every device's readings in time order; the title walks
    // only keyboard readings (one device) and the current pad's previous one.
    let Some(index) = hub.index(reference.device) else {
        return fail(out, E_INVALIDARG);
    };
    if !device.is_null() && !std::ptr::eq(device, reference.device) {
        return fail(out, E_INVALIDARG);
    }
    let state = hub.state();
    let history = &state.slots[index].history;
    if history
        .front()
        .is_none_or(|oldest| reference.sequence < oldest.sequence)
    {
        return fail(out, REFERENCE_TOO_OLD);
    }
    let wanted = |r: &&Ref| r.kind() & kind != 0;
    let found = if forward {
        history
            .iter()
            .filter(|r| r.sequence > reference.sequence)
            .find(wanted)
    } else {
        history
            .iter()
            .rev()
            .filter(|r| r.sequence < reference.sequence)
            .find(wanted)
    };
    hand(out, found)
}
extern "system" fn next_reading(
    this: This,
    reference: *const Reading,
    kind: u32,
    device: *const Device,
    out: Out,
) -> HRESULT {
    relative(this, reference, kind, device, out, true)
}
extern "system" fn previous_reading(
    this: This,
    reference: *const Reading,
    kind: u32,
    device: *const Device,
    out: Out,
) -> HRESULT {
    relative(this, reference, kind, device, out, false)
}
/// The device's reading at `time`, among those still kept.
extern "system" fn temporal_reading(
    this: This,
    time: u64,
    device: *const Device,
    out: Out,
) -> HRESULT {
    let hub = hub(this);
    let Some(index) = hub.index(device) else {
        return fail(out, E_INVALIDARG);
    };
    let state = hub.state();
    let history = &state.slots[index].history;
    hand(out, history.iter().rev().find(|r| r.timestamp <= time))
}

static NEXT_TOKEN: AtomicU64 = AtomicU64::new(1);

fn token(out: *mut u64) -> HRESULT {
    if !out.is_null() {
        // SAFETY: checked non-null.
        unsafe { out.write(NEXT_TOKEN.fetch_add(1, Ordering::Relaxed)) };
    }
    S_OK
}

// shortcut: reading callbacks never run; the title registers none
// (it polls).
extern "system" fn register_reading(
    _: This,
    _device: *const c_void,
    _kind: u32,
    _threshold: f32,
    _context: *mut c_void,
    _callback: *const c_void,
    out: *mut u64,
) -> HRESULT {
    tracing::warn!("input reading callbacks are never called");
    token(out)
}

/// Device callbacks run on our poll thread when a device comes or goes.
/// Enumeration reports the devices already there: blocking on the caller's
/// thread before we return (the title registers holding a lock its callback
/// takes again), asynchronous on the next poll.
extern "system" fn register_device(
    this: This,
    device: *const Device,
    kind: u32,
    status: u32,
    enumeration: u32,
    context: *mut c_void,
    callback: Option<DeviceCallback>,
    out: *mut u64,
) -> HRESULT {
    let Some(callback) = callback else {
        return E_INVALIDARG;
    };
    let hub = hub(this);
    let registration = Registration {
        token: NEXT_TOKEN.fetch_add(1, Ordering::Relaxed),
        device: device as usize,
        kind,
        status,
        context: context as usize,
        callback,
    };
    let mut found = Vec::new();
    {
        let mut state = hub.state();
        if enumeration != 0 && status & STATUS_CONNECTED != 0 {
            let now = now();
            found = (0..DEVICES)
                .filter(|&i| state.slots[i].connected && registration.matches(&hub.devices, i))
                .map(|i| registration.event(i, now, STATUS_CONNECTED, 0))
                .collect();
        }
        tracing::info!(
            kind = format_args!("{kind:#x}"),
            enumeration,
            devices = found.len(),
            "input device callback"
        );
        state.callbacks.push(registration);
        if enumeration == ASYNC_ENUMERATION {
            state.pending.append(&mut found);
        }
    }
    if !out.is_null() {
        // SAFETY: checked non-null.
        unsafe { out.write(registration.token) };
    }
    hub.deliver(found);
    S_OK
}
/// Guide button and keyboard layout callbacks: neither ever changes here.
extern "system" fn register_other(
    _: This,
    _device: *const c_void,
    _context: *mut c_void,
    _callback: *const c_void,
    out: *mut u64,
) -> HRESULT {
    token(out)
}

fn forget(this: This, token: u64) {
    let mut state = hub(this).state();
    state.callbacks.retain(|r| r.token != token);
    state.pending.retain(|e| e.registration.token != token);
}
extern "system" fn stop_callback(this: This, token: u64) {
    forget(this, token);
}
/// Stops the callback, then waits up to `timeout` µs for a call of it that
/// is running; false on time-out, or from inside that callback (it cannot
/// wait for itself), as documented. Either way it is never called again.
extern "system" fn unregister_callback(this: This, token: u64, timeout: u64) -> bool {
    forget(this, token);
    let hub = hub(this);
    let me = std::thread::current().id();
    let deadline = Instant::now().checked_add(Duration::from_micros(timeout));
    let mut state = hub.state();
    loop {
        let running = state.running.iter().filter(|r| r.0 == token);
        if running.clone().any(|r| r.1 == me) {
            return false;
        }
        if running.count() == 0 {
            return true;
        }
        state = match deadline {
            None => hub.returned.wait(state).unwrap_or_else(PoisonError::into_inner),
            Some(deadline) => {
                let Some(left) = deadline.checked_duration_since(Instant::now()) else {
                    return false;
                };
                let waited = hub.returned.wait_timeout(state, left);
                waited.unwrap_or_else(PoisonError::into_inner).0
            }
        };
    }
}

/// Dispatcher and aggregate device: no title of ours asks for them.
extern "system" fn create_dispatcher(_: This, out: Out) -> HRESULT {
    tracing::warn!("input dispatcher not implemented");
    fail(out, E_NOTIMPL)
}
extern "system" fn create_aggregate(_: This, _kind: u32, out: Out) -> HRESULT {
    tracing::warn!("aggregate input device not implemented");
    fail(out, E_NOTIMPL)
}
extern "system" fn find_by_id(this: This, id: *const [u8; 32], out: Out) -> HRESULT {
    if id.is_null() || out.is_null() {
        return fail(out, E_INVALIDARG);
    }
    // SAFETY: checked non-null; the title passes a device id.
    let id = unsafe { &*id };
    match hub(this).devices.iter().find(|d| d.info.id == *id) {
        Some(device) => {
            // SAFETY: checked non-null.
            unsafe { out.write((device as *const Device).cast()) };
            S_OK
        }
        None => fail(out, DEVICE_NOT_FOUND),
    }
}
/// Lookup by object, platform handle or platform string: our devices have
/// none of these.
extern "system" fn find_device(_: This, _value: *const c_void, out: Out) -> HRESULT {
    fail(out, DEVICE_NOT_FOUND)
}
extern "system" fn enable_oem_device(
    _: This,
    _vendor: u16,
    _product: u16,
    _interface: u8,
    _collection: u8,
) -> HRESULT {
    S_OK
}
extern "system" fn set_focus_policy(_: This, _policy: u32) {}

static INPUT: Table<22> = Table([
    no_interface as *const (),        // 0x00
    add_ref as *const (),             // 0x08 AddRef
    add_ref as *const (),             // 0x10 Release
    timestamp as *const (),           // 0x18
    current_reading as *const (),     // 0x20
    next_reading as *const (),        // 0x28
    previous_reading as *const (),    // 0x30
    temporal_reading as *const (),    // 0x38
    register_reading as *const (),    // 0x40
    register_device as *const (),     // 0x48
    register_other as *const (),      // 0x50 guide button
    register_other as *const (),      // 0x58 keyboard layout
    stop_callback as *const (),       // 0x60
    unregister_callback as *const (), // 0x68
    create_dispatcher as *const (),   // 0x70
    create_aggregate as *const (),    // 0x78
    find_by_id as *const (),          // 0x80
    find_device as *const (),         // 0x88 by object
    find_device as *const (),         // 0x90 by platform handle
    find_device as *const (),         // 0x98 by platform string
    enable_oem_device as *const (),   // 0xa0
    set_focus_policy as *const (),    // 0xa8
]);

extern "system" fn device_info(this: *const Device) -> *const DeviceInfo {
    // SAFETY: one of our devices.
    unsafe { &(*this).info }
}
extern "system" fn device_status(this: *const Device) -> u32 {
    // SAFETY: one of our devices.
    let device = unsafe { &*this };
    if device.hub().state().slots[device.index].connected {
        STATUS_CONNECTED
    } else {
        0
    }
}
// shortcut: trigger motors are dropped (XInput has none). The host API that
// drives them without a redistributable is Windows.Gaming.Input (WinRT
// `Gamepad.Vibration`), which needs WinRT bindings this crate lacks outside
// diagnostics builds; the title sends trigger levels in slot 0x50.
extern "system" fn set_rumble(this: *const Device, params: *const [f32; 4]) {
    // SAFETY: one of our devices.
    let device = unsafe { &*this };
    if device.index >= PADS {
        return;
    }
    let [low, high, ..] = if params.is_null() {
        [0.0; 4]
    } else {
        // SAFETY: checked non-null; four motor levels.
        unsafe { *params }
    };
    let speed = |level: f32| (level.clamp(0.0, 1.0) * f32::from(u16::MAX)) as u16;
    lock(&device.hub().source).rumble(device.index, speed(low), speed(high));
}
extern "system" fn unsupported<const SLOT: usize>(_: *const c_void) -> HRESULT {
    tracing::warn!(
        slot = format_args!("{SLOT:#x}"),
        "input device method not implemented"
    );
    E_NOTIMPL
}

static DEVICE: Table<21> = Table([
    no_interface as *const (),        // 0x00
    add_ref as *const (),             // 0x08 AddRef
    add_ref as *const (),             // 0x10 Release
    device_info as *const (),         // 0x18
    device_status as *const (),       // 0x20
    unsupported::<0x28> as *const (), // battery
    unsupported::<0x30> as *const (), // force feedback
    unsupported::<0x38> as *const (), //
    unsupported::<0x40> as *const (), //
    unsupported::<0x48> as *const (), // haptics
    set_rumble as *const (),          // 0x50
    unsupported::<0x58> as *const (), // input synchronization
    unsupported::<0x60> as *const (), //
    unsupported::<0x68> as *const (), // power off
    unsupported::<0x70> as *const (), // raw device access
    unsupported::<0x78> as *const (), //
    unsupported::<0x80> as *const (), //
    unsupported::<0x88> as *const (), //
    unsupported::<0x90> as *const (), //
    unsupported::<0x98> as *const (), //
    unsupported::<0xa0> as *const (), //
]);

fn reading<'a>(this: *const Reading) -> &'a Reading {
    // SAFETY: a reading we handed out and the title still holds.
    unsafe { &*this }
}
extern "system" fn reading_add_ref(this: *const Reading) -> u32 {
    reading(this).refs.fetch_add(1, Ordering::Relaxed) + 1
}
extern "system" fn reading_release(this: *const Reading) -> u32 {
    let left = reading(this).refs.fetch_sub(1, Ordering::AcqRel) - 1;
    if left == 0 {
        // SAFETY: the last reference is gone; `Ref::new` boxed it.
        drop(unsafe { Box::from_raw(this.cast_mut()) });
    }
    left
}
extern "system" fn input_kind(this: *const Reading) -> u32 {
    reading(this).kind()
}
extern "system" fn sequence_number(this: *const Reading, kind: u32) -> u64 {
    let reading = reading(this);
    if reading.kind() & kind != 0 {
        reading.sequence
    } else {
        0
    }
}
extern "system" fn reading_timestamp(this: *const Reading) -> u64 {
    reading(this).timestamp
}
extern "system" fn reading_device(this: *const Reading, out: *mut *const Device) {
    if !out.is_null() {
        // SAFETY: checked non-null; devices need no reference.
        unsafe { out.write(reading(this).device) };
    }
}
extern "system" fn key_count(this: *const Reading) -> u32 {
    match &reading(this).value {
        Value::Keys(keys) => keys.len() as u32,
        Value::Pad(_) => 0,
    }
}
extern "system" fn key_state(this: *const Reading, count: u32, out: *mut KeyState) -> u32 {
    let Value::Keys(keys) = &reading(this).value else {
        return 0;
    };
    if out.is_null() {
        return 0;
    }
    let n = keys.len().min(count as usize);
    // SAFETY: the title passes room for `count` keys.
    unsafe { std::ptr::copy_nonoverlapping(keys.as_ptr(), out, n) };
    n as u32
}
extern "system" fn gamepad_state(this: *const Reading, out: *mut PadState) -> bool {
    match &reading(this).value {
        Value::Pad(state) if !out.is_null() => {
            // SAFETY: checked non-null.
            unsafe { out.write(*state) };
            true
        }
        _ => false,
    }
}
/// Kinds our devices do not have: no count, no state.
extern "system" fn nothing(_: *const c_void) -> usize {
    0
}

static READING: Table<25> = Table([
    no_interface as *const (),      // 0x00
    reading_add_ref as *const (),   // 0x08
    reading_release as *const (),   // 0x10
    input_kind as *const (),        // 0x18
    sequence_number as *const (),   // 0x20
    reading_timestamp as *const (), // 0x28
    reading_device as *const (),    // 0x30
    nothing as *const (),           // 0x38 raw report
    nothing as *const (),           // 0x40 controller axes, buttons, switches
    nothing as *const (),           // 0x48
    nothing as *const (),           // 0x50
    nothing as *const (),           // 0x58
    nothing as *const (),           // 0x60
    nothing as *const (),           // 0x68
    key_count as *const (),         // 0x70
    key_state as *const (),         // 0x78
    nothing as *const (),           // 0x80 mouse
    nothing as *const (),           // 0x88 touch
    nothing as *const (),           // 0x90
    nothing as *const (),           // 0x98 motion
    nothing as *const (),           // 0xa0 arcade stick
    nothing as *const (),           // 0xa8 flight stick
    gamepad_state as *const (),     // 0xb0
    nothing as *const (),           // 0xb8 racing wheel
    nothing as *const (),           // 0xc0 UI navigation
]);

pub(crate) fn module() -> HleModule {
    // The window on screen is the host's (`victory_gpu::window_hook`), not the title's: the mouse capture
    // and F5 hear it from there too.
    #[cfg(windows)]
    victory_gpu::window_hook::set(
        |hwnd| on_host_window(hwnd as _),
        |hwnd, message, wparam, lparam| window_message(hwnd as _, message, wparam, lparam),
    );
    HleModule {
        name: "gameinput",
        dlls: &["gameinput.dll"],
        // Titles import it by ordinal only.
        exports: vec![HleExport {
            name: "#1",
            address: GameInputCreate as *const () as usize,
        }],
    }
}

#[cfg(windows)]
pub(crate) use capture::{on_host_window, on_window_created, window_message};

/// The mouse captured for [`Look`]: while no host pad is connected and the
/// title's window is in front, the cursor is hidden and held inside the
/// window, and the mouse's raw motion (counts from the device, without the
/// pointer's acceleration or the screen's edge) goes to the stand-in pad.
/// On by default; `VICTORY_MOUSE_CAPTURE=0` (or `VICTORY_MOUSE_LOOK=0`)
/// leaves the mouse alone. F5 lets go of it and takes it again, a click in
/// the window takes it again too (that click presses nothing), and it is let
/// go whenever the window loses focus, is minimised, closed or destroyed.
///
/// The title's window comes from our `CreateWindowExW` (`lifecycle`), whose
/// window procedure hands us its messages first ([`window_message`]). Raw
/// input, the click and the hot key are handled on the window's thread; the
/// poll thread decides each poll whether the mouse is held (`sample`).
/// From KyleS98/VIctory-Neo's native-mouse capture, without its title hooks
/// (no pause or menu detection: F5 is the way out in a menu that wants the
/// pointer).
#[cfg(windows)]
mod capture {
    use std::sync::LazyLock;
    use std::sync::atomic::{AtomicBool, AtomicI32, AtomicUsize, Ordering};

    use windows_sys::Win32::Foundation::{HWND, LPARAM, LRESULT, POINT, RECT, WPARAM};
    use windows_sys::Win32::Graphics::Gdi::ClientToScreen;
    use windows_sys::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState;
    use windows_sys::Win32::UI::Input::{
        GetRawInputData, HRAWINPUT, MOUSE_MOVE_ABSOLUTE, RAWINPUT, RAWINPUTDEVICE,
        RAWINPUTHEADER, RID_INPUT, RIM_TYPEMOUSE, RegisterRawInputDevices,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging as wm;

    /// The window the mouse is captured for: the top-level title window
    /// created or activated last.
    static WINDOW: AtomicUsize = AtomicUsize::new(0);
    /// The window raw mouse input is registered for.
    static REGISTERED: AtomicUsize = AtomicUsize::new(0);
    static CAPTURED: AtomicBool = AtomicBool::new(false);
    /// The player's choice (F5): take the mouse when we may.
    static WANTED: AtomicBool = AtomicBool::new(true);
    /// The last poll had the stand-in pad (no host pad connected).
    static STAND_IN: AtomicBool = AtomicBool::new(false);
    /// The left button that took the mouse back is held: no trigger until
    /// it is let go.
    static SWALLOW_LEFT: AtomicBool = AtomicBool::new(false);
    /// Raw motion since the last poll.
    static RAW_DX: AtomicI32 = AtomicI32::new(0);
    static RAW_DY: AtomicI32 = AtomicI32::new(0);

    const VK_LBUTTON: i32 = 0x01;
    const VK_F5: usize = 0x74;

    /// Capture is asked for (`VICTORY_MOUSE_CAPTURE`, on unless `0`) and
    /// there is a mouse look to feed.
    fn enabled() -> bool {
        static ON: LazyLock<bool> = LazyLock::new(|| {
            super::look().is_some()
                && std::env::var_os("VICTORY_MOUSE_CAPTURE").is_none_or(|v| v != "0")
        });
        *ON
    }

    fn captured() -> bool {
        CAPTURED.load(Ordering::SeqCst)
    }

    /// A top-level title window was created (on its thread).
    pub(crate) fn on_window_created(hwnd: HWND) {
        if !enabled() || hwnd.is_null() || HOST_WINDOW.load(Ordering::SeqCst) {
            return;
        }
        WINDOW.store(hwnd as usize, Ordering::SeqCst);
        register(hwnd);
    }

    /// Whether the window on screen is the host's (`victory_gpu::window_hook`): the
    /// title's own window, hidden, then never takes its place.
    static HOST_WINDOW: AtomicBool = AtomicBool::new(false);

    /// The host's window, the one on screen, was made (on its own thread).
    pub(crate) fn on_host_window(hwnd: HWND) {
        if !enabled() || hwnd.is_null() {
            return;
        }
        HOST_WINDOW.store(true, Ordering::SeqCst);
        WINDOW.store(hwnd as usize, Ordering::SeqCst);
        register(hwnd);
        tracing::info!("the mouse capture follows the host's window (the one on screen)");
    }

    /// Asks for the mouse's raw input on `hwnd` (`WM_INPUT`), legacy mouse
    /// messages kept. On the window's thread.
    fn register(hwnd: HWND) {
        if REGISTERED.swap(hwnd as usize, Ordering::SeqCst) == hwnd as usize {
            return;
        }
        let device = RAWINPUTDEVICE {
            usUsagePage: 0x01, // generic desktop
            usUsage: 0x02,     // mouse
            dwFlags: 0,
            hwndTarget: hwnd,
        };
        // SAFETY: one valid entry naming a window of this thread.
        let ok = unsafe { RegisterRawInputDevices(&device, 1, size_of::<RAWINPUTDEVICE>() as u32) };
        if ok == 0 {
            REGISTERED.store(0, Ordering::SeqCst);
            tracing::warn!(error = %std::io::Error::last_os_error(), "raw mouse input not registered; the mouse will not look");
        } else {
            tracing::info!("raw mouse input registered on the title's window");
        }
    }

    /// Holds the cursor inside `hwnd`'s client area (a pixel in from its
    /// edges), unless it is held there already.
    fn clip(hwnd: HWND) {
        if hwnd.is_null() {
            return;
        }
        let mut area = RECT::default();
        // SAFETY: a live window of ours and an output of the right type.
        if unsafe { wm::GetClientRect(hwnd, &mut area) } == 0 {
            return;
        }
        let mut top_left = POINT { x: area.left, y: area.top };
        let mut bottom_right = POINT { x: area.right, y: area.bottom };
        // SAFETY: as above.
        unsafe {
            if ClientToScreen(hwnd, &mut top_left) == 0
                || ClientToScreen(hwnd, &mut bottom_right) == 0
            {
                return;
            }
        }
        if bottom_right.x - top_left.x > 4 && bottom_right.y - top_left.y > 4 {
            top_left.x += 1;
            top_left.y += 1;
            bottom_right.x -= 1;
            bottom_right.y -= 1;
        }
        let wanted = RECT {
            left: top_left.x,
            top: top_left.y,
            right: bottom_right.x,
            bottom: bottom_right.y,
        };
        let mut now = RECT::default();
        // SAFETY: plain queries and a valid screen rectangle.
        unsafe {
            let same = wm::GetClipCursor(&mut now) != 0
                && (now.left, now.top, now.right, now.bottom)
                    == (wanted.left, wanted.top, wanted.right, wanted.bottom);
            if !same {
                wm::ClipCursor(&wanted);
            }
        }
    }

    /// Has the window ask again which cursor to show (none while captured).
    fn show_cursor(hwnd: HWND) {
        if hwnd.is_null() {
            return;
        }
        // SAFETY: a message to a window of ours, as the system sends it.
        unsafe {
            wm::PostMessageW(
                hwnd,
                wm::WM_SETCURSOR,
                hwnd as usize,
                (wm::HTCLIENT as isize) | ((wm::WM_MOUSEMOVE as isize) << 16),
            );
        }
    }

    /// Takes the mouse (`capture`) or lets it go; `swallow_left`: the left
    /// button held now is no trigger.
    fn set(hwnd: HWND, capture: bool, swallow_left: bool) {
        let hwnd = if hwnd.is_null() {
            WINDOW.load(Ordering::SeqCst) as HWND
        } else {
            hwnd
        };
        if CAPTURED.swap(capture, Ordering::SeqCst) == capture {
            if capture {
                // The window moved or the system let go of the clip.
                clip(hwnd);
            }
            return;
        }
        RAW_DX.store(0, Ordering::SeqCst);
        RAW_DY.store(0, Ordering::SeqCst);
        if capture {
            // SAFETY: plain query.
            let left_down = unsafe { GetAsyncKeyState(VK_LBUTTON) } < 0;
            SWALLOW_LEFT.store(swallow_left || left_down, Ordering::SeqCst);
            clip(hwnd);
            tracing::info!("mouse captured for the camera (F5 lets it go)");
        } else {
            SWALLOW_LEFT.store(false, Ordering::SeqCst);
            // SAFETY: lets the cursor go anywhere again.
            unsafe { wm::ClipCursor(std::ptr::null()) };
            tracing::info!("mouse let go");
        }
        show_cursor(hwnd);
    }

    /// For the poll thread: takes or lets go of the mouse as things stand
    /// (`stand_in`: no host pad is connected), and the raw motion since the
    /// last call while it is held.
    pub(super) fn sample(stand_in: bool) -> Option<(i64, i64)> {
        if !enabled() {
            return None;
        }
        STAND_IN.store(stand_in, Ordering::SeqCst);
        let window = WINDOW.load(Ordering::SeqCst) as HWND;
        // SAFETY: plain queries; a stale handle just fails them.
        let front = !window.is_null()
            && unsafe { wm::GetForegroundWindow() == window && wm::IsIconic(window) == 0 };
        let want = stand_in && front && WANTED.load(Ordering::SeqCst);
        set(window, want, false);
        if !want {
            return None;
        }
        Some((
            i64::from(RAW_DX.swap(0, Ordering::SeqCst)),
            i64::from(RAW_DY.swap(0, Ordering::SeqCst)),
        ))
    }

    /// The buttons held: 0x1 left, 0x2 right, 0x4 middle.
    pub(super) fn buttons() -> u32 {
        // SAFETY: plain queries.
        let down = |vk: i32| unsafe { GetAsyncKeyState(vk) } < 0;
        let left = down(VK_LBUTTON);
        if !left {
            SWALLOW_LEFT.store(false, Ordering::SeqCst);
        }
        let left = left && !SWALLOW_LEFT.load(Ordering::SeqCst);
        u32::from(left) | (u32::from(down(0x02)) << 1) | (u32::from(down(0x04)) << 2)
    }

    /// A message to a title window, before the title sees it; `Some`: it is
    /// handled, and the title does not see it.
    pub(crate) fn window_message(
        hwnd: HWND,
        message: u32,
        wparam: WPARAM,
        lparam: LPARAM,
    ) -> Option<LRESULT> {
        if !enabled() {
            return None;
        }
        let ours = WINDOW.load(Ordering::SeqCst) == hwnd as usize;
        match message {
            // Left for the title too: it may read raw input of its own, and
            // the default procedure cleans up after it.
            wm::WM_INPUT if captured() => {
                raw_input(hwnd, lparam);
                None
            }
            wm::WM_SETCURSOR if captured() && ours && (lparam & 0xFFFF) == wm::HTCLIENT as isize => {
                // SAFETY: no cursor over the window while it holds the mouse.
                unsafe { wm::SetCursor(std::ptr::null_mut()) };
                Some(1)
            }
            // A press, not the key's repeat.
            wm::WM_KEYDOWN
                if wparam == VK_F5 && (lparam & (1 << 30)) == 0 && STAND_IN.load(Ordering::SeqCst) =>
            {
                let wanted = !WANTED.fetch_xor(true, Ordering::SeqCst);
                if !wanted {
                    set(hwnd, false, false);
                }
                tracing::info!(capture = wanted, "F5: mouse capture");
                Some(0)
            }
            wm::WM_LBUTTONDOWN if ours && !captured() && STAND_IN.load(Ordering::SeqCst) => {
                WANTED.store(true, Ordering::SeqCst);
                set(hwnd, true, true);
                Some(0)
            }
            wm::WM_ACTIVATE => {
                // SAFETY: plain query.
                let top_level = unsafe { wm::GetParent(hwnd).is_null() };
                if wparam & 0xFFFF != wm::WA_INACTIVE as usize && top_level && (ours || !HOST_WINDOW.load(Ordering::SeqCst)) {
                    WINDOW.store(hwnd as usize, Ordering::SeqCst);
                    register(hwnd);
                } else if ours {
                    set(hwnd, false, false);
                }
                None
            }
            wm::WM_KILLFOCUS | wm::WM_NCDESTROY if ours => {
                set(hwnd, false, false);
                if message == wm::WM_NCDESTROY {
                    WINDOW.store(0, Ordering::SeqCst);
                    let _ = REGISTERED.compare_exchange(hwnd as usize, 0, Ordering::SeqCst, Ordering::SeqCst);
                }
                None
            }
            wm::WM_ACTIVATEAPP if wparam == 0 => {
                set(std::ptr::null_mut(), false, false);
                None
            }
            wm::WM_SYSCOMMAND if wparam & 0xFFF0 == wm::SC_CLOSE as usize => {
                set(hwnd, false, false);
                None
            }
            wm::WM_SIZE | wm::WM_MOVE if ours && captured() => {
                clip(hwnd);
                None
            }
            _ => None,
        }
    }

    /// Adds one `WM_INPUT`'s mouse motion to what the next poll takes.
    fn raw_input(hwnd: HWND, lparam: LPARAM) {
        let mut buffer = [0u64; 8];
        let mut size = size_of_val(&buffer) as u32;
        // SAFETY: an 8-byte aligned buffer of 64 bytes, room for a mouse's
        // `RAWINPUT` (48 bytes on x64).
        let read = unsafe {
            GetRawInputData(
                lparam as HRAWINPUT,
                RID_INPUT,
                buffer.as_mut_ptr().cast(),
                &mut size,
                size_of::<RAWINPUTHEADER>() as u32,
            )
        };
        if read == u32::MAX || (read as usize) < size_of::<RAWINPUTHEADER>() {
            return;
        }
        // SAFETY: aligned, and holds at least the header.
        let raw = unsafe { &*(buffer.as_ptr() as *const RAWINPUT) };
        if raw.header.dwType != RIM_TYPEMOUSE {
            return;
        }
        // SAFETY: a mouse's input, as the header says.
        let mouse = unsafe { &raw.data.mouse };
        if (mouse.usFlags & MOUSE_MOVE_ABSOLUTE) == 0 {
            RAW_DX.fetch_add(mouse.lLastX, Ordering::SeqCst);
            RAW_DY.fetch_add(mouse.lLastY, Ordering::SeqCst);
            return;
        }
        // An absolute pointer (a remote desktop, a tablet): its way from the
        // window's middle, and back to the middle.
        let mut area = RECT::default();
        let mut cursor = POINT::default();
        // SAFETY: plain queries on a window of ours, then a cursor move.
        unsafe {
            if wm::GetClientRect(hwnd, &mut area) == 0 || wm::GetCursorPos(&mut cursor) == 0 {
                return;
            }
            let mut middle = POINT {
                x: (area.right - area.left) / 2,
                y: (area.bottom - area.top) / 2,
            };
            if ClientToScreen(hwnd, &mut middle) != 0 {
                RAW_DX.fetch_add(cursor.x - middle.x, Ordering::SeqCst);
                RAW_DY.fetch_add(cursor.y - middle.y, Ordering::SeqCst);
                wm::SetCursorPos(middle.x, middle.y);
            }
        }
    }
}

/// Host input: XInput pads, PlayStation pads over HID in the slots XInput
/// leaves empty, the keyboard while our process has focus.
#[cfg(windows)]
mod host {
    use std::time::{Duration, Instant};

    use windows_sys::Win32::System::Threading::GetCurrentProcessId;
    use windows_sys::Win32::UI::Input::KeyboardAndMouse::{
        GetAsyncKeyState, MAPVK_VK_TO_VSC_EX, MapVirtualKeyW,
    };
    use windows_sys::Win32::UI::Input::XboxController::{
        XINPUT_GAMEPAD, XINPUT_GAMEPAD_A, XINPUT_GAMEPAD_B, XINPUT_GAMEPAD_BACK,
        XINPUT_GAMEPAD_DPAD_DOWN, XINPUT_GAMEPAD_DPAD_LEFT, XINPUT_GAMEPAD_DPAD_RIGHT,
        XINPUT_GAMEPAD_DPAD_UP, XINPUT_GAMEPAD_LEFT_SHOULDER, XINPUT_GAMEPAD_LEFT_THUMB,
        XINPUT_GAMEPAD_RIGHT_SHOULDER, XINPUT_GAMEPAD_RIGHT_THUMB, XINPUT_GAMEPAD_START,
        XINPUT_GAMEPAD_X, XINPUT_GAMEPAD_Y, XINPUT_STATE, XINPUT_VIBRATION, XInputGetState,
        XInputSetState,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        GetForegroundWindow, GetWindowThreadProcessId,
    };

    use super::*;

    /// Asking XInput about an empty slot is slow; look again this often.
    const EMPTY_SLOT_RECHECK: Duration = Duration::from_secs(1);

    const BUTTONS: [(u16, u32); 14] = [
        (XINPUT_GAMEPAD_START, MENU),
        (XINPUT_GAMEPAD_BACK, VIEW),
        (XINPUT_GAMEPAD_A, A),
        (XINPUT_GAMEPAD_B, B),
        (XINPUT_GAMEPAD_X, X),
        (XINPUT_GAMEPAD_Y, Y),
        (XINPUT_GAMEPAD_DPAD_UP, UP),
        (XINPUT_GAMEPAD_DPAD_DOWN, DOWN),
        (XINPUT_GAMEPAD_DPAD_LEFT, LEFT),
        (XINPUT_GAMEPAD_DPAD_RIGHT, RIGHT),
        (XINPUT_GAMEPAD_LEFT_SHOULDER, LEFT_SHOULDER),
        (XINPUT_GAMEPAD_RIGHT_SHOULDER, RIGHT_SHOULDER),
        (XINPUT_GAMEPAD_LEFT_THUMB, LEFT_STICK),
        (XINPUT_GAMEPAD_RIGHT_THUMB, RIGHT_STICK),
    ];

    /// Raw values, no dead zone: titles apply their own.
    pub(super) fn convert(pad: &XINPUT_GAMEPAD) -> PadState {
        let stick = |v: i16| (f32::from(v) / 32767.0).max(-1.0);
        PadState {
            buttons: BUTTONS
                .iter()
                .filter(|(host, _)| pad.wButtons & host != 0)
                .fold(0, |all, (_, bit)| all | bit),
            left_trigger: f32::from(pad.bLeftTrigger) / 255.0,
            right_trigger: f32::from(pad.bRightTrigger) / 255.0,
            left_x: stick(pad.sThumbLX),
            left_y: stick(pad.sThumbLY),
            right_x: stick(pad.sThumbRX),
            right_y: stick(pad.sThumbRY),
        }
    }

    #[derive(Default)]
    pub(super) struct Host {
        empty_until: [Option<Instant>; PADS],
        /// Whether the last look at the keys had focus: the first one after
        /// focus comes back takes no key pressed while it was away.
        focused: bool,
        /// The captured mouse's sum of motion and buttons (`capture`).
        mouse: MouseState,
        /// This poll's pads (XInput's, then HID's in the slots it left
        /// empty) and the HID connection owning each slot.
        pads: [Option<PadState>; PADS],
        hid_slots: [Option<u64>; PADS],
    }

    impl Host {
        /// The XInput pad in host slot `slot`, `None` when the slot is empty.
        fn xinput(&mut self, slot: usize) -> Option<PadState> {
            if self.empty_until[slot].is_some_and(|until| Instant::now() < until) {
                return None;
            }
            let mut state = XINPUT_STATE::default();
            // SAFETY: room for the state.
            if unsafe { XInputGetState(slot as u32, &mut state) } != 0 {
                self.empty_until[slot] = Some(Instant::now() + EMPTY_SLOT_RECHECK);
                return None;
            }
            self.empty_until[slot] = None;
            Some(convert(&state.Gamepad))
        }
    }

    impl Source for Host {
        fn mouse(&mut self, stand_in: bool) -> Option<MouseState> {
            let (dx, dy) = super::capture::sample(stand_in)?;
            self.mouse.position_x += dx;
            self.mouse.position_y += dy;
            self.mouse.buttons = super::capture::buttons();
            Some(self.mouse)
        }

        fn pad(&mut self, slot: usize) -> Option<PadState> {
            // XInput first; HID PlayStation pads (PS4 and PS5) take the
            // slots XInput leaves free (`VICTORY_DUALSENSE`: 0 off, 1 beside
            // XInput's pads, anything else only while XInput lists none: a
            // remapper such as Steam Input or DS4Windows presents the same
            // pad twice). The poll asks for slot 0 first, so all four are
            // read then.
            if slot == 0 {
                let xinput = std::array::from_fn(|slot| self.xinput(slot));
                self.pads = super::playstation::slots(
                    super::playstation::mode(),
                    xinput,
                    &mut self.hid_slots,
                    super::playstation::pads,
                );
            }
            let mut pad = self.pads[slot]?;
            // The scripted keys (`VICTORY_KEYS`) also press the first
            // pad's buttons, by the stand-in pad's table: with a real pad
            // connected the stand-in is not there, and a title that listens
            // to the pad (the title's start screen) saw nothing.
            if slot == 0 {
                for vk in scripted() {
                    if let Some(&(_, button)) = super::FALLBACK_BUTTONS.iter().find(|(key, _)| *key == vk) {
                        pad.buttons |= button;
                    }
                }
            }
            Some(pad)
        }

        fn keys(&mut self) -> Vec<KeyState> {
            let mut down = scripted();
            let focused = focused();
            // A press from before the window had focus is not the title's: the first look
            // after focus returns reads the low bits only to clear them.
            let fresh = focused && !std::mem::replace(&mut self.focused, focused);
            if focused {
                // Left/right modifier keys only, as devices report them; no
                // mouse buttons (below 0x08).
                let held: Vec<u8> = (0x08..=0xFE_u8)
                    .filter(|vk| !(0x10..=0x12).contains(vk) && !down.contains(vk))
                    // Down now, or pressed since the last look (the low bit): a title that
                    // asks once a frame at a frame a second still sees a tap between two asks.
                    // SAFETY: plain queries.
                    .filter(|&vk| {
                        let state = unsafe { GetAsyncKeyState(i32::from(vk)) };
                        state < 0 || (!fresh && state & 1 != 0)
                    })
                    .collect();
                down.extend(held);
            }
            down.into_iter()
                .map(|vk| KeyState {
                    // SAFETY: plain query.
                    scan_code: unsafe { MapVirtualKeyW(u32::from(vk), MAPVK_VK_TO_VSC_EX) },
                    virtual_key: vk,
                    // shortcut: no characters (code point 0);
                    // the title reads scan codes and virtual keys only.
                    ..Default::default()
                })
                .collect()
        }

        fn rumble(&mut self, slot: usize, low: u16, high: u16) {
            // A slot a HID pad has is one XInput left empty.
            if let Some(id) = self.hid_slots[slot] {
                super::playstation::rumble(id, low, high);
                return;
            }
            let speeds = XINPUT_VIBRATION {
                wLeftMotorSpeed: low,
                wRightMotorSpeed: high,
            };
            // SAFETY: a valid vibration; an empty slot just fails.
            unsafe { XInputSetState(slot as u32, &speeds) };
        }
    }

    /// Debugging aid: `VICTORY_KEYS=<seconds>:<key>,...` holds each key for
    /// 0.2 s (`VICTORY_KEYS_HOLD_MS`: that long instead, for runs at a frame a
    /// second) that long after input starts, with or without focus. A key is a
    /// letter, a digit, or `Enter`, `Esc`, `Tab`, `Back`, `Up`, `Down`,
    /// `Left`, `Right` (the stand-in pad's layout maps them to buttons, as
    /// it does typed keys; W and L, walk and turn right, are the same under
    /// the PC layout and `classic`).
    fn scripted() -> Vec<u8> {
        static SCRIPT: LazyLock<(Instant, Vec<(Duration, u8)>)> = LazyLock::new(|| {
            let list = std::env::var("VICTORY_KEYS").unwrap_or_default();
            let keys = list.split(',').filter_map(|entry| {
                let (at, key) = entry.split_once(':')?;
                let vk = match key.trim() {
                    "Enter" => 0x0D,
                    "Esc" => 0x1B,
                    "Tab" => 0x09,
                    "Back" => 0x08,
                    "Up" => 0x26,
                    "Down" => 0x28,
                    "Left" => 0x25,
                    "Right" => 0x27,
                    k if k.len() == 1 && k.as_bytes()[0].is_ascii_alphanumeric() => {
                        k.as_bytes()[0].to_ascii_uppercase()
                    }
                    _ => return None,
                };
                Some((
                    Duration::try_from_secs_f64(at.trim().parse().ok()?).ok()?,
                    vk,
                ))
            });
            (Instant::now(), keys.collect())
        });
        static HOLD: LazyLock<Duration> = LazyLock::new(|| {
            let ms = std::env::var("VICTORY_KEYS_HOLD_MS").ok().and_then(|v| v.parse().ok());
            Duration::from_millis(ms.unwrap_or(200))
        });
        let (start, keys) = &*SCRIPT;
        if keys.is_empty() {
            return Vec::new();
        }
        let now = start.elapsed();
        keys.iter()
            .filter(|&&(at, _)| (at..at + *HOLD).contains(&now))
            .map(|&(_, vk)| vk)
            .collect()
    }

    /// The foreground window is one of ours (the title's or our fallback).
    fn focused() -> bool {
        let mut process = 0;
        // SAFETY: plain queries; a null window gives process 0.
        unsafe {
            GetWindowThreadProcessId(GetForegroundWindow(), &mut process);
            process == GetCurrentProcessId()
        }
    }

    #[test]
    fn host_pads_convert_to_console_pads() {
        let pad = XINPUT_GAMEPAD {
            wButtons: XINPUT_GAMEPAD_A | XINPUT_GAMEPAD_START | XINPUT_GAMEPAD_DPAD_LEFT,
            bLeftTrigger: 255,
            sThumbLX: -32768,
            sThumbLY: 32767,
            ..Default::default()
        };
        let state = convert(&pad);
        assert_eq!(state.buttons, A | MENU | LEFT);
        assert_eq!(
            (
                state.left_trigger,
                state.left_x,
                state.left_y,
                state.right_x
            ),
            (1.0, -1.0, 1.0, 0.0)
        );
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use super::*;
    use crate::HleResolver;
    use crate::HostPolicy;
    use victory_loader::Provenance;
    use victory_pe::ImportSymbol;

    #[derive(Default)]
    struct FakeHost {
        pads: [Option<PadState>; PADS],
        keys: Vec<KeyState>,
        mouse: Option<MouseState>,
        rumble: Vec<(usize, u16, u16)>,
    }

    struct Fake(Arc<Mutex<FakeHost>>);

    impl Source for Fake {
        fn pad(&mut self, slot: usize) -> Option<PadState> {
            self.0.lock().unwrap().pads[slot]
        }
        fn keys(&mut self) -> Vec<KeyState> {
            self.0.lock().unwrap().keys.clone()
        }
        fn mouse(&mut self, stand_in: bool) -> Option<MouseState> {
            self.0.lock().unwrap().mouse.filter(|_| stand_in)
        }
        fn rumble(&mut self, slot: usize, low: u16, high: u16) {
            self.0.lock().unwrap().rumble.push((slot, low, high));
        }
    }

    fn fake() -> (&'static Hub, Arc<Mutex<FakeHost>>) {
        let host = Arc::new(Mutex::new(FakeHost::default()));
        let hub = Hub::new(Box::new(Fake(Arc::clone(&host))));
        hub.poll();
        (hub, host)
    }

    fn key(virtual_key: u8) -> KeyState {
        KeyState {
            scan_code: u32::from(virtual_key) + 0x100,
            virtual_key,
            ..Default::default()
        }
    }

    fn slot<F: Copy, T>(object: *const T, offset: usize) -> F {
        // SAFETY: our objects start with their table, which has the slot.
        let f = unsafe { *(*(object as *const *const *const ())).add(offset / 8) };
        // SAFETY: the caller names the slot's signature.
        unsafe { std::mem::transmute_copy(&f) }
    }

    /// Device callbacks seen: device index, current and previous status.
    type Log = Mutex<Vec<(usize, u32, u32)>>;

    extern "system" fn record(
        _token: u64,
        context: *mut c_void,
        device: *const Device,
        _timestamp: u64,
        current: u32,
        previous: u32,
    ) {
        // SAFETY: the test passes its log and one of the hub's devices.
        let (log, index) = unsafe { (&*(context as *const Log), (*device).index) };
        log.lock().unwrap().push((index, current, previous));
    }

    fn register(hub: &Hub, kind: u32, enumeration: u32, log: &Log) -> u64 {
        type Register = extern "system" fn(
            This,
            *const Device,
            u32,
            u32,
            u32,
            *mut c_void,
            Option<DeviceCallback>,
            *mut u64,
        ) -> HRESULT;
        let mut token = 0;
        let context = log as *const Log as *mut c_void;
        let register = slot::<Register, _>(&hub.object, 0x48);
        let hr = register(
            &hub.object,
            std::ptr::null(),
            kind,
            1,
            enumeration,
            context,
            Some(record),
            &mut token,
        );
        assert_eq!(hr, S_OK);
        assert_ne!(token, 0);
        token
    }

    fn result(hr: HRESULT, out: *const c_void) -> Result<*const Reading, HRESULT> {
        if hr == S_OK {
            Ok(out.cast())
        } else {
            assert!(out.is_null());
            Err(hr)
        }
    }

    fn current(hub: &Hub, kind: u32, device: usize) -> Result<*const Reading, HRESULT> {
        type Current = extern "system" fn(This, u32, *const Device, Out) -> HRESULT;
        let mut out = std::ptr::null();
        let hr = slot::<Current, _>(&hub.object, 0x20)(
            &hub.object,
            kind,
            &hub.devices[device],
            &mut out,
        );
        result(hr, out)
    }

    fn walk(hub: &Hub, offset: usize, from: *const Reading) -> Result<*const Reading, HRESULT> {
        type Walk = extern "system" fn(This, *const Reading, u32, *const Device, Out) -> HRESULT;
        let mut out = std::ptr::null();
        let device = reading(from).device;
        let hr =
            slot::<Walk, _>(&hub.object, offset)(&hub.object, from, GAMEPAD_KIND, device, &mut out);
        result(hr, out)
    }

    fn pad(reading: *const Reading) -> PadState {
        let mut state = PadState::default();
        let get =
            slot::<extern "system" fn(*const Reading, *mut PadState) -> bool, _>(reading, 0xb0);
        assert!(get(reading, &mut state));
        state
    }

    fn stamp(reading: *const Reading) -> (u64, u64) {
        let time = slot::<extern "system" fn(*const Reading) -> u64, _>(reading, 0x28);
        let sequence = slot::<extern "system" fn(*const Reading, u32) -> u64, _>(reading, 0x20);
        (time(reading), sequence(reading, GAMEPAD_KIND))
    }

    fn release(reading: *const Reading) {
        slot::<extern "system" fn(*const Reading) -> u32, _>(reading, 0x10)(reading);
    }

    #[test]
    fn ordinal_one_resolves_to_create() {
        let r = HleResolver::new(HostPolicy::none());
        assert_eq!(
            r.classify("GameInput.dll", &ImportSymbol::Ordinal(1)),
            Some(Provenance::Hle)
        );
        assert_eq!(r.classify("GameInput.dll", &ImportSymbol::Ordinal(2)), None);
    }

    #[test]
    fn pads_connect_report_and_disconnect() {
        let (hub, host) = fake();
        let log = Log::default();
        register(hub, GAMEPAD_KIND, 2, &log);
        // Blocking enumeration ran before registration returned: with no
        // host pad the keyboard's stand-in is the only one.
        assert_eq!(*log.lock().unwrap(), [(FALLBACK, STATUS_CONNECTED, 0)]);

        host.lock().unwrap().pads[1] = Some(PadState {
            buttons: A,
            left_x: 0.5,
            ..Default::default()
        });
        hub.poll();
        assert_eq!(
            log.lock().unwrap()[1..],
            [(1, STATUS_CONNECTED, 0), (FALLBACK, 0, STATUS_CONNECTED)]
        );

        let first = current(hub, GAMEPAD_KIND, 1).unwrap();
        assert_eq!(pad(first).buttons, A);
        assert_eq!(pad(first).left_x, 0.5);
        // No change, no new reading.
        hub.poll();
        let again = current(hub, GAMEPAD_KIND, 1).unwrap();
        assert_eq!(again, first);
        release(again);

        std::thread::sleep(Duration::from_millis(2));
        host.lock().unwrap().pads[1].as_mut().unwrap().buttons = B;
        hub.poll();
        let second = current(hub, GAMEPAD_KIND, 1).unwrap();
        assert_eq!(pad(second).buttons, B);
        let (t1, s1) = stamp(first);
        let (t2, s2) = stamp(second);
        assert!(t2 > t1 && s2 == s1 + 1);
        assert!(t2 <= now());

        // The title's edge check: previous of current, and back again.
        assert_eq!(walk(hub, 0x30, second), Ok(first));
        assert_eq!(walk(hub, 0x28, first), Ok(second));
        assert_eq!(walk(hub, 0x28, second), Err(READING_NOT_FOUND));
        assert_eq!(walk(hub, 0x30, first), Err(READING_NOT_FOUND));
        for r in [first, first, second, second] {
            release(r);
        }

        host.lock().unwrap().pads[1] = None;
        hub.poll();
        assert_eq!(
            log.lock().unwrap()[3..],
            [(1, 0, STATUS_CONNECTED), (FALLBACK, STATUS_CONNECTED, 0)]
        );
        assert_eq!(current(hub, GAMEPAD_KIND, 1), Err(DEVICE_DISCONNECTED));
        // The stand-in is back, at rest.
        let rest = current(hub, GAMEPAD_KIND, FALLBACK).unwrap();
        assert_eq!(pad(rest), PadState::default());
        release(rest);
    }

    #[test]
    fn keys_feed_the_keyboard_and_the_stand_in_pad() {
        let (hub, host) = fake();
        let log = Log::default();
        register(hub, KEYBOARD_KIND, 2, &log);
        assert_eq!(*log.lock().unwrap(), [(KEYBOARD, STATUS_CONNECTED, 0)]);

        let keys = vec![key(b'W'), key(0x0D), key(b'L'), key(b'C')];
        host.lock().unwrap().keys = keys.clone();
        hub.poll();
        let r = current(hub, KEYBOARD_KIND, KEYBOARD).unwrap();
        let count = slot::<extern "system" fn(*const Reading) -> u32, _>(r, 0x70);
        let state =
            slot::<extern "system" fn(*const Reading, u32, *mut KeyState) -> u32, _>(r, 0x78);
        assert_eq!(count(r), 4);
        let mut got = [KeyState::default(); 8];
        assert_eq!(state(r, 8, got.as_mut_ptr()), 4);
        assert_eq!(got[..4], keys[..]);
        release(r);

        // The default PC layout: C is a press of the right stick, no trigger;
        // W walks, L turns right and Enter is A as ever.
        let r = current(hub, GAMEPAD_KIND, FALLBACK).unwrap();
        assert_eq!(
            pad(r),
            PadState {
                buttons: A | RIGHT_STICK,
                left_y: 1.0,
                right_x: 1.0,
                ..Default::default()
            }
        );
        release(r);
        // A keyboard reading is no gamepad reading.
        assert_eq!(current(hub, GAMEPAD_KIND, KEYBOARD), Err(READING_NOT_FOUND));
    }

    /// The captured mouse reaches the stand-in pad: its left button is the
    /// right trigger; with a host pad there is no stand-in to take it.
    #[test]
    fn the_mouse_feeds_the_stand_in_pad() {
        let (hub, host) = fake();
        host.lock().unwrap().mouse = Some(MouseState {
            buttons: 0x1,
            ..Default::default()
        });
        hub.poll();
        let r = current(hub, GAMEPAD_KIND, FALLBACK).unwrap();
        assert_eq!(pad(r).right_trigger, 1.0);
        release(r);
        host.lock().unwrap().pads[0] = Some(PadState::default());
        hub.poll();
        let r = current(hub, GAMEPAD_KIND, 0).unwrap();
        assert_eq!(pad(r), PadState::default());
        release(r);
    }

    /// `VICTORY_PAD_KEYS`: unset is the PC layout, `classic` the old table,
    /// `pc,...` the PC layout with single keys changed, the last word on a
    /// key holds, and nonsense is left out.
    #[test]
    fn pad_key_layouts_parse() {
        let pc = parse_pad_keys("pc");
        assert_eq!(pc.len(), 9);
        assert!(pc.contains(&(0xA0, PadKey::Button(A))));
        assert!(pc.contains(&(b'C', PadKey::Button(RIGHT_STICK))));
        assert_eq!(layout(None), pc);
        assert_eq!(layout(Some("  ")), pc);
        assert_eq!(layout(Some("PC")), pc);
        assert!(layout(Some("classic")).is_empty());
        assert!(parse_pad_keys("").is_empty());

        let changed = layout(Some("pc,G=Y,Space=A"));
        assert_eq!(changed.len(), 10);
        assert!(changed.contains(&(b'G', PadKey::Button(Y))));
        assert!(changed.contains(&(0x20, PadKey::Button(A))));
        assert!(!changed.contains(&(0x20, PadKey::Button(X))));

        let keys = parse_pad_keys("pc, G=RT ,f=lt, nonsense, Q=, 7=Up, F=Down");
        let f: Vec<_> = keys.iter().filter(|(k, _)| *k == b'F').copied().collect();
        assert_eq!(f, [(b'F', PadKey::Button(DOWN))]);
        assert!(keys.contains(&(b'G', PadKey::RightTrigger)));
        assert!(keys.contains(&(b'7', PadKey::Button(UP))));
        // `classic` drops what came before it; what follows builds on the table.
        assert_eq!(parse_pad_keys("pc,classic,G=Y"), [(b'G', PadKey::Button(Y))]);
    }

    /// The PC layout takes over the keys it names; the rest stay as the
    /// table says.
    #[test]
    fn the_pc_layout_on_the_stand_in_pad() {
        let pc = layout(None);
        let down = |vks: &[u8]| -> Vec<KeyState> { vks.iter().map(|&vk| key(vk)).collect() };
        // Classic: C the right trigger, F the left stick's press, Tab View.
        let pad = fallback_with(&down(&[b'C', b'F', 0x09, b'W']), &[]);
        assert_eq!((pad.right_trigger, pad.buttons, pad.left_y), (1.0, LEFT_STICK | VIEW, 1.0));
        // PC: C looks back, F is Y, Tab the left bumper, Shift A, Space X, V View.
        let pad = fallback_with(&down(&[b'C', b'F', 0x09, 0xA0, 0x20, b'V', b'W']), &pc);
        assert_eq!((pad.right_trigger, pad.left_y), (0.0, 1.0));
        assert_eq!(pad.buttons, RIGHT_STICK | Y | LEFT_SHOULDER | A | X | VIEW);
        // Kept: Enter A, Backspace B, Esc Menu, the arrows, E the right bumper, Z the left trigger.
        let pad = fallback_with(&down(&[0x0D, 0x08, 0x1B, 0x26, b'E', b'Z']), &pc);
        assert_eq!(
            (pad.buttons, pad.left_trigger),
            (A | B | MENU | UP | RIGHT_SHOULDER, 1.0)
        );
        // R reloads (B), Q is the right bumper, LCtrl crouches (L3).
        let pad = fallback_with(&down(&[b'R', b'Q', 0xA2]), &pc);
        assert_eq!(pad.buttons, B | RIGHT_SHOULDER | LEFT_STICK);
        // A given trigger.
        let pad = fallback_with(&down(b"G"), &parse_pad_keys("pc,G=RT"));
        assert_eq!(pad.right_trigger, 1.0);
    }

    /// The scripted runs' W (walk) and L (turn right) give the same pad
    /// under the PC layout as under the classic one.
    #[test]
    fn scripted_walk_and_turn_survive_the_pc_layout() {
        let pc = layout(None);
        for keys in [vec![key(b'W')], vec![key(b'L')], vec![key(b'W'), key(b'L')], vec![key(0x0D)]] {
            assert_eq!(fallback_with(&keys, &pc), fallback_with(&keys, &[]), "{keys:?}");
        }
        assert_eq!(fallback_with(&[key(b'W')], &pc).left_y, 1.0);
        assert_eq!(fallback_with(&[key(b'L')], &pc).right_x, 1.0);
    }

    fn mouse_at(x: i64, y: i64) -> MouseState {
        MouseState {
            position_x: x,
            position_y: y,
            ..Default::default()
        }
    }

    /// A slow hand holds the stick as far as its speed is of `speed`, past
    /// the dead zone as soon as it moves, and the stick is at rest again
    /// soon after the mouse is.
    #[test]
    fn the_captured_mouse_is_the_right_stick() {
        let look = Look { speed: 2000.0, dead_zone: 0.25, curve: 1.0, vertical: 1.0, bank: 0.5 };
        let mut m = MouseLook::default();
        assert_eq!(m.pad(&look, Some(&mouse_at(0, 0)), 0), PadState::default());
        // 8 counts every 8 ms to the right: 1,000 a second, half the way past the dead zone.
        let mut pad = PadState::default();
        for i in 1..=60 {
            pad = m.pad(&look, Some(&mouse_at(8 * i, 0)), 8_000 * i as u64);
        }
        assert!((pad.right_x - 0.625).abs() < 0.005 && pad.right_y == 0.0, "{pad:?}");
        assert_eq!(
            (pad.buttons, pad.left_trigger, pad.right_trigger, pad.left_x, pad.left_y),
            (0, 0.0, 0.0, 0.0, 0.0)
        );
        // The mouse stands still: the stick is at rest within half a second.
        for i in 61..=120 {
            pad = m.pad(&look, Some(&mouse_at(480, 0)), 8_000 * i as u64);
        }
        assert_eq!(pad, PadState::default());
        // Not captured: nothing, and nothing kept.
        m.pad(&look, Some(&mouse_at(880, 0)), 8_000 * 121);
        assert_eq!(m.pad(&look, None, 8_000 * 122), PadState::default());
        assert_eq!(m.pad(&look, Some(&mouse_at(9_000, 0)), 8_000 * 123), PadState::default());
    }

    /// What a fast hand asks beyond the whole stick is turned after it, up
    /// to the bank.
    #[test]
    fn a_fast_hand_is_turned_after_and_not_lost() {
        let look = Look { speed: 2000.0, dead_zone: 0.25, curve: 1.0, vertical: 1.0, bank: 0.5 };
        // The counts a stick turns in one 8 ms sample, from its reach.
        let turned = |pad: &PadState| {
            let reach = pad.right_x.hypot(pad.right_y);
            if reach == 0.0 { 0.0 } else { (reach - 0.25) / 0.75 * 2000.0 * 0.008 }
        };
        let mut m = MouseLook::default();
        m.pad(&look, Some(&mouse_at(0, 0)), 0);
        // 600 counts in 80 ms, then rest.
        let mut sum = 0.0;
        for i in 1..=200_i64 {
            let pad = m.pad(&look, Some(&mouse_at(60 * i.min(10), 0)), 8_000 * i as u64);
            assert!(pad.right_x >= 0.0 && pad.right_x <= 1.0 && pad.right_y == 0.0, "{pad:?}");
            sum += turned(&pad);
        }
        assert!((sum - 600.0).abs() < 2.0, "{sum}");
        // More than the bank holds (half a second of the whole stick: 1,000 counts) is let go.
        let mut m = MouseLook::default();
        m.pad(&look, Some(&mouse_at(0, 0)), 0);
        let mut sum = turned(&m.pad(&look, Some(&mouse_at(5_000, 0)), 8_000));
        for i in 2..=300 {
            sum += turned(&m.pad(&look, Some(&mouse_at(5_000, 0)), 8_000 * i));
        }
        assert!((sum - 1000.0).abs() < 2.0, "{sum}");
    }

    /// Up on the mouse is up on the stick (the mouse's y grows downwards),
    /// and the vertical setting turns and scales it.
    #[test]
    fn the_mouse_stick_keeps_the_direction() {
        let look = Look { speed: 1000.0, dead_zone: 0.0, curve: 1.0, vertical: 1.0, bank: 0.5 };
        let steady = |look: &Look, dx: i64, dy: i64| {
            let mut m = MouseLook::default();
            m.pad(look, Some(&mouse_at(0, 0)), 0);
            let mut pad = PadState::default();
            for i in 1..=80_i64 {
                pad = m.pad(look, Some(&mouse_at(dx * i, dy * i)), 8_000 * i as u64);
            }
            (pad.right_x, pad.right_y)
        };
        let (x, y) = steady(&look, -3, -4);
        assert!((x + 0.375).abs() < 0.005 && (y - 0.5).abs() < 0.005, "{x} {y}");
        let inverted = Look { vertical: -1.0, ..look };
        let (x, y) = steady(&inverted, 0, -4);
        assert!(x == 0.0 && (y + 0.5).abs() < 0.005, "{x} {y}");
    }

    /// Left button: right trigger; right button: left trigger; middle: the
    /// right stick's press.
    #[test]
    fn the_mouse_buttons_are_the_triggers() {
        let mut m = MouseLook::default();
        let held = |buttons| MouseState { buttons, ..Default::default() };
        let pad = m.pad(&Look::DEFAULT, Some(&held(0b001)), 0);
        assert_eq!((pad.right_trigger, pad.left_trigger, pad.buttons), (1.0, 0.0, 0));
        let pad = m.pad(&Look::DEFAULT, Some(&held(0b110)), 8_000);
        assert_eq!((pad.right_trigger, pad.left_trigger, pad.buttons), (0.0, 1.0, RIGHT_STICK));
    }

    /// The mouse look is there unless `VICTORY_MOUSE_LOOK=0`, with its
    /// numbers from the environment, kept within sense.
    #[test]
    fn the_mouse_look_settings() {
        let env = |pairs: &'static [(&'static str, &'static str)]| {
            move |name: &str| pairs.iter().find(|(k, _)| *k == name).map(|(_, v)| (*v).to_owned())
        };
        assert_eq!(Look::from(env(&[])), Some(Look::DEFAULT));
        assert_eq!(Look::from(env(&[("VICTORY_MOUSE_LOOK", "0")])), None);
        let set = Look::from(env(&[
            ("VICTORY_MOUSE_LOOK_SPEED", "4500"),
            ("VICTORY_MOUSE_LOOK_DEADZONE", "15"),
            ("VICTORY_MOUSE_LOOK_CURVE", "60"),
            ("VICTORY_MOUSE_LOOK_VERTICAL", "-80"),
            ("VICTORY_MOUSE_LOOK_BANK", "250"),
        ]));
        assert_eq!(
            set,
            Some(Look { speed: 4500.0, dead_zone: 0.15, curve: 0.6, vertical: -0.8, bank: 0.25 })
        );
        let wild = Look::from(env(&[("VICTORY_MOUSE_LOOK_SPEED", "1"), ("VICTORY_MOUSE_LOOK_DEADZONE", "x")]))
            .unwrap();
        assert_eq!((wild.speed, wild.dead_zone), (100.0, Look::DEFAULT.dead_zone));
    }

    /// Two pads as one: the keys' and the mouse's.
    #[test]
    fn the_keys_and_the_mouse_merge() {
        let keys = fallback_with(&[key(b'W'), key(b'J')], &[]);
        let mouse = PadState { right_x: 0.5, right_trigger: 1.0, ..Default::default() };
        let pad = merged(keys, mouse);
        assert_eq!((pad.left_y, pad.right_x, pad.right_trigger), (1.0, -1.0, 1.0));
    }

    #[test]
    fn async_enumeration_waits_for_the_poll_and_unregistering_stops_callbacks() {
        let (hub, host) = fake();
        let log = Log::default();
        let token = register(hub, GAMEPAD_KIND, ASYNC_ENUMERATION, &log);
        assert!(log.lock().unwrap().is_empty());
        hub.poll();
        assert_eq!(*log.lock().unwrap(), [(FALLBACK, STATUS_CONNECTED, 0)]);

        let unregister = slot::<extern "system" fn(This, u64, u64) -> bool, _>(&hub.object, 0x68);
        assert!(unregister(&hub.object, token, 5000));
        host.lock().unwrap().pads[0] = Some(PadState::default());
        hub.poll();
        assert_eq!(log.lock().unwrap().len(), 1);
    }

    #[test]
    fn unregistering_waits_for_a_running_callback() {
        use std::sync::atomic::AtomicBool;
        static INSIDE: AtomicBool = AtomicBool::new(false);
        static LEAVE: AtomicBool = AtomicBool::new(false);
        static FROM_INSIDE: AtomicU32 = AtomicU32::new(0);
        extern "system" fn slow(
            token: u64,
            context: *mut c_void,
            _: *const Device,
            _: u64,
            _: u32,
            _: u32,
        ) {
            // From inside its own callback, unregistering fails at once.
            let unregister = slot::<extern "system" fn(This, u64, u64) -> bool, _>(context, 0x68);
            if !unregister(context.cast(), token, 0) {
                FROM_INSIDE.fetch_add(1, Ordering::SeqCst);
            }
            INSIDE.store(true, Ordering::SeqCst);
            while !LEAVE.load(Ordering::SeqCst) {
                std::thread::sleep(Duration::from_millis(1));
            }
        }
        let (hub, host) = fake();
        type Register = extern "system" fn(
            This,
            *const Device,
            u32,
            u32,
            u32,
            *mut c_void,
            Option<DeviceCallback>,
            *mut u64,
        ) -> HRESULT;
        let register = slot::<Register, _>(&hub.object, 0x48);
        let mut token = 0;
        let context = (&raw const hub.object).cast_mut().cast();
        assert_eq!(
            register(&hub.object, std::ptr::null(), GAMEPAD_KIND, 1, 0, context, Some(slow), &mut token),
            S_OK
        );
        host.lock().unwrap().pads[1] = Some(PadState::default());
        let poller = std::thread::spawn(|| hub.poll());
        while !INSIDE.load(Ordering::SeqCst) {
            std::thread::sleep(Duration::from_millis(1));
        }
        let unregister = slot::<extern "system" fn(This, u64, u64) -> bool, _>(&hub.object, 0x68);
        assert!(!unregister(&hub.object, token, 5000), "times out while it runs");
        let leave = std::thread::spawn(|| {
            std::thread::sleep(Duration::from_millis(50));
            LEAVE.store(true, Ordering::SeqCst);
        });
        let start = Instant::now();
        assert!(unregister(&hub.object, token, u64::MAX), "waits for it");
        assert!(start.elapsed() >= Duration::from_millis(40));
        assert_eq!(FROM_INSIDE.load(Ordering::SeqCst), 1);
        poller.join().unwrap();
        leave.join().unwrap();
    }

    #[test]
    fn devices_are_found_by_id_and_rumble_reaches_the_host() {
        let (hub, host) = fake();
        host.lock().unwrap().pads[2] = Some(PadState::default());
        hub.poll();
        let device = &hub.devices[2] as *const Device;
        let info = slot::<extern "system" fn(*const Device) -> *const u8, _>(device, 0x18);
        // SAFETY: the info has the id at +0x20.
        let id = unsafe { *(info(device).add(0x20) as *const [u8; 32]) };
        assert_ne!(id, [0; 32]);

        type Find = extern "system" fn(This, *const [u8; 32], Out) -> HRESULT;
        let find = slot::<Find, _>(&hub.object, 0x80);
        let mut out = std::ptr::null();
        assert_eq!(find(&hub.object, &id, &mut out), S_OK);
        assert_eq!(out, device.cast());
        assert_eq!(find(&hub.object, &[1; 32], &mut out), DEVICE_NOT_FOUND);
        assert!(out.is_null());

        type Rumble = extern "system" fn(*const Device, *const [f32; 4]);
        let rumble = slot::<Rumble, _>(device, 0x50);
        rumble(device, &[0.5, 1.0, 1.0, 1.0]);
        rumble(&hub.devices[FALLBACK], &[1.0; 4]);
        rumble(device, std::ptr::null());
        assert_eq!(host.lock().unwrap().rumble, [(2, 32767, 65535), (2, 0, 0)]);
    }
}
