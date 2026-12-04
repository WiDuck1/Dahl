<p align="center">
  <a href="https://widuck1.github.io/Dahl/">
    <img src="assets/dahl-banner-daylight-transparent-title-case.svg" alt="The Dahl programming language, with an illustrated Norwegian fjord" width="482">
  </a>
</p>

<p align="center">
  <a href="https://widuck1.github.io/Dahl/">Website</a> ·
  <a href="dahl-language-spec-0.26.md">Dahl 0.26 language specification</a>
</p>

# Dahl compiler

Dahl is a statically typed language for game loops and simulations. The Windows x64 compiler emits LLVM IR directly. The program runtime and startup are written in Dahl. The compiler and generated executables link without the C runtime (CRT), and the build and verification scripts run without Python.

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

Set `DAHL_CC` to Clang or LLVM-enabled Zig for optimization and machine-code generation. The build uses x64 MinGW-w64 `gcc` as a linker driver with `-nostdlib`. Set `DAHL_LD` to its full path when `gcc` is absent from `PATH`. Keep `dahl-runtime.a` beside `dahlc-native.exe` so the linker can find the Dahl runtime and Windows startup object.

```powershell
New-Item -ItemType Directory -Force build
.\bin\dahlc-native.exe build examples\hello.dahl -o build\hello.exe
.\build\hello.exe
.\bin\dahlc-native.exe build examples\gameplay.dahl -o build\gameplay.exe
.\bin\dahlc-native.exe build examples\packages\cavern --target cavern -o build\cavern.exe
.\bin\dahlc-native.exe build examples\packages\gameMath --library -o build\gameMath.a
.\bin\dahlc-native.exe build examples\simulation.dahl --library -o build\simulation.a
.\bin\dahlc-native.exe build bootstrap\examples\loops-tuples.dahl -o build\loops-tuples.exe
.\bin\dahlc-native.exe build bootstrap\examples\formatted-strings.dahl -o build\formatted-strings.exe
.\bin\dahlc-native.exe build bootstrap\examples\kernels.dahl --emit optimized-llvm -o build\kernels.ll
```

`main` returns exit status `0` when it reaches the end of its body. Use an explicit return such as `return 1` to exit with a different status.

Dahl uses `#` for line comments and pairs of `##` for block comments. Use `f"Value: {number:.2f}"` to build a formatted string and `10: u32` to type a numeric literal.

`--emit llvm` writes direct IR and requires no external toolchain. `--emit optimized-llvm`, `--emit object`, and `--emit asm` invoke LLVM. `--opt 0` keeps optimizations off and `--opt 2` is the default. Both preserve required traps.

The Dahl implementation covers local packages and imports, inferred signatures and effects, records, tuples, tagged enums, generics, and callable values. Use `for index in (start, stop):` for an integer range with a step of one, or supply a third argument for a different step. The language also supports array and slice iteration, owned strings and UTF-8 views, shared and exclusive references, indexed views, arena frames, scoped threads, worker pools, mutexes, and async tasks. [Native compiler verification](bootstrap/VERIFICATION.md)

## Rebuild and test the compiler

Run these from the package root with the same tools. Use `gcc-ar` and GNU `objdump` from `PATH`, or set `DAHL_AR` and `DAHL_OBJDUMP` to their full paths.

```powershell
.\bootstrap\rebuild.ps1 -WorkDir build\native-bootstrap
.\bootstrap\tests\migration.ps1 -Compiler build\native-bootstrap\dahlc-native.exe -WorkDir build\migration-verification
.\bootstrap\tests\float.ps1 -Compiler build\native-bootstrap\dahlc-native.exe -WorkDir build\float-verification
```

Each native compiler generation emits LLVM directly for `bootstrap/compiler.dahl`, `bootstrap/runtime.dahl`, and `bootstrap/startup.dahl`. The rebuild compares IR from successive compiler generations. The bundled compiler understands the 0.23 comment syntax and serves as the default seed. The runtime calls Win32 directly for output, allocation, threads, locks, timers, and fibers.

The compiler still uses a freestanding C command-line and file driver in `bootstrap/host.c`. That driver has its own Windows entry point and calls Win32 and Dahl directly. The compiler imports `KERNEL32.dll` and `SHELL32.dll`. Tested Dahl programs import `KERNEL32.dll`. The raw operations used by the runtime are available in the internal platform build mode.

## Compare code generation

The performance suite requires GNU `objdump` and a Rust toolchain targeting `x86_64-pc-windows-gnu`. Pass `-Rustc` and `-RustSysroot` when using a standalone Rust installation.

```powershell
.\bootstrap\tests\performance.ps1 -WorkDir build\performance
```

## Current implementation limits

Borrow checking uses one tracked origin per value and conservatively rejects some reassignments of borrowed values and overlap between places from the same root. Worker entry points require concrete signatures. Nested assignment paths and recursive owned destructors have limited support. The package reader supports the local manifest forms used by the examples. Dahl aggregates use the compiler's own calling convention.
