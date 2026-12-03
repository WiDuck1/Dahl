typedef __UINT32_TYPE__ u32;
typedef __SIZE_TYPE__ usize;
typedef __UINT8_TYPE__ u8;

u32 c_integerMix(u32 value, u32 salt) { return value * 1664525u + salt; }

u32 c_healthAfterHit(u32 health, u32 damage) {
    return damage >= health ? 0 : health - damage;
}

u32 c_readCell(const u32 *values, usize length, usize index) {
    if (index >= length) __builtin_trap();
    return values[index];
}

u32 c_sumWrap(const u32 *values, usize length) {
    u32 sum = 0;
    for (usize i = 0; i < length; ++i) sum += values[i];
    return sum;
}

u8 c_translate(float *values, usize length, float delta) {
    for (usize i = 0; i < length; ++i) values[i] += delta;
    return 0;
}
