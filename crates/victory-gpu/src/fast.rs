//! A cheap hash for maps and sets on the paths every draw and every step of
//! a submission takes. The standard library's SipHash resists keys chosen
//! by an attacker; ours are our own (shader hashes, addresses, slots). In
//! the thread profile of 30 Nov SipHash took ~3.6 ms a frame over all
//! threads, ~2.4 of it in the skin-bake lookup every draw makes
//! (`draw::bake_tables`, keyed by a shader hash string). (The idea after
//! Whiplash's `fast.rs`; this is the usual multiply-and-rotate hash.)

use std::hash::{BuildHasherDefault, Hasher};

const K: u64 = 0x517c_c1b7_2722_0a95;

#[derive(Default, Clone, Copy)]
pub(crate) struct Fx(u64);

impl Fx {
    #[inline]
    fn add(&mut self, word: u64) {
        self.0 = (self.0.rotate_left(5) ^ word).wrapping_mul(K);
    }
}

impl Hasher for Fx {
    #[inline]
    fn finish(&self) -> u64 {
        // One more mix so that the high bits (hashbrown's control bytes)
        // depend on every word.
        (self.0 ^ (self.0 >> 29)).wrapping_mul(K)
    }
    #[inline]
    fn write(&mut self, bytes: &[u8]) {
        let mut chunks = bytes.chunks_exact(8);
        for c in &mut chunks {
            self.add(u64::from_le_bytes(c.try_into().unwrap_or([0; 8])));
        }
        let rest = chunks.remainder();
        if !rest.is_empty() {
            let mut last = [0u8; 8];
            last[..rest.len()].copy_from_slice(rest);
            self.add(u64::from_le_bytes(last) ^ ((rest.len() as u64) << 56));
        }
    }
    #[inline]
    fn write_u8(&mut self, n: u8) {
        self.add(u64::from(n));
    }
    #[inline]
    fn write_u32(&mut self, n: u32) {
        self.add(u64::from(n));
    }
    #[inline]
    fn write_u64(&mut self, n: u64) {
        self.add(n);
    }
    #[inline]
    fn write_usize(&mut self, n: usize) {
        self.add(n as u64);
    }
}

pub(crate) type Build = BuildHasherDefault<Fx>;
pub(crate) type Map<K, V> = std::collections::HashMap<K, V, Build>;
pub(crate) type Set<K> = std::collections::HashSet<K, Build>;

#[cfg(test)]
mod tests {
    use super::*;
    use std::hash::{BuildHasher, Hash};

    fn h<T: Hash>(t: &T) -> u64 {
        Build::default().hash_one(t)
    }

    #[test]
    fn different_keys_hash_apart_and_maps_work() {
        assert_ne!(h(&"c0a7fe77b1862e10"), h(&"0d1575a396dfe513"));
        assert_ne!(h(&(1usize, 2usize)), h(&(2usize, 1usize)));
        assert_ne!(h(&"ab"), h(&"ab\0"));
        let mut m: Map<String, u32> = Map::default();
        for i in 0..1000u32 {
            m.insert(format!("{i:016x}"), i);
        }
        assert!((0..1000u32).all(|i| m[&format!("{i:016x}")] == i));
    }
}
