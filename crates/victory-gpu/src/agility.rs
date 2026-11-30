//! Microsoft's DirectX 12 Agility SDK runtime, when it is beside the
//! executable (`D3D12\D3D12Core.dll`), for the host device only.
//!
//! Windows 10's own Direct3D 12 refuses the title's root signatures that
//! index views and samplers straight from the heap (flags 0xc00,
//! "Unsupported bit-flag set"): their pipelines were not made and the title
//! stopped at frame 72 (RTX 5070, Windows 10 22H2, 30 Nov). The runtime of
//! SDK [`VERSION`] knows them.
//!
//! It is asked for through a device factory
//! (`ID3D12SDKConfiguration1::CreateDeviceFactory`, no developer mode
//! needed), not through exported `D3D12SDKVersion` / `D3D12SDKPath`: with
//! those, Windows refused every device of the process when the file was
//! missing ("The D3D12 SDK version configuration of the host exe is
//! invalid", 0x887E0003, on Windows 11 too). Here a missing file, an older
//! Windows or a failed factory leaves the device to Windows' own runtime,
//! as before. `VICTORY_AGILITY=0` never uses the file.
//!
//! The root signatures of a device made by the factory are serialized by its
//! runtime as well ([`configuration`]): Windows' own serializer is the one
//! that refuses the flags.

use std::sync::OnceLock;

use windows::Win32::Graphics::Direct3D::D3D_FEATURE_LEVEL;
use windows::Win32::Graphics::Direct3D12::{
    CLSID_D3D12SDKConfiguration, D3D12CreateDevice, D3D12GetInterface, ID3D12Device, ID3D12DeviceConfiguration,
    ID3D12DeviceFactory, ID3D12SDKConfiguration1,
};
use windows::core::{IUnknown, PCSTR};

/// The Agility SDK version the runtime beside the executable has (the
/// launcher puts 1.620.2 there; a newer one also serves).
pub(crate) const VERSION: u32 = 620;

/// The device factory of the runtime beside the executable, made once;
/// `None` when the file is not there, `VICTORY_AGILITY=0`, or Windows could
/// not make it (each said once).
fn factory() -> Option<&'static ID3D12DeviceFactory> {
    static FACTORY: OnceLock<Option<ID3D12DeviceFactory>> = OnceLock::new();
    FACTORY
        .get_or_init(|| {
            if std::env::var_os("VICTORY_AGILITY").is_some_and(|v| v == "0") {
                tracing::info!("DirectX 12 runtime beside the executable not used (VICTORY_AGILITY=0)");
                return None;
            }
            let dir = std::env::current_exe().ok()?.parent()?.join("D3D12");
            if !dir.join("D3D12Core.dll").is_file() {
                tracing::info!(
                    folder = %dir.display(),
                    "no DirectX 12 runtime beside the executable (D3D12\\D3D12Core.dll): Windows' own is used"
                );
                return None;
            }
            // The path as the factory takes it: narrow, with a trailing separator.
            let path = format!("{}\\\0", dir.display());
            // SAFETY: plain COM calls; the path is NUL-terminated and lives
            // across the call.
            let made = unsafe {
                let mut config: Option<ID3D12SDKConfiguration1> = None;
                D3D12GetInterface(&CLSID_D3D12SDKConfiguration, &mut config).and_then(|()| {
                    let config = config.ok_or_else(windows::core::Error::empty)?;
                    config.CreateDeviceFactory::<_, ID3D12DeviceFactory>(VERSION, PCSTR(path.as_ptr()))
                })
            };
            match made {
                Ok(factory) => {
                    tracing::info!(version = VERSION, folder = %dir.display(), "DirectX 12 runtime beside the executable used for the host device");
                    Some(factory)
                }
                Err(e) => {
                    tracing::warn!(error = %e, folder = %dir.display(), "the DirectX 12 runtime beside the executable could not be used: Windows' own is used");
                    None
                }
            }
        })
        .as_ref()
}

/// The host device: from the runtime beside the executable when there is
/// one ([`factory`]), else from Windows' own; `adapter` `None` is the
/// default adapter.
pub(crate) fn create_device(adapter: Option<&IUnknown>, level: D3D_FEATURE_LEVEL) -> windows::core::Result<ID3D12Device> {
    let mut device: Option<ID3D12Device> = None;
    if let Some(factory) = factory() {
        // SAFETY: plain COM call with a valid out pointer.
        match unsafe { factory.CreateDevice(adapter, level, &mut device) } {
            Ok(()) if device.is_some() => {
                FROM_FACTORY.set(true).ok();
                return device.ok_or_else(windows::core::Error::empty);
            }
            Ok(()) => tracing::warn!("the DirectX 12 runtime beside the executable made no device: Windows' own is used"),
            Err(e) => tracing::warn!(error = %e, "the DirectX 12 runtime beside the executable made no device: Windows' own is used"),
        }
        device = None;
    }
    // SAFETY: plain COM call with a valid out pointer.
    unsafe { D3D12CreateDevice(adapter, level, &mut device)? };
    device.ok_or_else(windows::core::Error::empty)
}

/// Whether the host device came from the runtime beside the executable.
static FROM_FACTORY: OnceLock<bool> = OnceLock::new();

/// The configuration of the host device when it came from the runtime beside
/// the executable: its serializer and deserializer are that runtime's. `None`
/// with Windows' own runtime (its global functions serve then).
pub(crate) fn configuration() -> Option<ID3D12DeviceConfiguration> {
    // The device first: a title may serialize before anything made it.
    let host = crate::host::host()?;
    if !FROM_FACTORY.get().copied().unwrap_or(false) {
        return None;
    }
    windows::core::Interface::cast::<ID3D12DeviceConfiguration>(&host.device).ok()
}
