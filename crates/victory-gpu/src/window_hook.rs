//! The window the host presents into belongs to this crate (`host::window`), but
//! what reads the player's mouse and keys lives in the HLE (`gameinput`). It hooks
//! in here at start: told when that window is made (on its own thread, where raw
//! input must be asked for) and given each of its messages first. Without it the
//! mouse capture watched only the title's own hidden window, never the one on
//! screen: F5 and clicks never reached it and the mouse was never taken.

use std::sync::OnceLock;

/// A message to the window (`hwnd`, message, `wparam`, `lparam`): `Some` is the
/// result when it was handled and the default handling is skipped.
pub type MessageHook = fn(usize, u32, usize, isize) -> Option<isize>;

static MESSAGE: OnceLock<MessageHook> = OnceLock::new();
static CREATED: OnceLock<fn(usize)> = OnceLock::new();

/// Sets the hooks (once; later calls change nothing).
pub fn set(created: fn(usize), message: MessageHook) {
    let _ = CREATED.set(created);
    let _ = MESSAGE.set(message);
}

pub(crate) fn created(hwnd: usize) {
    if let Some(f) = CREATED.get() {
        f(hwnd);
    }
}

pub(crate) fn message(hwnd: usize, msg: u32, wparam: usize, lparam: isize) -> Option<isize> {
    MESSAGE.get().and_then(|f| f(hwnd, msg, wparam, lparam))
}
