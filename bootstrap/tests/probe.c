#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#define DECLARE(prefix) \
    uint32_t prefix##_integerMix(uint32_t, uint32_t); \
    uint32_t prefix##_healthAfterHit(uint32_t, uint32_t); \
    uint32_t prefix##_readCell(const uint32_t *, size_t, size_t); \
    uint32_t prefix##_sumWrap(const uint32_t *, size_t); \
    uint8_t prefix##_translate(float *, size_t, float)

DECLARE(dahl_m0);
DECLARE(c);
DECLARE(cpp);
DECLARE(rust);

struct implementations {
    const char *language;
    uint32_t (*mix)(uint32_t, uint32_t);
    uint32_t (*health)(uint32_t, uint32_t);
    uint32_t (*cell)(const uint32_t *, size_t, size_t);
    uint32_t (*sum)(const uint32_t *, size_t);
    uint8_t (*translate)(float *, size_t, float);
};

#define METHODS(label, prefix) { label, prefix##_integerMix, prefix##_healthAfterHit, \
                                prefix##_readCell, prefix##_sumWrap, prefix##_translate }
static const struct implementations compilers[] = {
    METHODS("Dahl", dahl_m0), METHODS("C", c), METHODS("C++", cpp), METHODS("Rust", rust),
};
static volatile uint32_t keep_sum;
static volatile float keep_float;

static int correctness(void) {
    uint32_t input[519], rng = 1;
    float input_f[519], result[519];
    for (size_t i = 0; i < 519; ++i) {
        rng = rng * 1664525u + 1013904223u;
        input[i] = rng;
        input_f[i] = (float)(int32_t)(rng % 200) / 16.0f;
    }
    const size_t lengths[] = {0, 1, 2, 3, 7, 8, 13, 15, 16, 17, 31, 33, 127, 128, 131, 519};
    for (size_t l = 0; l < sizeof lengths / sizeof lengths[0]; ++l) {
        size_t length = lengths[l];
        uint32_t expected_sum = 0;
        for (size_t i = 0; i < length; ++i) expected_sum += input[i];
        for (unsigned compiler = 0; compiler < 4; ++compiler) {
            const struct implementations *impl = &compilers[compiler];
            memcpy(result, input_f, sizeof result);
            if (impl->sum(input, length) != expected_sum || impl->translate(result, length, 0.375f) != 0) return 1;
            for (size_t i = 0; i < 519; ++i) {
                float expected = i < length ? input_f[i] + 0.375f : input_f[i];
                if (memcmp(&result[i], &expected, sizeof expected)) return 2;
                if (i < length && impl->cell(input, length, i) != input[i]) return 3;
            }
        }
    }
    for (size_t i = 0; i < 518; ++i) {
        uint32_t a = input[i], b = input[i + 1];
        for (unsigned compiler = 0; compiler < 4; ++compiler) {
            const struct implementations *impl = &compilers[compiler];
            if (impl->mix(a, b) != a * 1664525u + b || impl->health(a, b) != (a > b ? a - b : 0) ||
                impl->health(a, a) != 0 || impl->health(UINT32_MAX, 0) != UINT32_MAX) return 4;
        }
    }
    puts("All four implementations matched on boundary lengths and deterministic input data.");
    return 0;
}

static void timings(void) {
    LARGE_INTEGER frequency, start, end;
    QueryPerformanceFrequency(&frequency);
    enum { length = 4096, passes = 12000 };
    static uint32_t input[length];
    static float samples[length];
    for (size_t i = 0; i < length; ++i) input[i] = (uint32_t)i * 1013904223u;
    for (unsigned round = 0; round < 11; ++round) {
        for (unsigned step = 0; step < 4; ++step) {
            unsigned compiler = (round + step) % 4;
            uint32_t sum = 0;
            QueryPerformanceCounter(&start);
            for (unsigned pass = 0; pass < passes; ++pass) sum ^= compilers[compiler].sum(input, length);
            QueryPerformanceCounter(&end);
            keep_sum = sum;
            double sum_ns = (double)(end.QuadPart - start.QuadPart) * 1e9 / (double)frequency.QuadPart / passes;
            memset(samples, 0, sizeof samples);
            QueryPerformanceCounter(&start);
            for (unsigned pass = 0; pass < passes; ++pass) compilers[compiler].translate(samples, length, 0.375f);
            QueryPerformanceCounter(&end);
            keep_float = samples[length - 1];
            double translate_ns = (double)(end.QuadPart - start.QuadPart) * 1e9 / (double)frequency.QuadPart / passes;
            if (round >= 2) printf("%s %.3f %.3f\n", compilers[compiler].language, sum_ns, translate_ns);
        }
    }
}

int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "bench")) { timings(); return 0; }
    if (argc == 2 && !strcmp(argv[1], "trap")) {
        uint32_t value = 7;
        return (int)dahl_m0_readCell(&value, 1, 1);
    }
    return correctness();
}
