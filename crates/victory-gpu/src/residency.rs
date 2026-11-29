//! Residency priorities for host textures (`VICTORY_RESIDENCY`, off by default).
//!
//! On a 4 GB card the process runs over the budget Windows gives it (3.9-4.1 GB of 3.37 GB in
//! the laptop's logs), so the video memory manager moves allocations out to system memory. With
//! every allocation at the default (NORMAL) priority it may pick a render target or a depth
//! buffer, which the next frame writes and reads in full, over PCIe; turning the camera brought
//! new textures in and pushed such targets out. `ID3D12Device1::SetResidencyPriority` names
//! what should go first:
//! - `VICTORY_RESIDENCY=1`: render targets, depth and unordered-access textures HIGH; textures
//!   only sampled LOW (a demoted texture is read over PCIe by the draws that sample it, a
//!   fraction of its bytes, and only while it is out).
//! - `VICTORY_RESIDENCY=2`: the targets HIGH, sampled textures left NORMAL.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::OnceLock;

use windows::Win32::Graphics::Direct3D12::*;
use windows::core::Interface;

/// `VICTORY_RESIDENCY`: 0 off, 1 targets high and sampled low, 2 targets high only.
fn mode() -> u8 {
    static MODE: OnceLock<u8> = OnceLock::new();
    *MODE.get_or_init(|| {
        let mode = std::env::var("VICTORY_RESIDENCY").ok().and_then(|v| v.trim().parse().ok()).unwrap_or(0);
        if mode > 0 {
            tracing::info!(mode, "host texture residency priorities (VICTORY_RESIDENCY): targets high{}", if mode == 1 { ", sampled textures low" } else { "" });
        }
        mode
    })
}

/// Textures given HIGH, LOW, and refused, since the start.
pub(crate) static SET: [AtomicU64; 3] = [AtomicU64::new(0), AtomicU64::new(0), AtomicU64::new(0)];

/// Gives the new host texture `texture` its priority: `target` when the card writes it (render
/// target, depth, unordered access).
pub(crate) fn texture(device: &ID3D12Device, texture: &ID3D12Resource, target: bool) {
    let mode = mode();
    if mode == 0 || (mode == 2 && !target) {
        return;
    }
    let priority = if target { D3D12_RESIDENCY_PRIORITY_HIGH } else { D3D12_RESIDENCY_PRIORITY_LOW };
    let (Ok(device), Ok(pageable)) = (device.cast::<ID3D12Device1>(), texture.cast::<ID3D12Pageable>()) else {
        SET[2].fetch_add(1, Ordering::Relaxed);
        return;
    };
    let objects = [Some(pageable)];
    // SAFETY: one live pageable object and one priority, as counted.
    match unsafe { device.SetResidencyPriority(1, objects.as_ptr(), &priority) } {
        Ok(()) => {
            let n = SET[usize::from(!target)].fetch_add(1, Ordering::Relaxed) + 1;
            if n.is_power_of_two() && n >= 1024 {
                tracing::info!(
                    high = SET[0].load(Ordering::Relaxed),
                    low = SET[1].load(Ordering::Relaxed),
                    refused = SET[2].load(Ordering::Relaxed),
                    "host texture residency priorities set"
                );
            }
        }
        Err(e) => {
            if SET[2].fetch_add(1, Ordering::Relaxed) == 0 {
                tracing::warn!(error = %e, "a residency priority was refused (said once)");
            }
        }
    }
}
