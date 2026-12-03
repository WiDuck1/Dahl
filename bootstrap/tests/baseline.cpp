using u32 = __UINT32_TYPE__;
using usize = __SIZE_TYPE__;
using u8 = __UINT8_TYPE__;

template<class T>
struct Slice {
    T* data;
    usize length;
    T& operator[](usize index) const {
        if (index >= length) __builtin_trap();
        return data[index];
    }
};

extern "C" u32 cpp_integerMix(u32 value, u32 salt) {
    return value * 1664525u + salt;
}

extern "C" u32 cpp_healthAfterHit(u32 health, u32 damage) {
    return damage >= health ? 0 : health - damage;
}

extern "C" u32 cpp_readCell(const u32* values, usize length, usize index) {
    return Slice<const u32>{values, length}[index];
}

extern "C" u32 cpp_sumWrap(const u32* values, usize length) {
    const Slice<const u32> slice{values, length};
    u32 sum = 0;
    for (usize i = 0; i < slice.length; ++i) sum += slice[i];
    return sum;
}

extern "C" u8 cpp_translate(float* values, usize length, float delta) {
    const Slice<float> slice{values, length};
    for (usize i = 0; i < slice.length; ++i) slice[i] += delta;
    return 0;
}
