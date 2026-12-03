/* File, process, byte I/O, and scratch-memory services for the Dahl compiler. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#include <stdbool.h>
#include <stdint.h>

extern int32_t dahl_m0_bootstrapCompile(void);
extern bool dahl_parse_float(const unsigned char *source, size_t len, int32_t flags, uint64_t *bits);
extern void *memcpy(void *destination, const void *source, size_t bytes);
extern void *memset(void *destination, int byte, size_t bytes);
extern int memcmp(const void *first, const void *second, size_t bytes);

static unsigned char *source;
static int32_t source_size;
static const char *source_name;
static const char *selected_target;
static bool package_input;
static bool library_target;
static int32_t input_path;
static int32_t *scratch;
static size_t scratch_size;
static HANDLE output;
static unsigned char output_buffer[65536];
static size_t output_pending;
static char temporary[MAX_PATH];
static char object_path[MAX_PATH];
static char archive_path[MAX_PATH];
static int32_t compiler_mode;

struct path_entry { char name[MAX_PATH]; int32_t start, length; };
static struct path_entry *paths;
static int32_t path_count;

static size_t name_length(const char *name) {
    size_t size = 0;
    while (name[size]) ++size;
    return size;
}

static const char *last_byte(const char *name, char byte) {
    const char *result = NULL;
    for (; *name; ++name) if (*name == byte) result = name;
    return result;
}

static int ascii_lower(unsigned char byte) {
    return byte >= 'A' && byte <= 'Z' ? byte + ('a' - 'A') : byte;
}

static bool equal_names(const char *first, const char *second, bool folded) {
    while (*first && *second) {
        if (folded ? ascii_lower(*first) != ascii_lower(*second) : *first != *second) return false;
        ++first;
        ++second;
    }
    return *first == *second;
}

static bool prefix_folded(const char *prefix, const char *value, size_t size) {
    for (size_t i = 0; i < size; ++i) {
        if (!value[i] || ascii_lower(prefix[i]) != ascii_lower(value[i])) return false;
    }
    return true;
}

static void *allocate(size_t bytes) { return HeapAlloc(GetProcessHeap(), 0, bytes); }

static void *resize(void *memory, size_t bytes) {
    return memory ? HeapReAlloc(GetProcessHeap(), 0, memory, bytes) : allocate(bytes);
}

static void release(void *memory) {
    if (memory) HeapFree(GetProcessHeap(), 0, memory);
}

static bool write_bytes(HANDLE handle, const void *bytes, size_t size) {
    const unsigned char *cursor = bytes;
    while (size) {
        DWORD written;
        DWORD chunk = size > 1048576 ? 1048576 : (DWORD)size;
        if (!WriteFile(handle, cursor, chunk, &written, NULL) || !written) return false;
        cursor += written;
        size -= written;
    }
    return true;
}

static bool write_name(HANDLE handle, const char *name) {
    return write_bytes(handle, name, name_length(name));
}

static size_t integer_bytes(char bytes[12], int32_t value) {
    size_t start = 12;
    uint32_t magnitude = value < 0 ? 0u - (uint32_t)value : (uint32_t)value;
    do {
        bytes[--start] = (char)('0' + magnitude % 10);
        magnitude /= 10;
    } while (magnitude);
    if (value < 0) bytes[--start] = '-';
    return start;
}

static bool write_integer(HANDLE handle, int32_t value) {
    char bytes[12];
    size_t start = integer_bytes(bytes, value);
    return write_bytes(handle, bytes + start, sizeof bytes - start);
}

static void cleanup(void) {
    if (output) CloseHandle(output);
    if (*temporary) DeleteFileA(temporary);
    if (*object_path) DeleteFileA(object_path);
    if (*archive_path) DeleteFileA(archive_path);
    release(source);
    release(scratch);
    release(paths);
}

static _Noreturn void error(const char *message) {
    HANDLE diagnostic = GetStdHandle(STD_ERROR_HANDLE);
    write_name(diagnostic, "dahlc-native: ");
    write_name(diagnostic, message);
    write_name(diagnostic, "\n");
    cleanup();
    ExitProcess(1);
}

int32_t dahl_boot_byte(int32_t index) {
    if (index < 0 || index >= source_size || source[index] == 255) return -1;
    return source[index];
}

static bool valid_span(int32_t start, int32_t len) {
    return start >= 0 && len >= 0 && start <= source_size && len <= source_size - start;
}

bool dahl_boot_equal(int32_t start, int32_t len, const unsigned char *needle, size_t size) {
    return valid_span(start, len) && (size_t)len == size && memcmp(source + start, needle, size) == 0;
}

bool dahl_boot_same(int32_t a, int32_t b, int32_t len) {
    return valid_span(a, len) && valid_span(b, len) && memcmp(source + a, source + b, (size_t)len) == 0;
}

uint8_t dahl_boot_write(const unsigned char *text, size_t size) {
    if (size > sizeof output_buffer - output_pending) {
        if (!write_bytes(output, output_buffer, output_pending)) error("write failed");
        output_pending = 0;
    }
    if (size > sizeof output_buffer) {
        if (!write_bytes(output, text, size)) error("write failed");
    } else {
        memcpy(output_buffer + output_pending, text, size);
        output_pending += size;
    }
    return 0;
}

uint8_t dahl_boot_number(int32_t value) {
    char bytes[12];
    size_t start = integer_bytes(bytes, value);
    return dahl_boot_write((const unsigned char *)bytes + start, sizeof bytes - start);
}

uint8_t dahl_boot_span(int32_t start, int32_t len) {
    if (!valid_span(start, len)) error("internal source span is out of range");
    return dahl_boot_write(source + start, (size_t)len);
}

uint8_t dahl_boot_fail(int32_t at, const unsigned char *message, size_t size) {
    unsigned line = 1, column = 1;
    int32_t file_start = 0;
    const char *file = source_name;
    for (int32_t id = 1; id <= path_count; ++id) {
        struct path_entry *entry = &paths[id];
        if (entry->start >= 0 && at >= entry->start && at - entry->start <= entry->length) {
            file = entry->name;
            file_start = entry->start;
            break;
        }
    }
    for (int32_t i = file_start; i < at && i < source_size; ++i) {
        if (source[i] == '\n') { ++line; column = 1; }
        else ++column;
    }
    HANDLE diagnostic = GetStdHandle(STD_ERROR_HANDLE);
    write_name(diagnostic, file);
    write_name(diagnostic, ":");
    write_integer(diagnostic, (int32_t)line);
    write_name(diagnostic, ":");
    write_integer(diagnostic, (int32_t)column);
    write_name(diagnostic, ": error: ");
    write_bytes(diagnostic, message, size);
    write_name(diagnostic, "\n");
    cleanup();
    ExitProcess(1);
}

uint8_t dahl_boot_float(int32_t start, int32_t len, int32_t flags) {
    if (!valid_span(start, len)) error("internal floating literal span is out of range");
    uint64_t bits;
    if (!dahl_parse_float(source + start, (size_t)len, flags, &bits)) {
        static const unsigned char message[] = "invalid or out-of-range floating literal";
        return dahl_boot_fail(start, message, sizeof message - 1);
    }
    static const char digits[] = "0123456789ABCDEF";
    char spelling[18] = {'0', 'x'};
    for (int i = 17; i >= 2; --i) {
        spelling[i] = digits[bits & 15];
        bits >>= 4;
    }
    return dahl_boot_write((const unsigned char *)spelling, sizeof spelling);
}

int32_t dahl_boot_get(int32_t index) {
    if (index < 0) error("internal scratch address is negative");
    return (size_t)index < scratch_size ? scratch[index] : 0;
}

uint8_t dahl_boot_set(int32_t index, int32_t value) {
    if (index < 0) error("internal scratch address is negative");
    if ((size_t)index >= scratch_size) {
        size_t cap = scratch_size ? scratch_size : 4096;
        while ((size_t)index >= cap) cap *= 2;
        int32_t *replacement = resize(scratch, cap * sizeof *scratch);
        if (!replacement) error("out of compiler scratch memory");
        memset(replacement + scratch_size, 0, (cap - scratch_size) * sizeof *scratch);
        scratch = replacement;
        scratch_size = cap;
    }
    scratch[index] = value;
    return 0;
}

int32_t dahl_boot_mode(void) { return compiler_mode; }

static struct path_entry *path(int32_t id) {
    if (id <= 0 || id > path_count) error("internal path handle is invalid");
    return &paths[id];
}

static int32_t intern_path(const char *path_name) {
    char absolute[MAX_PATH];
    DWORD length = GetFullPathNameA(path_name, MAX_PATH, absolute, NULL);
    if (!length || length >= MAX_PATH) error("source path is too long");
    for (int32_t i = 1; i <= path_count; ++i)
        if (equal_names(paths[i].name, absolute, true)) return i;
    if (path_count == 4096) error("too many source paths");
    if (!paths) {
        paths = HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, 4097 * sizeof *paths);
        if (!paths) error("out of compiler scratch memory");
    }
    struct path_entry *entry = &paths[++path_count];
    memcpy(entry->name, absolute, length + 1);
    entry->start = -1;
    return path_count;
}

static int32_t read_source(int32_t id) {
    struct path_entry *entry = path(id);
    if (entry->start >= 0) return entry->start;
    HANDLE file = CreateFileA(entry->name, GENERIC_READ, FILE_SHARE_READ, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (file == INVALID_HANDLE_VALUE) return -1;
    LARGE_INTEGER length;
    if (!GetFileSizeEx(file, &length) || length.QuadPart < 0 ||
        length.QuadPart > 32 * 1024 * 1024 - source_size - 1) error("source input is too large");
    int32_t start = source_size;
    source_size += (int32_t)length.QuadPart + 1;
    unsigned char *next = resize(source, (size_t)source_size);
    if (!next) error("out of compiler scratch memory");
    source = next;
    for (DWORD read = 0; read < (DWORD)length.QuadPart;) {
        DWORD chunk;
        if (!ReadFile(file, source + start + read, (DWORD)length.QuadPart - read, &chunk, NULL) || !chunk)
            error("could not read source file");
        read += chunk;
    }
    for (int32_t i = start; i < source_size - 1; ++i)
        if (source[i] == 255) error("invalid byte in UTF-8 source");
    source[source_size - 1] = 255;
    entry->start = start;
    entry->length = (int32_t)length.QuadPart;
    CloseHandle(file);
    return start;
}

static int32_t join_path(int32_t id, const char *suffix, size_t size, bool separator) {
    const char *base = path(id)->name;
    size_t prefix = name_length(base);
    char combined[MAX_PATH];
    if (!size || prefix + size + 2 > sizeof combined) error("invalid or overlong relative path");
    if (separator) {
        if (suffix[0] == '\\' || suffix[0] == '/') error("expected a relative source path");
        for (size_t i = 0; i < size; ++i)
            if (suffix[i] == ':' || !suffix[i]) error("expected a relative source path");
    }
    memcpy(combined, base, prefix);
    if (separator && combined[prefix - 1] != '\\') combined[prefix++] = '\\';
    memcpy(combined + prefix, suffix, size);
    combined[prefix + size] = '\0';
    return intern_path(combined);
}

int32_t dahl_boot_file(int32_t operation, int32_t a, int32_t b, int32_t c) {
    if (operation == 0) return package_input ? input_path : 0;
    if (operation == 1) return read_source(a);
    if (operation == 2 || operation == 6) {
        char value[MAX_PATH];
        const char *name = path(a)->name;
        memcpy(value, name, name_length(name) + 1);
        char *last = (char *)last_byte(value, '\\');
        if (!last) error("source path has no parent");
        if (operation == 2) {
            char *end = last == value + 2 ? last + 1 : last;
            *end = '\0';
        } else {
            char *end = (char *)last_byte(last, '.');
            if (end) *end = '\0';
        }
        return intern_path(value);
    }
    if (operation == 3) {
        if (!valid_span(b, c)) error("internal path span is out of range");
        return join_path(a, (char *)source + b, (size_t)c, true);
    }
    if (operation == 4) return join_path(a, ".dahl", 5, false);
    if (operation == 5) return join_path(a, "package.toml", 12, true);
    if (operation == 7) {
        const char *dir = path(a)->name;
        const char *file = path(b)->name;
        size_t length = name_length(dir);
        return prefix_folded(dir, file, length) && (dir[length - 1] == '\\' || file[length] == '\\');
    }
    if (operation == 8) {
        if (!selected_target) return 1;
        return valid_span(a, b) && (size_t)b == name_length(selected_target) && !memcmp(source + a, selected_target, (size_t)b);
    }
    if (operation == 9) return library_target;
    if (operation == 10) return input_path;
    if (operation == 11) return selected_target != NULL;
    if (operation == 12) {
        const char *name = path(a)->name;
        const char *ext = last_byte(name, '.');
        return ext && equal_names(ext, ".dahl", false);
    }
    if (operation == 13) {
        library_target = a != 0;
        return 0;
    }
    error("unknown filesystem primitive");
    return -1;
}

static void temp_next_to(const char *destination, char *path) {
    char absolute[MAX_PATH], *name;
    DWORD size = GetFullPathNameA(destination, MAX_PATH, absolute, &name);
    if (!size || size >= MAX_PATH || !name) error("destination path is too long");
    *name = '\0';
    if (!GetTempFileNameA(absolute, "dhc", 0, path)) error("could not create an output temporary");
}

static bool is_zig(const char *path) {
    const char *name = path;
    for (const char *p = path; *p; ++p) if (*p == '\\' || *p == '/') name = p + 1;
    return equal_names(name, "zig", true) || equal_names(name, "zig.exe", true);
}

static void run_tool(const char *const *args) {
    size_t capacity = 1;
    for (size_t i = 0; args[i]; ++i) capacity += 2 * name_length(args[i]) + 3;
    char *command = allocate(capacity);
    if (!command) error("out of compiler scratch memory");
    char *out = command;
    for (size_t i = 0; args[i]; ++i) {
        if (i) *out++ = ' ';
        *out++ = '"';
        const char *p = args[i];
        while (*p) {
            size_t slashes = 0;
            while (*p == '\\') { ++slashes; ++p; }
            if (*p == '"' || !*p) slashes *= 2;
            while (slashes--) *out++ = '\\';
            if (*p == '"') *out++ = '\\';
            if (*p) *out++ = *p++;
        }
        *out++ = '"';
    }
    *out = '\0';
    STARTUPINFOA startup = {.cb = sizeof startup};
    PROCESS_INFORMATION process;
    BOOL created = CreateProcessA(NULL, command, NULL, NULL, TRUE, 0, NULL, NULL, &startup, &process);
    release(command);
    if (!created) error("could not start the LLVM tool or linker");
    DWORD status = 1;
    bool finished = WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0 && GetExitCodeProcess(process.hProcess, &status);
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
    if (!finished || status) error("LLVM tool or linker failed");
}

static const char *tool_path(const char *variable, char value[MAX_PATH], const char *fallback) {
    DWORD size = GetEnvironmentVariableA(variable, value, MAX_PATH);
    if (size >= MAX_PATH) error("tool path is too long");
    return size ? value : fallback;
}

static void llvm(const char *input, const char *dest, const char *mode, const char *opt) {
    char path_buffer[MAX_PATH];
    const char *cc = tool_path("DAHL_CC", path_buffer, "clang");
    bool text = equal_names(mode, "optimized-llvm", false);
    bool asm_output = equal_names(mode, "asm", false);
    if (is_zig(cc)) {
        const char *args[20] = {cc, "-cc1", "-triple", "x86_64-unknown-windows-gnu", "-target-cpu", "x86-64",
                                "-x", "ir", opt, text ? "-emit-llvm" : asm_output ? "-S" : "-emit-obj", input, "-o", dest};
        if (opt[2] >= '2') {
            args[13] = "-vectorize-loops";
            args[14] = "-vectorize-slp";
        }
        run_tool(args);
    } else {
        const char *args[] = {cc, "-target", "x86_64-unknown-windows-gnu", "-march=x86-64", "-x", "ir", opt,
                              text || asm_output ? "-S" : "-c", input, "-o", dest, text ? "-emit-llvm" : NULL, NULL};
        run_tool(args);
    }
}

static void usage(DWORD stream) {
    write_name(GetStdHandle(stream), "usage: dahlc-native build SOURCE.dahl|PACKAGE -o FILE [--target NAME|--library] [--emit llvm|optimized-llvm|asm|object|native] [--opt 0|1|2|3]\n");
}

static bool runtime_path(char path[MAX_PATH]) {
    DWORD size = GetModuleFileNameA(NULL, path, MAX_PATH);
    if (!size || size >= MAX_PATH) error("could not locate the compiler directory");
    char *slash = (char *)last_byte(path, '\\');
    static const char archive[] = "dahl-runtime.a";
    if (!slash || (size_t)(slash + 1 - path) + sizeof archive > MAX_PATH) error("runtime path is too long");
    memcpy(slash + 1, archive, sizeof archive);
    DWORD flags = GetFileAttributesA(path);
    return flags != INVALID_FILE_ATTRIBUTES && !(flags & FILE_ATTRIBUTE_DIRECTORY);
}

static int compile_command(int argc, char **argv) {
    if (argc == 2 && equal_names(argv[1], "--help", false)) { usage(STD_OUTPUT_HANDLE); return 0; }
    if (argc < 5 || !equal_names(argv[1], "build", false)) { usage(STD_ERROR_HANDLE); return 1; }
    source_name = argv[2];
    const char *suffix = last_byte(source_name, '.');
    DWORD attributes = GetFileAttributesA(source_name);
    bool directory_input = attributes != INVALID_FILE_ATTRIBUTES && (attributes & FILE_ATTRIBUTE_DIRECTORY);
    package_input = directory_input || (suffix && equal_names(suffix, ".toml", false));
    if (!package_input && (!suffix || !equal_names(suffix, ".dahl", false))) error("expected a .dahl source file or package");
    const char *dest = NULL, *mode = "native";
    char optimization[] = "-O2";
    for (int i = 3; i < argc; ++i) {
        const char *arg = argv[i];
        if (equal_names(arg, "--compiler-source", false)) compiler_mode = 1;
        else if (equal_names(arg, "--platform-source", false)) compiler_mode = 2;
        else if (equal_names(arg, "--library", false)) library_target = true;
        else if (equal_names(arg, "--target", false) && ++i < argc) selected_target = argv[i];
        else if (equal_names(arg, "-o", false) && ++i < argc) dest = argv[i];
        else if (equal_names(arg, "--emit", false) && ++i < argc) mode = argv[i];
        else if (equal_names(arg, "--opt", false) && ++i < argc && name_length(argv[i]) == 1 && argv[i][0] >= '0' && argv[i][0] <= '3')
            optimization[2] = argv[i][0];
        else { usage(STD_ERROR_HANDLE); return 1; }
    }
    bool direct_ir = equal_names(mode, "llvm", false);
    bool native = equal_names(mode, "native", false);
    if (!dest || (!direct_ir && !equal_names(mode, "optimized-llvm", false) && !equal_names(mode, "object", false) &&
                  !equal_names(mode, "asm", false) && !native))
        error("expected an output file and a valid emission mode");
    if (compiler_mode && native) error("compile platform or compiler source to an object");
    if (selected_target && (!package_input || library_target))
        error("select a package executable or library");
    input_path = intern_path(source_name);
    if (directory_input) input_path = dahl_boot_file(5, input_path, 0, 0);
    if (read_source(input_path) < 0) error("could not open input");
    temp_next_to(dest, temporary);
    output = CreateFileA(temporary, GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    if (output == INVALID_HANDLE_VALUE) {
        output = NULL;
        error("could not open output temporary");
    }
    int status = dahl_m0_bootstrapCompile();
    if (!write_bytes(output, output_buffer, output_pending)) error("write failed");
    BOOL closed = CloseHandle(output);
    output = NULL;
    if (status || !closed) return 1;
    if (direct_ir) {
        if (!MoveFileExA(temporary, dest, MOVEFILE_REPLACE_EXISTING | MOVEFILE_COPY_ALLOWED)) error("could not publish LLVM IR");
    } else if (native) {
        temp_next_to(dest, object_path);
        llvm(temporary, object_path, "object", optimization);
        if (library_target) {
            char archiver_buffer[MAX_PATH];
            const char *archiver = tool_path("DAHL_AR", archiver_buffer, "gcc-ar");
            temp_next_to(dest, archive_path);
            if (!DeleteFileA(archive_path)) error("could not prepare the archive temporary");
            const char *args[] = {archiver, "rcs", archive_path, object_path, NULL};
            run_tool(args);
            if (!MoveFileExA(archive_path, dest, MOVEFILE_REPLACE_EXISTING | MOVEFILE_COPY_ALLOWED)) error("could not publish library archive");
            return 0;
        }
        char linker_buffer[MAX_PATH];
        const char *ld = tool_path("DAHL_LD", linker_buffer, "gcc");
        char runtime[MAX_PATH];
        if (!runtime_path(runtime)) error("missing dahl-runtime.a beside the compiler");
        const char *args[] = {ld, "-nostdlib", "-Wl,-u,dahl_program_start", "-Wl,--entry,dahl_program_start",
                              "-Wl,--subsystem,console", object_path, runtime, "-lkernel32", "-lgcc", "-o", dest, NULL};
        run_tool(args);
    } else llvm(temporary, dest, mode, optimization);
    return 0;
}

void dahl_compiler_start(void) {
    int argc;
    LPWSTR *wide = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (!wide) error("could not read command line");
    char **args = allocate(((size_t)argc + 1) * sizeof *args);
    if (!args) error("out of command line memory");
    for (int i = 0; i < argc; ++i) {
        int size = WideCharToMultiByte(CP_ACP, 0, wide[i], -1, NULL, 0, NULL, NULL);
        if (!size) error("could not decode command line");
        args[i] = allocate((size_t)size);
        if (!args[i]) error("out of command line memory");
        if (!WideCharToMultiByte(CP_ACP, 0, wide[i], -1, args[i], size, NULL, NULL))
            error("could not decode command line");
    }
    LocalFree(wide);
    args[argc] = NULL;
    int status = compile_command(argc, args);
    cleanup();
    for (int i = 0; i < argc; ++i) release(args[i]);
    release(args);
    ExitProcess((UINT)status);
}
