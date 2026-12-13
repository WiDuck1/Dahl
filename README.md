<p align="center">
  <a href="https://widuck1.github.io/Dahl/">
    <img src="assets/dahl-banner-daylight-transparent-title-case.svg" alt="The Dahl programming language, with an illustrated Norwegian fjord" width="482">
  </a>
</p>

<p align="center">
  <a href="https://widuck1.github.io/Dahl/">Website</a> ·
  <a href="dahl-language-spec-0.67.md">Dahl 0.67 language specification</a>
</p>

# Dahl compiler

Dahl is a statically typed, functional-first language for general-purpose native software, including games, simulations, desktop apps, services, and CLI tools. Its functional abstractions are designed to match the performance of equivalent imperative code.

Dahl combines pure functions, inferred or explicit effects, and ownership. Use in-place array updates and persistent worker pools for performance-sensitive work. [Runnable pool example](examples/core-pool.dahl)

The Windows x64 compiler calls the bundled LLVM library directly and passes the resulting object bytes in memory to an incremental linker written in Dahl. The compiler driver, LLVM bindings, program runtime, and startup are also written in Dahl. The portable distribution builds programs without an installed compiler toolchain or Windows SDK.

## Install on Windows x64

Download [dahl-windows-x64.zip](https://github.com/WiDuck1/Dahl/releases/latest/download/dahl-windows-x64.zip), extract it into a writable folder, and open PowerShell there. The ZIP includes everything needed to build and run Dahl programs.

```powershell
.\bin\dahl.ps1 build .\examples\hello.dahl -o .\hello.exe
.\hello.exe
```

The example prints `Health: 70`. Add the extracted `bin` folder to your user `PATH` to invoke `dahl` from other PowerShell directories. Run `dahl --version` to check the active release.

Run the updater from the installation folder.

```powershell
.\updatedahl.ps1
```

The updater downloads the latest release with SHA-256 verification and reuses the installed LLVM toolchain whenever the release uses the same toolchain version. Your installation path and projects stay in place. For script setup and release packaging, see the [Windows release guide](release/README.md).

## Build programs from the source checkout

Set `DAHL_LLVM_TOOLCHAIN` to the absolute path of the portable distribution's `.dahl\toolchains\llvm-20.1.2-1` directory. For development with a compatible custom build, set `DAHL_LLVM_LIBRARY` to the absolute path of its DLL. The override bypasses the object cache. Keep `dahl-runtime.a` beside `dahlc-native.exe` so the compiler can find the Dahl runtime and Windows startup objects.

```powershell
New-Item -ItemType Directory -Force build
.\bin\dahlc-native.exe build examples\hello.dahl -o build\hello.exe
.\build\hello.exe
.\bin\dahlc-native.exe build examples\gameplay.dahl -o build\gameplay.exe
.\bin\dahlc-native.exe build examples\error-handling.dahl -o build\error-handling.exe
.\bin\dahlc-native.exe build examples\bundles -o build\bundles.exe
.\bin\dahlc-native.exe build examples\shared-bundles\cavern --target cavern -o build\cavern.exe
.\bin\dahlc-native.exe build examples\shared-bundles\gameMath --library -o build\gameMath.a
.\bin\dahlc-native.exe build examples\simulation.dahl --library -o build\simulation.a
.\bin\dahlc-native.exe build bootstrap\examples\loops-tuples.dahl -o build\loops-tuples.exe
.\bin\dahlc-native.exe build bootstrap\examples\formatted-strings.dahl -o build\formatted-strings.exe
.\bin\dahlc-native.exe build bootstrap\examples\kernels.dahl --emit optimized-llvm -o build\kernels.ll
```

`main` returns exit status `0` when it reaches the end of its body. Use an explicit return such as `return 1` to exit with a different status.

Dahl reports recoverable failures through `result<T, E>`. Use `match` to handle an error locally, `?` to return it to the caller, or `discard(...)` to dispose of an unused result explicitly. A bare unused result produces a compiler warning. [Runnable example](examples/error-handling.dahl) · [Error handling specification](dahl-language-spec-0.67.md#error-handling)

Use `const name = value` to declare an immutable local. Use `name = value` to introduce a mutable local or update an existing one. [Runnable binding example](examples/bindings.dahl)

Use compound assignment for existing numeric locals, shorter exclusive-borrow spellings such as `ref mut T`, contextual enum cases such as `.ok(value)`, and argument labels on direct calls. [Syntax and evaluation](dahl-language-spec-0.67.md#2-source-syntax-and-evaluation)

Dahl uses `#` for line comments and pairs of `##` for block comments. Use `f"Value: {number:.2f}"` to build a formatted string and `10: u32` to type a numeric literal.

`--emit llvm` writes direct IR without loading the LLVM library. `--emit optimized-llvm`, `--emit object`, and `--emit asm` call LLVM in the compiler process. `--opt 0` keeps optimizations off and `--opt 2` is the default. Both preserve required traps.

Native builds cache LLVM objects and relocated sections beside the requested output. Set `$env:DAHL_LINK_TRACE = '1'` to see how many input objects a build reused, or set `$env:DAHL_CACHE = '0'` to compare against a clean build.

A bundle can use `main.dahl` or `lib.dahl` at its root. Add `bundle.toml` for metadata, custom targets, or local dependencies. Use `import ui.menu as menu` to load `ui/menu.dahl` from the importing bundle's root. Each dependency resolves its own local imports from its own root. [Simple bundle](examples/bundles/main.dahl) · [Bundle with a dependency](examples/shared-bundles/cavern/bundle.toml)

Dahl supports inferred signatures and effects, records, tuples, tagged enums, generics, and callable values. Use `for index in (start, stop):` for an integer range with a step of one, or supply a third argument for a different step. The language also supports array and slice iteration, owned strings and UTF-8 views, shared and exclusive references, indexed views, arena frames, scoped threads, worker pools, mutexes, and async tasks. [Native compiler verification](bootstrap/VERIFICATION.md)

## Make a game with SDL3

Draft 0.67 supports Windows x64 DLL imports with a fixed C signature. Use `foreign` declarations and a small `unsafe` wrapper around native calls. The SDL3 example opens a window, reads movement input, and renders a sprite. Its library also demonstrates file I/O, textures, queued audio, and controllers. [Run the SDL3 example](examples/sdl3/README.md) · [Dahl game collections and math](examples/game-core)

## Rebuild and test the compiler

Run these from the source checkout with the same LLVM code generator. The migration tests use GNU `objdump` for PE inspection. Set `DAHL_OBJDUMP` to its full path if needed.

```powershell
.\bootstrap\rebuild.ps1 -WorkDir build\native-bootstrap
.\bootstrap\tests\migration.ps1 -Compiler build\native-bootstrap\dahlc-native.exe -WorkDir build\migration-verification
.\bootstrap\tests\float.ps1 -Compiler build\native-bootstrap\dahlc-native.exe -WorkDir build\float-verification
```

The checked-in compiler serves as the seed. Each generation compiles the front end, driver, LLVM bindings, linker, runtime, and startup. Dahl links the next generation with its own linker and compares the LLVM IR from successive generations. The driver and runtime call Win32 directly.

## Compare code generation

The performance suite requires Clang for the C and C++ baselines, a Windows GNU C toolchain for the benchmark harness, GNU `objdump`, and Rust targeting `x86_64-pc-windows-gnu`. Set `DAHL_BENCHMARK_CLANG` to select a Clang executable. Pass `-Rustc` and `-RustSysroot` when using a standalone Rust installation.

```powershell
.\bootstrap\tests\performance.ps1 -WorkDir build\performance
```

To reproduce the Draft 0.65 and 0.66 comparison, pass both compilers with their matching runtime archives. The paired test checks LLVM and COFF for retained syntax and times particle updates, fused loops, and persistent pool jobs.

```powershell
.\bootstrap\tests\syntax-performance.ps1 -Baseline C:\dahl-0.65\dahlc-native.exe -Compiler C:\dahl-0.66\dahlc-native.exe
```

## Current implementation limits

Borrow checking uses one tracked origin per value and conservatively rejects some reassignments of borrowed values and overlap between places from the same root. Worker entry points require concrete signatures. Nested assignment paths and recursive owned destructors have limited support. The manifest reader supports the local `bundle.toml` forms used by the examples. Dahl aggregates use the compiler's own calling convention.

The implemented target is Windows x64. Source-level debug symbols, an integrated shader pipeline, and Linux support are follow-on work.
