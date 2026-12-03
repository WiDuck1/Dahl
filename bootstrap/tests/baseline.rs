#![no_std]

#[no_mangle]
pub extern "C" fn rust_integerMix(value: u32, salt: u32) -> u32 {
    value.wrapping_mul(1664525).wrapping_add(salt)
}

#[no_mangle]
pub extern "C" fn rust_healthAfterHit(health: u32, damage: u32) -> u32 {
    health.saturating_sub(damage)
}

#[no_mangle]
pub unsafe extern "C" fn rust_readCell(values: *const u32, length: usize, index: usize) -> u32 {
    if index >= length {
        core::arch::asm!("ud2", options(noreturn, nomem, nostack));
    }
    *values.add(index)
}

#[no_mangle]
pub unsafe extern "C" fn rust_sumWrap(values: *const u32, length: usize) -> u32 {
    let values = core::slice::from_raw_parts(values, length);
    let mut sum = 0u32;
    let mut i = 0usize;
    while i < values.len() {
        sum = sum.wrapping_add(values[i]);
        i += 1;
    }
    sum
}

#[no_mangle]
pub unsafe extern "C" fn rust_translate(values: *mut f32, length: usize, delta: f32) -> u8 {
    let values = core::slice::from_raw_parts_mut(values, length);
    let mut i = 0usize;
    while i < values.len() {
        values[i] += delta;
        i += 1;
    }
    0
}
