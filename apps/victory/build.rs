//! Exports the DirectX 12 Agility SDK's two symbols from the executable
//! (`D3D12SDKVersion`, `D3D12SDKPath` in `src/main.rs`): Windows looks for
//! them in the process's executable before it loads its Direct3D 12 runtime.
fn main() {
    if std::env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc") {
        println!("cargo:rustc-link-arg-bins=/EXPORT:D3D12SDKVersion,DATA");
        println!("cargo:rustc-link-arg-bins=/EXPORT:D3D12SDKPath,DATA");
    }
    println!("cargo:rerun-if-changed=build.rs");
}
