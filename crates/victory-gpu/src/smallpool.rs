//! Small host textures placed 4 KiB-aligned in shared heaps (`VICTORY_SMALL_TEXTURES=1`, off by
//! default).
//!
//! A committed resource takes at least 64 KiB of the card. The title fills 15,724 textures in the
//! prison scene (1,537 MiB); at 64 KiB each that floor alone is 983 MiB, and most of them are far
//! smaller (a 64x64 BC1 chain is under 3 KiB of data). D3D12 grants 4 KiB placement to small
//! textures (no render target, depth or unordered access; unknown layout; the largest level within
//! 64 KiB) when `GetResourceAllocationInfo` returns the 4 KiB asked for: the laptop's driver did
//! (64x64 BC1/3/7 chains 64 -> 8 KiB, 128x128 BC7 64 -> 24 KiB). Such a texture is placed here in
//! a 1 MiB heap of 4 KiB pages (4 MiB heaps stayed half empty: 520 MiB of heaps for 326 MiB).
//!
//! Freeing: a small COM object is attached to each placed texture with
//! `SetPrivateDataInterface`; D3D12 releases it when the texture is destroyed (the host keeps
//! released textures in `RETIRED` until the submissions that may use them finish). Its pages are
//! then reused only once every submission started before that moment has finished as well.

use std::ffi::c_void;
use std::sync::Mutex;
use std::sync::atomic::{AtomicU32, AtomicU64, Ordering};

use windows::Win32::Graphics::Direct3D12::*;
use windows::core::{GUID, HRESULT, IUnknown, IUnknown_Vtbl, Interface};

const PAGE: u64 = 4096;
const HEAP_PAGES: usize = 256;
const HEAP_BYTES: u64 = PAGE * HEAP_PAGES as u64;
/// At most this many pages for one texture (64 KiB: larger ones gain little).
const MOST_PAGES: u64 = 16;

/// `VICTORY_SMALL_TEXTURES=1`.
pub(crate) fn on() -> bool {
    static ON: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ON.get_or_init(|| {
        let on = std::env::var_os("VICTORY_SMALL_TEXTURES").is_some_and(|v| v == "1");
        if on {
            tracing::info!("small host textures placed 4 KiB-aligned in shared heaps (VICTORY_SMALL_TEXTURES)");
        }
        on
    })
}

struct Heap {
    heap: ID3D12Heap,
    /// Pages of each texture in it: a heap holds one size only, so freed runs fit the next
    /// texture of that size exactly (mixed sizes left 292 MiB of heaps for 179 MiB of textures).
    class: u32,
    used: [u64; HEAP_PAGES / 64],
    free: u32,
}

impl Heap {
    /// The first free slot of `n` pages (slots start at multiples of `n`).
    fn find_slot(&self, n: u32) -> Option<u32> {
        (0..HEAP_PAGES as u32 / n).map(|slot| slot * n).find(|&first| self.used[first as usize / 64] >> (first % 64) & 1 == 0)
    }

    fn mark(&mut self, first: u32, n: u32, used: bool) {
        for page in first..first + n {
            let (word, bit) = (page as usize / 64, page % 64);
            if used {
                self.used[word] |= 1 << bit;
            } else {
                self.used[word] &= !(1 << bit);
            }
        }
        if used {
            self.free -= n;
        } else {
            self.free += n;
        }
    }
}

struct Pool {
    heaps: Vec<Option<Heap>>,
    /// Pages of destroyed textures: heap, first page, pages, and the submissions started then.
    pending: Vec<(usize, u32, u32, u64)>,
}

static POOL: Mutex<Pool> = Mutex::new(Pool { heaps: Vec::new(), pending: Vec::new() });

/// Textures placed now, bytes they take, bytes they would take committed (64 KiB each at
/// least), textures refused the small placement since the start, heaps.
pub(crate) static COUNTS: [AtomicU64; 5] = [const { AtomicU64::new(0) }; 5];

fn pool() -> std::sync::MutexGuard<'static, Pool> {
    POOL.lock().unwrap_or_else(|e| e.into_inner())
}

/// Pages of destroyed textures whose submissions have all finished, free again.
fn reclaim(pool: &mut Pool) {
    let finished = crate::host::submissions_finished();
    let mut i = 0;
    while i < pool.pending.len() {
        let (heap, first, n, started) = pool.pending[i];
        if finished >= started {
            if let Some(Some(h)) = pool.heaps.get_mut(heap) {
                h.mark(first, n, false);
            }
            pool.pending.swap_remove(i);
        } else {
            i += 1;
        }
    }
    // Empty heaps beyond one spare of each size go back to the card.
    let mut spare = [0u32; 32];
    for slot in &mut pool.heaps {
        if let Some(class) = slot.as_ref().filter(|h| h.free == HEAP_PAGES as u32 - HEAP_PAGES as u32 % h.class).map(|h| h.class) {
            let spare = &mut spare[class.trailing_zeros() as usize];
            *spare += 1;
            if *spare > 1 {
                *slot = None;
                COUNTS[4].fetch_sub(1, Ordering::Relaxed);
            }
        }
    }
}

/// A host texture for `desc` (unknown layout, no target, depth or unordered access flags) placed
/// 4 KiB-aligned in a shared heap, or `None` when it does not qualify or there is no room (the
/// caller makes it committed then).
pub(crate) fn place(
    device: &ID3D12Device,
    desc: &D3D12_RESOURCE_DESC,
    initial: D3D12_RESOURCE_STATES,
) -> Option<ID3D12Resource> {
    let mut small = *desc;
    small.Alignment = PAGE;
    // SAFETY: one plain description.
    let info = unsafe { device.GetResourceAllocationInfo(0, std::slice::from_ref(&small)) };
    if info.Alignment != PAGE || info.SizeInBytes == 0 || info.SizeInBytes > MOST_PAGES * PAGE {
        COUNTS[3].fetch_add(1, Ordering::Relaxed);
        return None;
    }
    // Power-of-two size classes (1, 2, 4, 8, 16 pages): sixteen classes left 96 heaps (384 MiB)
    // for 181 MiB of textures, each class with its own half-filled heaps.
    let n = (info.SizeInBytes.div_ceil(PAGE) as u32).next_power_of_two();
    let (index, first, heap) = {
        let mut pool = pool();
        if !pool.pending.is_empty() {
            reclaim(&mut pool);
        }
        // The fullest heap of the class with a free slot: sparse heaps drain and go back to the
        // card (first fit by index kept slots scattered over every heap: 102 heaps, 408 MiB, for
        // 235 MiB of textures after five minutes).
        let found = pool
            .heaps
            .iter()
            .enumerate()
            .filter_map(|(i, h)| h.as_ref().filter(|h| h.class == n && h.free >= n).map(|h| (i, h.free)))
            .min_by_key(|&(_, free)| free)
            .and_then(|(i, _)| pool.heaps[i].as_ref().and_then(|h| h.find_slot(n)).map(|first| (i, first)));
        let (index, first) = match found {
            Some(found) => found,
            None => {
                let desc = D3D12_HEAP_DESC {
                    SizeInBytes: HEAP_BYTES,
                    Properties: D3D12_HEAP_PROPERTIES { Type: D3D12_HEAP_TYPE_DEFAULT, ..Default::default() },
                    Alignment: 0,
                    Flags: D3D12_HEAP_FLAG_ALLOW_ONLY_NON_RT_DS_TEXTURES,
                };
                let mut heap: Option<ID3D12Heap> = None;
                // SAFETY: a plain heap description and our out pointer.
                if unsafe { device.CreateHeap(&desc, &mut heap) }.is_err() {
                    return None;
                }
                let heap = Heap { heap: heap?, class: n, used: [0; HEAP_PAGES / 64], free: HEAP_PAGES as u32 - HEAP_PAGES as u32 % n };
                COUNTS[4].fetch_add(1, Ordering::Relaxed);
                let index = match pool.heaps.iter().position(Option::is_none) {
                    Some(i) => {
                        pool.heaps[i] = Some(heap);
                        i
                    }
                    None => {
                        pool.heaps.push(Some(heap));
                        pool.heaps.len() - 1
                    }
                };
                (index, 0)
            }
        };
        let h = pool.heaps[index].as_mut()?;
        h.mark(first, n, true);
        (index, first, h.heap.clone())
    };
    let mut texture: Option<ID3D12Resource> = None;
    // SAFETY: a heap of ours with the pages just marked; the description granted 4 KiB.
    let made = unsafe { device.CreatePlacedResource(&heap, u64::from(first) * PAGE, &small, initial, None, &mut texture) };
    let texture = match (made, texture) {
        (Ok(()), Some(texture)) => texture,
        (made, _) => {
            if let Some(Some(h)) = pool().heaps.get_mut(index) {
                h.mark(first, n, false);
            }
            static ONCE: std::sync::Once = std::sync::Once::new();
            ONCE.call_once(|| tracing::warn!(error = ?made.err(), "a small texture was not placed (said once); committed instead"));
            return None;
        }
    };
    let would = info.SizeInBytes.next_multiple_of(65536).max(65536);
    let tracker = Tracker::make(index, first, n, would);
    // SAFETY: a live texture; the tracker is a valid IUnknown the texture keeps until destroyed.
    if unsafe { texture.SetPrivateDataInterface(&TRACKER_GUID, &tracker) }.is_err() {
        // Without the tracker its pages would never come back: keep them out of the pool.
        COUNTS[3].fetch_add(1, Ordering::Relaxed);
        return Some(texture);
    }
    let placed = COUNTS[0].fetch_add(1, Ordering::Relaxed) + 1;
    COUNTS[1].fetch_add(u64::from(n) * PAGE, Ordering::Relaxed);
    COUNTS[2].fetch_add(would, Ordering::Relaxed);
    static LOGGED: AtomicU64 = AtomicU64::new(0);
    let now = crate::host::now_ms();
    let last = LOGGED.load(Ordering::Relaxed);
    if (placed.is_power_of_two() && placed >= 256) || (now.saturating_sub(last) >= 30_000 && LOGGED.compare_exchange(last, now, Ordering::Relaxed, Ordering::Relaxed).is_ok()) {
        log();
    }
    Some(texture)
}

/// The counts so far, in the log.
pub(crate) fn log() {
    let mib = |i: usize| COUNTS[i].load(Ordering::Relaxed) as f64 / 1048576.0;
    tracing::info!(
        placed = COUNTS[0].load(Ordering::Relaxed),
        placed_mib = format_args!("{:.1}", mib(1)),
        committed_would_be_mib = format_args!("{:.1}", mib(2)),
        refused = COUNTS[3].load(Ordering::Relaxed),
        heaps = COUNTS[4].load(Ordering::Relaxed),
        heaps_mib = COUNTS[4].load(Ordering::Relaxed) * HEAP_BYTES / 1048576,
        pending = pool().pending.len(),
        "small textures placed 4 KiB-aligned (since the start)"
    );
}

/// {6f3c1b2e-9a4d-4e57-b1c8-5d2a7e90c413}
const TRACKER_GUID: GUID = GUID::from_u128(0x6f3c1b2e_9a4d_4e57_b1c8_5d2a7e90c413);

/// The object a placed texture holds; its last release gives the texture's pages back.
#[repr(C)]
struct TrackerObject {
    vtbl: *const IUnknown_Vtbl,
    refs: AtomicU32,
    heap: usize,
    first: u32,
    pages: u32,
    /// Bytes it would have taken committed.
    would: u64,
}

struct Tracker;

impl Tracker {
    fn make(heap: usize, first: u32, pages: u32, would: u64) -> IUnknown {
        let object = Box::new(TrackerObject { vtbl: &TRACKER_VTBL, refs: AtomicU32::new(1), heap, first, pages, would });
        // SAFETY: a valid COM object with one reference, handed over.
        unsafe { IUnknown::from_raw(Box::into_raw(object).cast()) }
    }
}

static TRACKER_VTBL: IUnknown_Vtbl = IUnknown_Vtbl { QueryInterface: tracker_query, AddRef: tracker_add_ref, Release: tracker_release };

unsafe extern "system" fn tracker_query(this: *mut c_void, iid: *const GUID, out: *mut *mut c_void) -> HRESULT {
    if out.is_null() {
        return windows::Win32::Foundation::E_POINTER;
    }
    // SAFETY: the caller passes an interface id.
    if !iid.is_null() && unsafe { *iid } == IUnknown::IID {
        // SAFETY: our object.
        unsafe {
            tracker_add_ref(this);
            *out = this;
        }
        windows::Win32::Foundation::S_OK
    } else {
        // SAFETY: checked non-null.
        unsafe { *out = std::ptr::null_mut() };
        windows::Win32::Foundation::E_NOINTERFACE
    }
}

unsafe extern "system" fn tracker_add_ref(this: *mut c_void) -> u32 {
    // SAFETY: our object.
    unsafe { &*this.cast::<TrackerObject>() }.refs.fetch_add(1, Ordering::Relaxed) + 1
}

unsafe extern "system" fn tracker_release(this: *mut c_void) -> u32 {
    // SAFETY: our object.
    let left = unsafe { &*this.cast::<TrackerObject>() }.refs.fetch_sub(1, Ordering::AcqRel) - 1;
    if left == 0 {
        // SAFETY: the last reference: the box made in `Tracker::make`.
        let object = unsafe { Box::from_raw(this.cast::<TrackerObject>()) };
        let started = crate::host::submissions_started();
        pool().pending.push((object.heap, object.first, object.pages, started));
        COUNTS[0].fetch_sub(1, Ordering::Relaxed);
        COUNTS[1].fetch_sub(u64::from(object.pages) * PAGE, Ordering::Relaxed);
        COUNTS[2].fetch_sub(object.would, Ordering::Relaxed);
    }
    left
}
