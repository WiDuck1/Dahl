# Native Dahl compiler verification

## Dahl 0.67 native imports and game foundations

Two Windows x64 self-hosted bootstraps used LLVM 20.1.2, disabled caches, and a Windows system-only `PATH`. The first started from the frozen Draft 0.66 seed. The second started from the rebuilt compiler. Both matched generation 2 and 3 LLVM IR for all six sources and reproduced the same native files.

- `dahlc-native.exe` SHA-256 `e22f678209e33142c68bf8e8b67fecdeaae81539323137b4b346c6264ac1b39d`
- `dahl-runtime.a` SHA-256 `dc9739f6145054fe6b5ab69ca26b5130df1ab6c99c629e9cbfa18b2f6c4f14e8`

### Compiler and game checks

- The migration suite rejected 141 invalid-source cases, including raw access outside unsafe code, signed and unsigned literal overflow, implicit destructor effects, and resource transfer to workers. It ran the deterministic simulation and game collection checks at `-O0` and `-O2`. The headless executable imports only `KERNEL32.dll`. The graphical build also imports `SDL3.dll`. [Migration driver](tests/migration.ps1)
- A C reference DLL and a second provider with the same export verified signed, unsigned, boolean, floating-point, mixed register and stack arguments, out parameters, C record alignment, and the SDL event layout at both optimization levels. Native resource cleanup ran in the expected order after reassignment and scope exit. Invalid signatures, conflicting declarations, unresolved aliases, and unsafe calls in ordinary code preserved the prior executable. Clean and cached SDL links produced identical bytes.
- The SDL 3.4.4 dummy video and audio drivers exercised window and renderer creation, sprite rendering, cleanup and reopening, file I/O, BMP and WAV loading, audio queuing, and controller discovery. The automated run exercised controller discovery without physical controller input. The graphical release ZIP contains the sprite executable, the pinned SDL DLL, and its license. [SDL3 examples](../examples/sdl3/README.md)
- All 19 marked book examples compiled at `-O0` and `-O2`. All four runnable examples passed at both levels. The 297 IEEE tests passed at each level. The Windows 0.67.0 portable compiler and updater checks passed.

### Native call and performance checks

Optimized IR for `drawSprite` and `present` calls imported SDL functions directly. It contains no per-call symbol lookup and no Dahl allocation or deallocation in either wrapper. SDL may allocate internally. The existing C, C++, and Rust comparisons matched the retained test kernels and their required traps.

Eight interleaved Windows x64 runs with SDL's dummy video and software renderer compared Dahl at `-O2` with a GCC `-O2` C reference. Median setup was 0.371 ms for Dahl and 0.379 ms for C. Ten million alternating, dependent movement updates took 15.338 ms in Dahl and 4.326 ms in C. LLVM inlined the Dahl loop and used floating-point selects in the dependency chain. The C loop used predicted branches. The 128-frame draw and present batch took 205.260 ms in Dahl and 206.119 ms in C, including a deliberate SDL delay on each frame. That rendering measurement reflects the full sample path under the dummy driver. [Timing samples](evidence/native-067-timings.txt)

## Dahl 0.66 core language reduction

Two Windows x64 rebuilds used LLVM 20.1.2, a Windows system-only `PATH`, and disabled caches. The first started with the frozen Draft 0.65 seed at `de48f11`. The second started with the reduced compiler produced by the first. Each rebuild matched LLVM IR across generations 2 and 3 for all six bootstrap sources. The two builds produced byte-identical executables and runtime archives.

- `dahlc-native.exe` SHA-256 `a0ea668e749e79dbd804f97562cc0bc4b15e685e0edcc1caa09b6b19510c6c87`
- `dahl-runtime.a` SHA-256 `f991199068ac2c16e9524fce73393c81ca86a8161789b93a1102153386761bda`

| Component | Draft 0.65 | Draft 0.66 |
| --- | ---: | ---: |
| compiler.dahl (lines) | 17,313 | 8,230 |
| driver.dahl (lines) | 1,987 | 1,051 |
| runtime.dahl (lines) | 1,734 | 1,019 |
| dahlc-native.exe (bytes) | 619,520 | 290,304 |
| dahl-runtime.a (bytes) | 39,782 | 22,168 |

### Language and packaging checks

- The migration suite ran 46 source and bundle configurations, rejected 130 invalid-source fixtures and all three retired flags, and passed 16 allocation and concurrency audits. The audit of the two-update pool example counted five allocations and five frees for setup and teardown, and two worker threads in total. The suite also verified a bundle library archive and its private declarations. [Migration driver](tests/migration.ps1) · [Pool example](../examples/core-pool.dahl)
- The IEEE suite passed 297 cases at each of `-O0` and `-O2`. The website's 19 marked snippets compiled at both levels, and its four runnable snippets passed at both levels. [Floating-point driver](tests/float.ps1)
- The compiler imports `KERNEL32.dll` and `SHELL32.dll`. Retained example executables use `KERNEL32.dll`. COFF symbol tables contain no retired handler, evaluator, and `par` runtime symbols. The compiler rejected retired source against populated old native caches and preserved the last executable and both caches.
- The Draft 0.66.0 portable ZIP and updater passed native builds, alternate artifact emission, corrupt-cache recovery, preservation of outputs after a backend failure, cached toolchain reuse, changed toolchain download, and failed-download rollback. [Portable release driver](../release/test-windows.ps1)

### Generated code and timings

Identical sources for `hello`, the particle update, validated indexing, and the explicit pool example produced byte-identical raw and optimized LLVM IR, target assembly, and COFF objects at `-O0` and `-O2`. Disassembly, relocations, and execution agreed. The separate C, C++, and Rust suite matched outputs and required traps at both levels. At `-O2`, Dahl matched C and C++ instruction counts for the five comparison kernels. Rust matched on four and emitted one more instruction for `readCell`. [Code generation driver](tests/performance.ps1)

The paired workload test used 30 interleaved pairs at 17, 65,536, and 1,048,577 elements on Windows x64 build 26300 with an Intel Core i7-13700HX and LLVM 20.1.2. Each run checked its entire output. Empty inputs passed separately at -O0 and -O2. The 3% median and 5% p95 thresholds were evaluated using paired bootstrap confidence intervals. [Workload timings](evidence/core-066-timings.csv)

| Workload | Median at 17 elements | Median at 65,536 elements | Median at 1,048,577 elements |
| --- | ---: | ---: | ---: |
| Particle update | 10.21 → 10.22 ms | 80.97 → 80.99 ms | 78.28 → 78.27 ms |
| Fused buffer transform | 74.28 → 76.98 ms | 79.55 → 79.69 ms | 80.25 → 80.32 ms |
| Pooled update with a direct loop for tiny batches | 59.41 → 0.19 ms | 87.23 → 38.61 ms | 72.53 → 25.95 ms |

Submitting two jobs for the 17-element case initially raised the median from 65.00 to 169.51 ms. The final example workload keeps batches shorter than 128 elements on the calling thread. For larger batches it uses two persistent workers. The threshold is specific to this benchmark. The first explicit fused loop also showed a material slowdown at 17 elements. Iterating over values directly reduced it. LLVM vectorizes both the old and new transform, with different scalar-tail code. The final short fused case was inconclusive against the review thresholds. Its median confidence interval was 2.7% to 4.7% slower and its p95 interval was 1.2% to 7.9% slower. Some other p95 intervals also straddled their threshold.

Twenty interleaved pairs timed the same three example builds, including compiler process launch. Median batch times were 45.75 → 46.12 ms for direct IR emission, 80.87 → 81.08 ms for clean native builds, and 51.11 → 49.87 ms for warm native builds. [Build timings](evidence/core-066-build-timings.csv)

## Dahl 0.65 syntax simplification

The migration suite ran 220 example configurations and rejected 323 invalid source fixtures. The new cases cover assignment and spelling diagnostics, short borrow and case syntax, labels through re-exports, and the effect-row and handler rules. The integrated example also covers compile-time calls and quotations, pooled map and filter, an owned handler result, and a unit handler result. The host denied junction creation, so the junction fixtures were skipped. [Syntax tests](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/syntax-simplification.dahl) · [Draft 0.65 specification](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/dahl-language-spec-0.65.md)

The self-hosted rebuilds produced identical compiler executables and runtime archives. All 50 marked book snippets compiled and all 19 runnable snippets passed. The portable 0.65.0 build and updater checks passed. The IEEE literal suite passed 297 cases at each of `-O0` and `-O2`.

The C, C++, and Rust comparison retained each Dahl kernel's instruction counts from 0.64 and matched the reference outputs and required traps. Explicit and compound addition, subtraction, and multiplication trapped on the same overflowing inputs at `-O0` and `-O2`. The paired syntax suite compares baseline explicit spelling, candidate explicit spelling, and candidate shorthand. It checks direct and optimized LLVM IR and requires byte-identical COFF objects. [Syntax performance driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/syntax-performance.ps1)

All nine workload and size combinations produced byte-identical native executables from Draft 0.64 with explicit syntax and Draft 0.65 with shorthand. They cover particle updates, fused transforms, and pooled maps at 257, 65,536, and 16,777,217 elements. The pooled fixtures reuse four workers with grain 256. On Windows x64 build 26300 with an Intel Core i7-13700HX and LLVM 20.1.2, both timing rounds verified full output and collected 30 interleaved pairs per case. Most median and p95 confidence intervals crossed the review thresholds on the repeat, so the wall-clock comparison was inconclusive. [Repeated workload samples](evidence/syntax-065-timings.csv)

A separate 20-pair compilation check timed each version on the same three examples, `hello`, `gameplay`, and `parallel-pool`. Median batch times were 142.8 ms to 153.1 ms for direct IR emission, 331.9 ms to 333.8 ms for a clean native build, and 171.3 ms to 178.0 ms for a warm native build. These samples include one compiler process launch per example. [Build timing samples](evidence/syntax-065-build-timings.csv)

## Dahl 0.64 local bindings

The [binding example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/bindings.dahl) checks runtime initialization of immutable locals, shadowing, mutation of enclosing bindings, typed declarations, tuple destructuring, compile-time evaluation, quoted code, and ownership after reassignment. The rejection suite checks assignment through an immutable shadow, annotations and mutable tuple patterns that reuse an existing name, and compile-time reassignment and redeclaration. [Draft 0.64 specification](https://github.com/WiDuck1/Dahl/blob/cf63d513d6d1785daa7f12c713c18725ffaa21f0/dahl-language-spec-0.64.md#2-source-syntax-and-evaluation)

Two Windows x64 three-generation bootstraps produced identical compiler binaries and runtime archives. The migrated hello, loops and tuples, and strings examples produced byte-identical COFF objects at `-O2`. Their optimized LLVM IR matched after normalizing private string symbol names in the loops and tuples example. All 46 marked book snippets compiled, and all 16 executable snippets ran. The portable build and updater suite passed, as did 297 floating-point cases at each of `-O0` and `-O2`.

The migration suite ran 216 example configurations and passed 301 specification rejection fixtures and 40 allocation and concurrency audits. The host denied junction creation, so the existing junction tests were skipped.

## Dahl 0.57 declared build inputs

The [build-input bundle](https://github.com/WiDuck1/Dahl/tree/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-inputs) read UTF-8 text, bytes, and a digest from one snapshot, including in the portable ZIP. Fifteen binary vectors from 0 through 16,384 bytes matched Windows' SHA-256 results. These cover single- and double-block padding, full block boundaries, and non-UTF-8 bytes. Separate builds of an unchanged source with same-length, changed file contents produced fresh digests and identical LLVM IR. A read in registration and a later read in validation emitted one trace line for the shared snapshot. [Draft 0.57 specification](https://github.com/WiDuck1/Dahl/blob/a020659fc713e674e9773fa1f6abdcd85c86d3f4/dahl-language-spec-0.57.md#declare-workspace-inputs) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

Tests covered undeclared reads, missing files, directories, traversal, duplicate names, invalid UTF-8, size limits, files held open for writing, phase restrictions, and child workspace isolation. A failed child validation preserved the previous executable. The host denied junction creation, so the positive and negative junction fixtures were skipped. The Windows x64 migration suite, the portable updater suite, 45 marked book snippets, and 297 floating-point cases at each of `-O0` and `-O2` passed. Two three-generation bootstraps produced identical compiler and runtime binaries. Three existing examples produced byte-identical optimized LLVM IR and object code in 0.56 and 0.57.

## Dahl 0.56 emission observers

The [emission observer bundle](https://github.com/WiDuck1/Dahl/tree/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/emission-observers) checked root and child artifacts after staging and ran the child executable from an extracted portable ZIP. The regression suite checked descriptor order, resolved paths, exact byte sizes, effective optimization, single-child selection, duplicate registration, phase checks, and index bounds. A failing child observer preserved existing outputs and left neither a new output nor a staging file. A grandchild test checked the full workspace diagnostic path, callback registration order, and that a backend staging failure prevented all observers from running. [Draft 0.56 specification](https://github.com/WiDuck1/Dahl/blob/e5de1368c1e0e03a2e61c60888597e1401569b2d/dahl-language-spec-0.56.md#observe-staged-artifacts) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The Windows x64 migration suite passed 296 specification rejection fixtures and 40 allocation and concurrency audits, in addition to its example and build-system checks. This environment still denied junction creation, so that existing pair of checks was skipped. Two three-generation bootstraps produced identical compiler binaries and runtime archives. Three existing examples produced byte-identical optimized LLVM IR and object files in 0.55 and 0.56. All 45 marked book snippets compiled and all 16 executable snippets ran. The floating-point suite passed 297 cases at each of `-O0` and `-O2`. The portable updater and cache recovery checks passed.

## Dahl 0.55 declared workspace outputs

The [declared-outputs bundle](https://github.com/WiDuck1/Dahl/tree/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/declared-outputs) emitted artifacts from the root, child, and grandchild in a single build. All five declared formats matched explicit requests for the same workspaces byte-for-byte. The nested executable returned `Report ready`, including when built using the documented command in an extracted portable ZIP. The portable updater and cache recovery checks passed. [Draft 0.55 specification](https://github.com/WiDuck1/Dahl/blob/7ac1f96c032c84d857689c6a237688fc2bd888a1/dahl-language-spec-0.55.md#declare-workspace-outputs)

The [regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1) checks missing output grants, invalid and absolute paths, missing parent directories, case-insensitive and mixed CLI/declaration conflicts, and declaration attempts during validation. It verifies that a late validation error and a locked destination preserve prior outputs and that a publication failure removes temporary files. This verification environment denied junction creation. The test driver skips the inside-root alias and outside-root junction cases on that specific host error.

Two three-generation bootstraps, including a rebuild with only Windows system directories on `PATH`, produced identical compiler binaries and runtime archives. Three existing examples produced identical optimized LLVM IR and object files in 0.54 and 0.55. All 45 marked book snippets compiled and all 16 executable snippets ran successfully. The floating-point suite passed 297 cases at each of `-O0` and `-O2`.

## Dahl 0.54 multi-output workspace builds

The Windows x64 migration suite passed 216 native example runs, 296 specification rejection fixtures, 15 additional rejection checks, and 40 allocation and concurrency audits. All 46 marked book snippets compiled, and all 16 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.54 specification](https://github.com/WiDuck1/Dahl/blob/f5a8890c37717ee04010e5ca6ca898b14b0a4db7/dahl-language-spec-0.54.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

Batch tests cover root and nested outputs, duplicate destination aliases, missing workspaces, failed staging, and late validator failures. A locked destination forced a publication failure after two earlier publications. The driver restored the earlier file, removed the newly created file, and removed its staging files. All five output formats matched individual child builds byte-for-byte at the same effective level. [Workspace example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-workspaces/game.dahl)

The global-callables, parallel-bounded-kernels, and effect-rows examples produced byte-identical `-O2` objects and optimized IR in 0.53 and 0.54. The old compiler built an intermediate Dahl seed with the expanded linker import table. Bootstraps from that intermediate seed and the resulting 0.54 compiler reproduced the compiler and runtime archive byte-for-byte. The portable ZIP built a mixed artifact batch, ran its nested executable, and passed the simulated updater checks.

## Dahl 0.53 optimization settings for build workspaces

The Windows x64 migration suite passed 216 native example runs, 296 specification rejection fixtures, 14 additional rejection checks, and 40 allocation and concurrency audits. All 46 marked book snippets compiled, and all 16 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.53 specification](https://github.com/WiDuck1/Dahl/blob/2304940bf0fade823c05b1074b7d08fba5611b21/dahl-language-spec-0.53.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

Workspace tests cover computed overrides, inheritance through a nested workspace, sibling isolation, phase-limited access to `build.optimization()`, and preserved artifacts after validation errors. A nested override produced byte-identical assembly, object code, and optimized LLVM IR to the direct build at the same level. Native selection reused its cached object at the same level and regenerated it after the effective level changed. [Workspace example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-workspaces/game.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

The global-callables, parallel-bounded-kernels, and effect-rows examples produced byte-identical `-O2` objects and optimized IR in 0.52 and 0.53. Separate three-generation bootstraps reproduced the compiler and runtime archive byte-for-byte. The portable ZIP built and ran the selected workspace with its bundled LLVM DLL and passed the simulated updater checks.

## Dahl 0.52 global view contracts on callables

The Windows x64 migration suite passed 216 native example runs, 292 specification rejection fixtures, 14 additional rejection checks, and 40 allocation and concurrency audits. The global-callable example ran at `-O0` through `-O3`. All 45 marked book snippets compiled, and the 15 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.52 specification](https://github.com/WiDuck1/Dahl/blob/e75423d71e9ba49a2ddf530552584b1e70084d32/dahl-language-spec-0.52.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The example verifies callable type identity, inferred and explicit contracts, generic slice types, effect rows, record storage, once-only forwarding, and a global result that outlives two local argument owners. The bundle fixture accepts a qualified callable and rejects a conversion that would erase its input requirement. Negative tests also cover weakening a promised result, nested callable substitution during inference, and preserving an ordinary result's input loan. [Global callables](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/global-callables.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

At `-O2`, the qualified and unqualified indirect call probes produced the same 12 Windows x64 instruction bytes. The write-mode, effect-rows, and global-views examples produced byte-identical optimized LLVM IR and object files in 0.51 and 0.52. Separate three-generation bootstraps reproduced the compiler and runtime archive byte-for-byte. The portable ZIP built and ran the new example with its bundled LLVM DLL and passed the simulated updater checks.

## Dahl 0.51 program-lifetime text and shared slices

The Windows x64 migration suite passed 212 native example runs, 282 specification rejection fixtures, 13 additional rejection checks, and 40 allocation and concurrency audits. The new global-view example ran at `-O0` through `-O3`. All 44 marked book snippets compiled, and the 14 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.51 specification](https://github.com/WiDuck1/Dahl/blob/f019d270bc78222880beb576e42da62b399c96c7/dahl-language-spec-0.51.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The example checks global text and derived byte slices, replacement of local string owners after a global result returns, generic and locality forwarding, a named worker, and a build replacement that accepts a less restrictive input. The bundle fixture verifies exported guarantees and rejects an imported call with a locally backed view. Rejection fixtures cover local results, assignments, worker arguments, indirect calls, unsupported signatures, and build edits that weaken a contract. [Global views](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/global-views.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

At `-O2`, the annotated text-to-slice function produced the same four x64 instruction bytes as its unannotated equivalent. The existing bindings, write-mode, and bounded-kernel examples produced byte-identical optimized LLVM IR and object files in 0.50 and 0.51. Separate three-generation bootstraps reproduced the compiler and runtime archive byte-for-byte. The portable ZIP ran the global-view example with its bundled LLVM DLL and passed the simulated updater checks.

## Dahl 0.50 statically bounded ranges in parallel kernels

The Windows x64 migration suite passed 208 native example runs, 269 specification rejection fixtures, 12 additional rejection checks, and 40 allocation and concurrency audits. The bounded-kernel example ran at `-O0` through `-O3`. All 43 marked book snippets compiled, and the 13 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.50 specification](https://github.com/WiDuck1/Dahl/blob/d796929dba95dae7ec9983689b84efb6923b9672/dahl-language-spec-0.50.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The example checks nested signed ranges, `break` and `continue`, literals and compile-time values, empty ranges, and termination at signed and unsigned limits. It compares fused and pooled maps across 40 grain sizes and compares pooled and scratch-free trees with the serial scratch overload. Rejection fixtures cover runtime bounds, runtime and zero steps, checked arithmetic, an unproved nested loop, and a build rewrite that changes a proven range to a dynamic one. An ordered map using a zero step still traps at all four optimization levels. [Bounded kernels](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-bounded-kernels.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

At `-O2`, the tested bounded kernel produced the same four x64 instruction bytes as a handwritten wrapping addition. The existing parallel-total-kernels, parallel-pool, and quoted-loops examples produced byte-identical optimized LLVM IR and object files in 0.49 and 0.50. Separate three-generation bootstraps reproduced the compiler and runtime archive byte-for-byte. The portable ZIP built and ran the bounded-kernel example and passed the simulated updater checks.

## Dahl 0.49 typed totality checks for parallel kernels

The Windows x64 migration suite passed 204 native example runs, 261 specification rejection fixtures, 12 additional rejection checks, and 40 allocation and concurrency audits. The new parallel example ran at `-O0` through `-O3`. All 42 marked book snippets compiled, and the 12 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.49 specification](https://github.com/WiDuck1/Dahl/blob/89c432153c8e3f1e8a29d9ad89de9b1dee746e73/dahl-language-spec-0.49.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The example compares fused and pooled maps with direct calls across 40 grain sizes. It compares both scratch-free and pooled reductions with the serial fixed tree. The floating-point cases cover a sign-preserving reciprocal of zero through the pool and NaN through a fused plan. Rejection fixtures exercise potential traps in a helper, recursion, an unproved loop, indirect calls, nonempty effect rows, and replacement or rewrite of a transitive helper. A failed replacement proof preserved the previous executable byte-for-byte. [Total kernels](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-total-kernels.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

The existing fusion, pool, and fixed-tree examples produced byte-identical optimized LLVM IR and Windows x64 object files at `-O2` in 0.48 and 0.49. The new floating-point kernel IR retained ordinary arithmetic without fast-math flags or fused multiply-add. Separate three-generation bootstraps reproduced the compiler and runtime archive byte-for-byte. The portable ZIP built and ran the new example with its packaged LLVM DLL and passed the simulated updater checks.

## Dahl 0.48 shared record fields in typed quotations

The Windows x64 migration suite passed 200 native example runs, 254 specification rejection fixtures, 12 additional rejection checks, and 40 allocation and concurrency audits. The quoted-field example ran at `-O0` through `-O3`. All 41 marked book snippets compiled, and all 11 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.48 specification](https://github.com/WiDuck1/Dahl/blob/4a006a613f2dd8a05515e2f3dcc7e1f1c0c4767d/dahl-language-spec-0.48.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The quoted-field example exercises nested records, an immutable reference local, a resolved pure call, and generation from a reflected field list. The bundle fixture verifies that a quotation defined by a library can read its own private field, and that the importer sees only the public field at reflected index zero. An importer attempting to name the private field receives a visibility error. Rejection fixtures cover invalid indices, incompatible receiver types, private record types in exports, exclusive inputs, and borrowed results. [Quoted fields](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/quoted-fields.dahl) · [Bundle example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/shared-bundles/cavern/src/main.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

At `-O2`, a probed subtraction over two nested scalar fields compiled to the same seven Windows x64 instruction bytes using a named quotation, reflected field builders, and handwritten Dahl. The two generated LLVM bodies directly loaded the scalar fields without stack allocation or copying the record. Separate three-generation bootstraps from the 0.47 seed reproduced the compiler and runtime archive byte-for-byte. The portable ZIP built and ran the quoted-field example with its packaged LLVM DLL and passed the simulated updater checks.

## Dahl 0.47 mutable locals and loops in typed quotations

The Windows x64 migration suite passed 196 native example runs, 243 specification rejection fixtures, 11 additional rejection checks, and 40 allocation and concurrency audits. The quoted-loop example ran at `-O0` through `-O3`. All 40 marked book snippets compiled, and all 10 executable snippets produced their expected output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.47 specification](https://github.com/WiDuck1/Dahl/blob/172cc8f47331a8186c7176a6212e62b48d178dc2/dahl-language-spec-0.47.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The quoted-loop example covers explicit and inferred mutable locals, shadowing, ascending and descending ranges, integer-limit exits, nested loops, and spliced loop control. Rejection checks cover type mismatches, assignments through immutable or out-of-scope bindings, loop control outside a loop, and missing returns. A separate zero-step probe trapped before entering an empty range at all four optimization levels. [Quoted loops](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/quoted-loops.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

A quoted range with a runtime step and mutable accumulator compiled to the same 56 Windows x64 instruction bytes as the handwritten Dahl function at `-O2`, including the zero-step trap. The unoptimized quoted body placed its one scalar slot in the entry block and called only LLVM intrinsics. The compiler and runtime archive reproduced byte-for-byte in separate three-generation bootstraps from the 0.46 seed. The portable ZIP built and ran the quoted-loop example with its packaged LLVM DLL and passed the simulated updater checks.

## Dahl 0.46 typed statement fragments and splicing

The Windows x64 migration suite passed 192 native example runs, 242 rejection fixtures, and 40 allocation and concurrency audits. The new statement-splice example ran at `-O0` through `-O3`. All 39 marked book snippets compiled, and nine executable snippets produced their documented output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.46 specification](https://github.com/WiDuck1/Dahl/blob/811c0e910f04f682e32d6f6dc1ad16038a896998/dahl-language-spec-0.46.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The statement-splice fixture covers a quoted fragment, typed parameter handles, a call to a resolved function, generated locals, conditional returns, and nested insertions of the same template. Rejection fixtures cover wrong fragment and return types, invalid return paths, parameter indices and types, local scope, impure calls, and expansion limits. A bundle probe confirmed that a generated function kept its resolved library-local call even when its importer defined a function with the same name. An invalid expansion preserved an existing executable byte-for-byte. [Statement splicing](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/statement-splices.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

At `-O2`, a function built from a spliced guard and a generated local produced the same Windows x64 machine-code bytes as its handwritten equivalent. The unoptimized module contained no evaluator or allocator calls for the generated function. Dahl rebuilt itself from the 0.45 seed, the compiler and runtime archive reproduced byte-for-byte, and the portable package ran the new example and passed its simulated updater checks.

## Dahl 0.45 compile-time interpolation and quoted statements

The Windows x64 migration suite passed 188 native example runs, 231 rejection fixtures, and 40 allocation and concurrency audits. Both new examples ran at `-O0` through `-O3`. All 38 marked book snippets compiled, and eight executable snippets produced their documented output. The float suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.45 specification](https://github.com/WiDuck1/Dahl/blob/a23932bf0c5f2ce9cabb082729b0e929a108709a/dahl-language-spec-0.45.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

Interpolation tests cover UTF-8, escaped braces and zero bytes, signed and floating-point values, temporary and moved strings, and early `?` propagation. The evaluator matched the exact native strings for 309 binary32 and binary64 inputs in shortest, `.0f`, `.2f`, and `.16f` formats. A scalar derived from a formatted string lowered to the same constant as its handwritten equivalent, with no native formatter or allocator calls for the calculation. [Compile-time interpolation](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime-interpolation.dahl)

The quotation tests cover immutable locals, branch-local shadowing, `if` and `elseif` paths, floating-point splices, and a guarded division. A quoted local and branch produced the same optimized Windows x64 instructions as the handwritten function. Rejection fixtures check format types and budgets, owner escape, nonreturning quote paths, local scope, and type mismatches. [Quoted statements](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/quoted-statements.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

The formatter host interface landed in a bootstrap commit that can be built by the 0.44 seed. Its output builds 0.45. Successive 0.45 generations agreed on LLVM IR, and the compiler and runtime archive reproduced byte-for-byte. The portable Windows build ran both new examples and passed simulated updater and cache checks.

## Dahl 0.44 evaluator-owned strings and borrowed views

The Windows x64 migration suite passed 180 native example runs, 220 rejection fixtures, and 40 allocation and concurrency audits. The new strings example ran at `-O0` through `-O3`. All 36 marked book snippets compiled, and six executable snippets produced their documented output. The floating-point suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.44 specification](https://github.com/WiDuck1/Dahl/blob/ee8fd4ebd7d6a9152b4ee8fc8bcddad088803df4/dahl-language-spec-0.44.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The strings fixture exercises allocation, concatenation, UTF-8 decoding, string comparisons, `move`, forwarded views, embedded zero bytes, and reuse of owners after a borrowing scope. Rejection fixtures cover escapes through aggregates, calls, and `?`, replacement and moves during live borrows, writes to borrowed byte arrays, generated constants, and allocation and cleanup effect bounds. A differential probe compared the evaluator with native code on 784 UTF-8 inputs at both `-O0` and `-O2`, including every single byte, boundary encodings, and seeded multibyte sequences. [Compile-time strings](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime-strings.dahl) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

A scalar calculated from an owned string produced the same optimized LLVM function body as a handwritten constant. The unoptimized module contained no string or allocation calls for the calculation. A rejected borrowed return left a previously built executable byte-for-byte intact. The compiler rebuilt from the 0.43 seed, successive generations agreed on LLVM IR, and the compiler and runtime archive reproduced byte-for-byte. The portable Windows compiler ran the new example and passed simulated updater and cache checks.

## Dahl 0.43 evaluator-owned arrays and UTF-8 text

The Windows x64 migration suite ran 176 native examples, 207 rejection fixtures, and 40 allocation and concurrency audits. The two new examples ran at `-O0` through `-O3`. All 35 marked book snippets compiled, and five executable snippets produced their documented output. The floating-point suite passed 297 round trips at each of `-O0` and `-O2`. [Draft 0.43 specification](https://github.com/WiDuck1/Dahl/blob/1bfa5f2c2017c36abdd6546b4e2a47eef6aeb5d2/dahl-language-spec-0.43.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The array example checks a function shared by native and compile-time code, mutation, zero-length allocations, aggregate elements, array iteration, moving through calls, reinitialization, and allocation size overflow. The rejection fixtures cover read and write bounds, evaluation order, heap limits, immutable and borrowed writes, escaped owners, missing moves, use after move, and heap effect bounds. A separate probe confirmed that successive evaluations have independent allocation budgets. [Compile-time arrays](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime-arrays.dahl)

The text example covers Unicode escapes, embedded zero bytes, scalar versus byte length, normalization-sensitive equality, and byte slices crossing into a program. A differential probe compared compile-time and runtime results for all offset pairs through one byte past the end of four texts at `-O0` and `-O2`. The array-derived scalar matched its handwritten constant in optimized LLVM IR. The text result was an ordinary pointer and length into read-only literal data. Neither program emitted evaluator functions or native allocation calls for these results. [Compile-time text](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime-text.dahl)

The compiler rebuilt itself directly from the 0.42 seed. Successive generations agreed on LLVM IR, and the new compiler and runtime archive reproduced byte-for-byte. The portable Windows package ran the new examples and passed simulated updater and cache checks. The existing C, C++, and Rust comparison kernels retained their instruction counts and matched the output and trap checks. [Benchmark driver](tests/performance.ps1)

## Dahl 0.42 compile-time enums, error propagation, and floating-point arithmetic

The Windows x64 migration suite passed 168 native example runs, 194 rejection fixtures, and 40 allocation and concurrency audits. Both new examples ran at `-O0` through `-O3`. All 33 marked website snippets compiled, and the two new snippets and the hello example produced their documented output. [Draft 0.42 specification](https://github.com/WiDuck1/Dahl/blob/01106e56b109d907f44a2a8ac5907ea7ddaf34e0/dahl-language-spec-0.42.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The enum fixture exercises nested payloads, exhaustive matches, scoped bindings, an `option` match inside a loop, and `?` on both success and error paths. The floating-point fixture checks halfway rounding, signed zero, subnormals, and NaNs. A differential probe compared 297 literals and 3,070 arithmetic and comparison expressions with their runtime equivalents at both `-O0` and `-O2`. The existing floating-point suite also passed all 297 round trips at each level. [Compile-time enums](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime-enums.dahl) · [Compile-time floats](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime-floats.dahl)

An enum with a scalar payload and a binary32 result produced the same optimized LLVM function bodies as their handwritten equivalents. The unoptimized user module contained no compile-time evaluation routines. The C, C++, and Rust comparison kernels retained their instruction counts and matched the existing output and trap checks. [Benchmark driver](tests/performance.ps1)

Successive self-hosted generations agreed on LLVM IR. The checked-in compiler and runtime archive reproduced byte-for-byte with only Windows system directories on `PATH` and the LLVM library supplied explicitly. An intermediate seed introduced the floating-point operations used by the new compiler source. The portable Windows package built and ran both examples and passed the simulated updater checks.

## Dahl 0.41 compile-time aggregates, expression splicing, and modes

The Windows x64 migration suite passed 160 native example runs, 187 rejection fixtures, and 40 allocation and concurrency audit runs. The changed examples ran at `-O0` through `-O3`. All 31 marked website snippets compiled. The floating-point suite verified 297 cases at each of `-O0` and `-O2`. [Draft 0.41 specification](https://github.com/WiDuck1/Dahl/blob/75fb0581f735cb0448ecaeede6126b65630501ea/dahl-language-spec-0.41.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The evaluator example checks ordered record initialization, tuple destructuring and projection, generic record construction, aggregate constants, and typed aggregate instructions in checked body snapshots. Reified aggregates use ordinary LLVM values without runtime evaluator or heap calls. An optimized function returning a staged tuple produced the same LLVM body as its handwritten literal equivalent. [Compile-time aggregates](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime-aggregates.dahl)

Quotation tests insert a typed expression node and call a resolved pure function. Rejection fixtures cover mismatched node types, mismatched call arguments, and effectful call targets. The mode fixture combines access and multiplicity and binds two independent multiplicity modes. The optimized mixed-mode function matched its directly qualified equivalent. [Quotation](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/quotation.dahl) · [Mode parameters](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/write-mode.dahl)

Successive self-hosted generations agreed on LLVM IR. The compiler and runtime archive reproduced byte-for-byte using only Windows system directories on `PATH`. The portable package ran all three feature examples and passed simulated updater checks. The existing C, C++, and Rust comparison kernels retained their instruction counts and matched the output and trap checks. [Benchmark driver](tests/performance.ps1)

## Dahl 0.40 quotations, floating handlers, and workspace artifacts

The Windows x64 migration suite passed 156 native example runs, 180 rejection fixtures, and 40 allocation and concurrency audit runs. The quotation and floating-handler examples ran at `-O0` through `-O3`. All 28 marked website snippets compiled. The floating-point suite verified 297 cases at each of `-O0` and `-O2`. [Draft 0.40 specification](https://github.com/WiDuck1/Dahl/blob/12d01011014b7c060eb80c9f513413dc657beec3/dahl-language-spec-0.40.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The quotation examples verify that a parameter and a generator local with the same name resolve in their respective phases, that guarded division short-circuits, and that a generated function can be imported from another bundle. The quoted and handwritten wrapping additions emitted identical optimized LLVM bodies. The metadata validator checks original declaration and call-token positions. [Quotation](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/quotation.dahl) · [Build validation](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-validation.dahl)

The floating-handler examples use `f32` and `f64` as payloads, resume values, and results. They check signed zero and NaN behavior across suspension. The audit counted two heap frames across two heap-handler invocations, with no other allocations. [Floating-point handlers](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/floating-handlers.dahl)

The workspace tests build and run a selected grandchild, compare its LLVM IR byte-for-byte with a direct target build, reject a missing workspace, and preserve the previous executable when a later sibling validator fails. The portable package ran all three feature examples and passed the simulated updater checks. The compiler and runtime archive reproduced byte-for-byte. Existing C, C++, and Rust comparison kernels retained their instruction counts and matched on outputs and required traps. [Workspaces](https://github.com/WiDuck1/Dahl/tree/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-workspaces) · [Benchmark driver](tests/performance.ps1)

## Dahl 0.39 local bindings and runtime reflection

The Windows x64 migration suite passed 148 native example runs, 177 rejection fixtures, and 38 allocation and concurrency audit runs. The new examples ran at `-O0` through `-O3`. The floating-point suite passed 297 cases at each of `-O0` and `-O2`. All 26 marked website snippets compiled, and the book's hello program ran. [Draft 0.39 specification](https://github.com/WiDuck1/Dahl/blob/abef55a78b3342a05c880baa764c5ecdde002d7c/dahl-language-spec-0.39.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The inferred accumulator emitted identical LLVM IR with `sum = 0` and `local mutable sum = 0`. The ownership audit balanced three allocations and three frees through a move, reinitialization, and reassignment. The rejection cases cover assignment to an immutable name, an escaping block name, self-reference at initialization, and reassignment with the wrong type. The compile-time example checks `break` and `continue` in nested `for` and `while` loops. [Bindings](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/bindings.dahl) · [Compile-time loops](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime.dahl)

The runtime reflection fixture verifies record and tuple offsets, enum tags, and program-lifetime field names. The compiler's direct LLVM IR contains descriptors only for the three annotated types, omits private field names, and checks descriptor indices. The reflection fixture allocated no heap storage. [Runtime reflection](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/runtime-reflection.dahl)

Successive self-hosted generations agreed on LLVM IR and reproduced the compiler and runtime archive byte-for-byte using only Windows system directories on `PATH`. The portable package ran the three updated examples and passed the simulated updater checks.

## Dahl 0.38 advanced language features

The Windows x64 migration suite passed 140 native example runs, 170 rejection fixtures, and 34 allocation and concurrency audit runs. Advanced examples ran at `-O0` through `-O3`. The floating-point suite verified 297 cases at each of `-O0` and `-O2`. All 25 marked website snippets compiled. [Draft 0.38 specification](https://github.com/WiDuck1/Dahl/blob/f338862800eb2bcec64d779b87a6de9b18ad56bc/dahl-language-spec-0.38.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

Compile-time integer range tests cover positive and negative steps, default steps, empty ranges, shadowing, signed and unsigned limits, and rejection of a zero step. Bundled examples verify canonical module aliases, visible function enumeration, nominal effect membership, and imports of an exported generated constant and getter. The direct LLVM IR check confirms that validation and generation code erase. [Compile-time example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime.dahl) · [Shared bundles](https://github.com/WiDuck1/Dahl/tree/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/shared-bundles) · [Nominal rows](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/nominal-effect-rows.dahl)

Nested workspace checks report the full failing path, reject ancestor cycles and self-targets, and preserve the previous executable. Separate probes exercised the nesting and total-check quotas. The fixed-tree example compares the depth-first, level-by-level, and pooled forms on 10,000 seeded cases. Results match for all three forms. The audit counted only the 9,711 fixture allocations and four setup threads. Direct LLVM IR for the depth-first helper contains no allocation, scratch, or pool calls. [Workspace example](https://github.com/WiDuck1/Dahl/tree/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-workspaces) · [Fixed-tree example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-tree.dahl)

Two self-hosted generations produced the same LLVM IR. With only Windows system directories on `PATH`, the compiler and runtime archive reproduced byte-for-byte. The portable package ran five advanced examples and passed the simulated updater checks. The five existing C, C++, and Rust comparison kernels retained their instruction counts and matched on inputs and required traps. [Benchmark driver](tests/performance.ps1)

## Dahl 0.37 advanced language features

The Windows x64 migration suite passed 164 rejection fixtures, 136 native example runs, and 32 allocation and concurrency audit runs. Advanced examples ran at `-O0` through `-O3`. The floating-point suite verified 297 cases at each of `-O0` and `-O2`. All 23 marked website examples compiled. [Draft 0.37 specification](https://github.com/WiDuck1/Dahl/blob/1d138201226dda7a06439d205c397d4595fcba98/dahl-language-spec-0.37.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The ownership fixtures transfer arrays between protected calls and operation cases, return owners from deep and shallow handlers, and check cancellation. The array audit recorded six allocations and six frees. The local text handler ran without heap allocations. A rejection fixture checks that text borrowed from an owned string cannot enter a continuation. [Owned arrays](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/owned-handler-arrays.dahl) · [Borrowed text](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/borrowed-handler-text.dahl)

The validator checks a scalar call instruction’s type and callee, then rewrites a separate body under its original symbol. The workspace fixtures verify independent target scopes and reject nested and self-targeting requests. A failed child validator leaves the prior parent executable intact. [Build validation](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-validation.dahl) · [Child workspace](https://github.com/WiDuck1/Dahl/tree/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-workspaces)

The pooled segmented scan matched its serial reference for wrapping sums and noncommutative affine composition across four worker counts and 19 grain sizes. The tree used fixed grouping with a nonassociative kernel and covered empty and singleton inputs. The audit recorded only the 80 setup allocations and 20 setup threads. [Pooled parallel operations](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-structured.dahl)

Self-hosted generations agreed on LLVM IR. A rebuild using only Windows system directories on `PATH` reproduced the compiler and runtime archive byte-for-byte. The portable package passed the simulated updater checks and built and ran five advanced examples. The existing five C, C++, and Rust comparison kernels retained their instruction counts and matched on boundary inputs, generated inputs, and required traps. [Benchmark driver](tests/performance.ps1)

## Dahl 0.36 advanced language features

The Windows x64 migration suite passed 149 invalid-source fixtures and 124 native example runs. The advanced examples ran at `-O0` through `-O3`. The floating-point suite passed 297 cases at each of `-O0` and `-O2`. All 21 marked book examples compiled. [Draft 0.36 specification](https://github.com/WiDuck1/Dahl/blob/ef602e1965c105635b0d16899953ade6a197e19e/dahl-language-spec-0.36.md) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The row fixtures cover inferred and explicit nominal rows, cross-module aliases, independent and shared row variables, an adapter for a pure named callback, and rejection of unhandled or excluded families. Shallow delegation tests the raw result on resumption, later outward requests, and operations in both case and normal-return bodies. [Nominal rows](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/nominal-effect-rows.dahl) · [Shallow delegation](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/shallow-delegation.dahl)

The owned-string fixture moves a payload into a case, resumes with an owned string, and exercises both kinds of cancellation. A separate request cancels after descending through 101 protected call frames and growing the frame buffer. The runtime audit counted 234 allocations and releases at `-O0` and `-O2`. [Owned handler example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/owned-handler-payload.dahl)

The build example verifies a replacement through the original symbol. Rejection fixtures cover broader effects, cycles, and invalidating a fused kernel's totality. A failing validator preserves the prior executable. Multiplicity tests preserve reuse for a reusable input and reject a second call after forwarding a once-only input. Pooled gather tests repeated indexes and aggregate elements. Pooled scatter checks destination preservation on bounds, duplicate, and short-scratch failures. The indexed-operation audit counted only the three setup threads and nine setup allocations. [Build validation](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-validation.dahl) · [Modes](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/write-mode.dahl) · [Pooled indexed operations](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-indexed.dahl)

Successive self-hosted compiler generations emitted identical LLVM IR. The checked-in compiler and runtime archive reproduced byte-for-byte. The portable distribution passed the updater suite and ran six advanced examples using the bundled toolchain. The five existing C, C++, and Rust kernel comparisons retained their instruction counts and matched outputs. [Benchmark driver](tests/performance.ps1)

## Dahl 0.35 advanced language features

The Windows x64 regression suite passed 138 invalid-source fixtures and 108 native example runs. The advanced examples ran at `-O0` through `-O3`. The existing floating-point suite passed 297 cases at each of `-O0` and `-O2`. All 20 marked book examples compiled. [Regression suite](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1) · [Draft 0.35 specification](https://github.com/WiDuck1/Dahl/blob/3bd40097f037c4150570301f5621ed972681d7a4/dahl-language-spec-0.35.md)

The recursive handler fixture resumes 1,000 requests through mutually recursive scalar functions and 1,000 requests through a loop. A separate branch cancels a deeply suspended continuation. Allocation checks confirm that the growing heap frames are released after normal completion and cancellation, while the local frame cases retain zero heap allocations. [Recursive handler example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/recursive-handlers.dahl)

Build validators inspect inferred types and checked call information. The regression suite verifies that an imported module's build block stays dormant and that a failed root validator preserves the previously published executable. The typed generation example emits and calls a derived record getter. The access-mode example exercises readable and write-only arguments and rejects an attempted read through a write-only result. [Build example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/build-validation.dahl) · [Getter example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/derive.dahl) · [Modes](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/write-mode.dahl)

Stored plans pass borrow and suspension checks and retain vector lowering. Pooled scans and reductions preserve ordered affine composition across grain sizes, validate the empty identity, and agree with scalar unsigned wraparound and parity results. The pool audit counts only the four original workers and nine setup allocations. [Stored plans](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-fusion.dahl) · [Pooled prefixes](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-prefixes.dahl)

Successive self-hosted generations agreed on all six compiler components. Rebuilding with Windows system directories on `PATH` reproduced both checked-in binary artifacts byte-for-byte. The portable build and simulated updater checks passed. The existing five-kernel C, C++, and Rust comparison retained its instruction counts and matched outputs. [Code generation benchmarks](tests/performance.ps1)

## Dahl 0.34 advanced language features

The Windows x64 migration suite passed 126 invalid-source fixtures. The continuation, reflection, mode, and pooled-operation examples ran at all four optimization levels. The floating-point suite verified 297 IEEE round trips and special cases at both `-O0` and `-O2`. All 18 marked examples in the Dahl book compiled. [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1) · [Draft 0.34 specification](https://github.com/WiDuck1/Dahl/blob/21d1a4cbde79fa7d8098d43df0ea3cdbc9ab2615/dahl-language-spec-0.34.md)

The continuation suite checks two successive deep requests, independent shallow result types, implicit and explicit cancellation, named scalar calls, and multi-argument and unit operations. It also rejects reuse after consumption, including across a conditional join. Direct LLVM IR shows a native dispatch and stack storage for the local fixture. The runtime audit at `-O0` and `-O2` counted one allocation and release for the heap fixture and zero for all local cases. The larger native stack frames use Windows' `__chkstk` through `KERNELBASE.dll`. [Continuation example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/continuations.dahl)

Reflection tests cover indexed field, tuple, generic, and case payload types, canonical identity, and type checking an unevaluated operand. Locality tests exercise local and program-lifetime text and reject escape through a borrowed result. Pooled zip and stable filter tests vary the grain from 1 through 40, compare ordered outputs, and verify that empty selections and unused tails preserve their destination. The pool audit counted only the two pools' six setup threads and 15 setup allocations. [Reflection](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/derive.dahl) · [Modes](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/write-mode.dahl) · [Pool operations](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-pool.dahl)

Successive self-hosted generations emitted identical LLVM IR for all six bootstrap components. Rebuilding with only the Windows directories on `PATH` reproduced the compiler and runtime archive byte-for-byte. The portable package passed the simulated updater, cache recovery, and build suite. The five existing kernel comparisons against C, C++, and Rust retained their instruction counts and matching outputs. Those comparisons cover the existing scalar and slice kernels. [Benchmark driver](tests/performance.ps1)

## Dahl 0.33 staged language features

The native regression suite passed 117 invalid-source fixtures, including 20 new checks for compile-time execution, typed generation, const arguments, handler visibility, write-only mode, and totality restrictions. It ran the new examples at `-O0` through `-O3`. The existing floating-point suite verified 297 cases at both `-O0` and `-O2`, and the five existing C, C++, and Rust kernel comparisons retained their instruction counts and matched results. [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

The scalar compile-time example checks recursion, loops, short-circuit evaluation, typed integer arithmetic, and const specialization. The derive example checks metadata queries and generated signed and unsigned constants. The suite checks that compile-time-only functions are absent from runtime IR. A failed compile-time evaluation preserved the previously published executable. [Compile-time example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/comptime.dahl) · [Generation example](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/derive.dahl)

The handler fixtures cover several operations in one family, nested families, transformed return values, and aliases of the same exported family. The bulk fixtures check scatter preflight and unchanged destinations on failure, empty segments, and deterministic pairwise reduction. At `-O2`, the fused map emitted vector IR without an intermediate allocation. The pooled map ran 10,000 batches with varying grains. The runtime audit counted only the setup allocations and the three original worker threads. [Nested handlers](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/nested-handlers.dahl) · [Effect aliases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/effect-aliases/main.dahl) · [Preflight](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-preflight.dahl) · [Fusion](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-fusion.dahl) · [Pool maps](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/examples/parallel-pool.dahl)

Two self-hosted generations agreed on LLVM IR. A rebuild from the checked-in seed reproduced both native binaries byte-for-byte using only Windows system directories on `PATH`. All 16 marked book examples compiled. The portable package passed the simulated updater checks and built and ran all eight new examples. General continuations, arbitrary typed code rewriting and build hooks, polymorphic modes, and the remaining pool-backed operators are outside these results. [Draft 0.33 specification](https://github.com/WiDuck1/Dahl/blob/5e8437c8808a359c4c2ce8f7ecc67e69b835c44b/dahl-language-spec-0.33.md)

## Dahl 0.32 advanced language features

The Windows x64 regression suite passed 97 invalid-source fixtures, including 15 new checks for effect rows, handler restrictions, modes, reflection, and bulk operations. The new runnable examples and native differential fixture passed at all four optimization levels. The fixture exercises 1,120 seeded input cases at each level, across lengths 0 through 69, and compares bulk maps, ordered folds, wrapping reductions, and prefix operations with scalar reference loops. The existing floating-point suite passed 297 cases at both `-O0` and `-O2`. [Dahl fixture](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/advanced-language.dahl) · [Regression driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1) · [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json)

The in-place bulk-map fixture emitted vector operations at `-O2` with no allocation, free, or thread calls in its optimized LLVM IR. The once-callable fixture emitted no runtime ownership flag or heap calls in the raw IR. The out-of-bounds gather probe trapped at every optimization level. The language book's 15 marked examples compiled with the 0.32 compiler. The existing five-kernel C, C++, and Rust comparison retained its instruction counts, matching outputs, and required traps.

Two successive self-hosted generations agreed on LLVM IR for all six bootstrap components. A rebuild from the new seed reproduced the compiler and runtime archive byte-for-byte with only Windows system directories on `PATH`. The portable package passed the build, cache recovery, standalone command, and simulated update checks. Its four new examples built and ran in that environment. These tests cover the implemented 0.32 subset. General continuation frames, arbitrary compile-time execution and code generation, richer mode inference, and explicit worker-pool bulk operations remain outside this verification. [Versioned specification](https://github.com/WiDuck1/Dahl/blob/78ec522c8f955e4df10c925d87e17ef8940bfb6b/dahl-language-spec-0.32.md)

## Windows runtime and executable dependencies

`runtime.dahl` supplies memory operations, allocation, UTF-8 processing, numeric formatting and parsing, arena reservations, threading, locking, worker queues, and cooperative task scheduling. `startup.dahl` provides the Windows executable entry point. The driver and linker run inside the compiler, which creates PE import tables from built-in Windows API declarations. [Runtime source](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/runtime.dahl) · [Startup source](startup.dahl) · [Compiler driver](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/driver.dahl) · [Linker](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/linker.dahl)

GNU `objdump` showed only `KERNEL32.dll` and `SHELL32.dll` in the compiler's PE import table. The 28 example builds, the two builds of the stock API harness, and the audited executables imported only `KERNEL32.dll`. No build in that set imported a CRT DLL or an `api-ms-win-crt-*` contract. [PE import checks](evidence/migration.txt)

## Dahl 0.31 direct LLVM backend

The backend calls the official Windows x64 LLVM 20.1.2 C API DLL from Dahl. The tested DLL imports `KERNEL32.dll`, `ADVAPI32.dll`, and `ntdll.dll`. It runs the `default<O0>` through `default<O3>` LLVM pipelines for `x86_64-unknown-windows-gnu` on the baseline `x86-64` CPU. The compiler imports only `KERNEL32.dll` and `SHELL32.dll`. Audited programs import only `KERNEL32.dll` and can run with no Dahl toolchain. [LLVM bindings](llvm.dahl) · [Upstream build](https://github.com/llvm/llvm-project/releases/tag/llvmorg-20.1.2)

A Windows file watcher on the output and `TEMP` directories recorded one file creation on a cache-disabled native build. Dahl renamed that file to the requested executable. No IR or object file appeared in the trace. The portable test also checks all output modes and optimization levels, object-cache reuse without LLVM, regeneration after a corrupt cache or changed DLL timestamp, clear diagnostics for a missing DLL or export, and preservation of a previous executable on failure. Raw IR emission, standalone linking, and archive writing passed with an invalid LLVM path. [Portable test](../release/test-windows.ps1)

The 0.30.0 portable ZIP was migrated in place from a separately extracted, checksum-verified 0.31.0 ZIP. The original launcher reported 0.31.0 and built a sample, and the project file was intact. The updater test also simulated later GitHub releases, reuse of the existing LLVM cache, downloading a changed toolchain, and rejection of invalid checksums.

The language regression suite passed at `-O0` and `-O2`, including 82 invalid-source fixtures, error and ownership cleanup, and thread and async cases. The floating-point suite verified 297 round trips and special values at both levels. The five performance kernels had byte-identical raw IR in 0.30 and 0.31 and the same normalized machine instructions at `-O2`. On the existing C, C++, and Rust probe, all four versions matched the boundary and deterministic-input results. Dahl’s optimized instruction sequences matched Clang’s C and C++ for all five kernels and Rust’s for three. The two timed kernels ran in the same range across languages on this machine. [Language tests](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1) · [Floating-point tests](tests/float.ps1) · [Code-generation tests](tests/performance.ps1)

### Compiler build times

The benchmark alternated the two native compiler executables over 13 measured runs per case after warm-up on one Windows x64 machine. Both used LLVM 20.1.2 at `-O2`, via the prior Clang-mode process in 0.30 and via the C API DLL in 0.31. A clean build used a new output path. The unchanged and edited builds reused that path. The larger bundle had ten modules and 160 exported functions. The bootstrap front-end row used `--emit object`, which regenerates the requested object on every invocation.

| Build | 0.30 median (min–max), ms | 0.31 median (min–max), ms | 0.30 / 0.31 median peak commit, MiB |
| --- | ---: | ---: | ---: |
| Hello, clean | 62.1 (53.4–78.3) | 32.6 (26.7–63.0) | 8.9 / 17.3 |
| Hello, unchanged | 18.8 (17.6–21.8) | 17.4 (14.6–31.7) | 5.8 / 5.8 |
| Hello, edited | 63.1 (46.9–75.0) | 27.8 (26.3–35.1) | 8.9 / 17.3 |
| Bundle, clean | 162.0 (147.4–191.0) | 84.5 (78.0–112.2) | 12.9 / 19.7 |
| Bundle, unchanged | 77.3 (46.3–98.4) | 48.0 (41.8–63.0) | 8.2 / 8.2 |
| Bundle, edited | 161.0 (145.4–173.1) | 78.5 (73.6–137.4) | 12.9 / 19.7 |
| Bootstrap front end, clean | 1,877.2 (1,861.8–1,978.3) | 1,488.1 (1,437.2–1,683.0) | 106.6 / 120.1 |
| Bootstrap front end, unchanged | 1,882.7 (1,839.2–2,011.7) | 1,479.8 (1,441.6–1,557.9) | 106.8 / 120.1 |
| Bootstrap front end, edited | 1,851.3 (1,836.1–2,139.6) | 1,470.2 (1,449.2–1,583.4) | 106.8 / 120.1 |

Windows job accounting recorded one process for every 0.31 invocation. The 0.30 cache misses and explicit object builds recorded two. Peak commit measures the whole job, including any code-generation child. On this machine the in-process backend used more committed memory during LLVM work and the same memory on unchanged native builds. These are compiler timings. The runtime probe above measured the generated programs separately.

A second comparison alternated seven measured runs of a complete bootstrap generation. Both backends built the same five 0.30 bootstrap sources, linked with the same Dahl 0.30 linker, and ran the generated compiler to archive its runtime. The edited case changed a front-end diagnostic. The unchanged case still explicitly rebuilt the five object files, as the bootstrap requests.

| Bootstrap generation | 0.30 median (min–max), ms | 0.31 median (min–max), ms | 0.30 / 0.31 median peak commit, MiB |
| --- | ---: | ---: | ---: |
| Clean | 2,962.4 (2,912.3–3,040.1) | 2,264.4 (2,194.0–2,377.2) | 106.7 / 120.1 |
| Unchanged | 2,893.1 (2,842.0–2,940.2) | 2,210.6 (2,139.5–2,314.9) | 106.8 / 120.1 |
| Edited | 2,893.7 (2,846.4–2,928.0) | 2,215.5 (2,176.9–2,261.1) | 106.8 / 120.1 |

## Self-hosting

Dahl 0.31 rebuilt the compiler with only Windows system directories on `PATH` and `DAHL_LLVM_TOOLCHAIN` selecting the DLL. The compiler and runtime archive reproduced byte-for-byte using the resulting executable as the seed. Successive generations emitted byte-identical LLVM IR for the front end, driver, linker, LLVM bindings, runtime, and startup. Both the compiler’s COFF objects and its inline assembly used the same in-process backend as user programs.

```powershell
.\bootstrap\rebuild.ps1 -WorkDir build\native-bootstrap
```

## Incremental linking

A clean build of a small printing program linked three objects. Rebuilding it to the same path reused all three. Changing the printed integer reused two objects, and the result matched a cache-disabled build byte-for-byte. Replacing both cache files with invalid data recovered the same executable. A separate object containing a global function pointer produced a `DIR64` base relocation and ran successfully. A malformed COFF input was rejected before replacing the previous executable.

On the Windows x64 development machine, the following elapsed times are medians of 17 builds per case through the portable PowerShell launcher, using Zig 0.15.2 for LLVM. The changed fixture replaced one three-digit print argument on each build. Each measurement includes compilation and linking. The unchanged fixture followed an initial warm-up build.

| Build of the same small program | Dahl 0.26 | Dahl 0.27 |
| --- | ---: | ---: |
| One integer changed | 337.9 ms | 165.7 ms |
| Generated IR unchanged | 307.6 ms | 62.1 ms |

The portable package test checks that a changed build executes the new code and produces the same bytes with caching enabled or disabled. [Portable package test](../release/test-windows.ps1)

## Language features migrated to Dahl

The 0.30 error-handling suite exercises left-to-right propagation, exactly-once evaluation, short-circuiting, inferred return types, chained postfix operations, and move-only payloads. At `-O0` and `-O2`, the allocation audit counted matched allocations and frees through interrupted calls, tuple and record construction, formatted strings, and discarded results. The suite also covers arena reuse, lock release, worker and task group cleanup, and propagation inside an inline lambda. [Error-handling tests](tests/error-handling.dahl)

The rejection suite checks both type names for a mismatched error and covers unsupported operands, ambiguous inference, use after move, escaping borrows, and missing cleanup effects. The warning fixture checks three statement locations and confirms that explicit discard does not warn. A division by zero inside the operand of `?` traps at both tested optimization levels. A checked scalar probe using `?` and its handwritten `match` equivalent produced the same x64 instructions at `-O2`, after normalizing branch addresses and alignment padding. [Rejection cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/rejections.json) · [Warning fixture](tests/result-warnings.dahl) · [Trap fixture](tests/result-trap.dahl)

The 0.29 compiler builds manifest-free directories and selects `main.dahl` or `lib.dahl` by default. The migrated Cavern example builds both from its directory and from a source file under `src/`. Both builds resolve the game's local imports and the dependency's imports from their respective bundle roots. Focused checks covered dependency alias precedence, canonical file identity, nested bundle boundaries, and missing import diagnostics. [Cavern manifest](../examples/shared-bundles/cavern/bundle.toml) · [Migration tests](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The 0.28 bundle example runs at `-O0` and `-O2`. A multi-file check passed the same exported record type through different aliases and qualified paths across an entry file, a declared child module, and nested bundle modules. The check also ran through a manifest whose entry file sits under `src/`. Negative cases rejected duplicate aliases, private member access, and aliases used outside their importing file. A missing nested file diagnostic included the written import and its resolved path. [Bundle example](../examples/bundles/main.dahl)

With Python absent from `PATH`, the native compiler built and ran 14 examples at `-O0` and `-O2`. A Dahl harness imported the original `simulation.dahl` and `draft10.dahl` sources and exercised their APIs at both optimization levels. The suite also built and listed the `gameMath` archive. The compiler rejected all 64 invalid source fixtures and both invalid manifest fixtures, which test private access and a dependency cycle. [Migration log](evidence/migration.txt)

At both optimization levels, the entry-point tests observed status `0` for explicit `return 0` and fallthrough, and status `1` for explicit `return 1`, including inside a branch. The compiler rejected a bare `return` in the entry point and fallthrough in an ordinary function returning `i32`. [Entry-point cases](https://github.com/WiDuck1/Dahl/blob/de48f11c0022af98d54c0f4e8d15656f2da26fe6/bootstrap/tests/migration.ps1)

The 0.23 comment example ran at both optimization levels. It covers inline and multiline blocks, statement boundaries, indentation, and comment markers inside text. The lexer rejected unclosed blocks at their opening `##`. The original benchmark kernels and the loop and tuple example emitted byte-identical direct LLVM IR in 0.22 and 0.23. [Comment example](examples/comments.dahl)

The instrumented Dahl runtime counted matched allocations and frees in the string, reference, arena, worker, and task tests. UTF-8 validation of malformed input made no allocation. The arena case used only the two backing allocations in the fixture and exercised cursor restoration after an early return. The allocation and thread counts stayed at the expected totals through two pooled batches. The async test observed overlapping timers, zero native threads, and cleanup of the uncollected result. These checks passed at both optimization levels. [Audit startup](tests/audit-startup.dahl)

At each optimization level, 297 IEEE binary32 and binary64 inputs round-tripped through Dahl's decimal parser and formatter. The suite checked exact halfway rounding, subnormal values, signed zero, and the spelling of infinities and NaN. [Float test results](evidence/float.txt)

The 0.24 example exercised replacement field ordering, formatting, nested strings, typed literals in calls and block headers, and signed-byte limits. The allocation audit matched allocations and frees through nested formatting and buffer growth. Fixed-point results matched an independent reference on 320 inputs at both optimization levels. Equivalent suffix and colon literals for `u32`, `i8`, and `f32` emitted byte-identical LLVM IR. [Formatted strings example](examples/formatted-strings.dahl)

The 0.25 range example covers default and explicit steps, exclusive bounds, descending loops, integer limits, and argument evaluation order. Results matched Python's `range` for 393 cases over Dahl's five integer types at `-O0` and `-O2`. A dynamic zero step trapped before the body even on an empty range. The default-step range fold and slice sum produced byte-identical direct LLVM IR in 0.24 and 0.25. [Range example](examples/loops-tuples.dahl)

The optimized LLVM for `advance` writes updated positions into the input buffer, returns the original pointer and length, and has no calls to allocate or free memory. The optimized LLVM for `creditDestination` compares the destination to the array length once before the loop. An invalid destination leaves the buffer unchanged. Checked addition still traps on overflow. [Particle IR](evidence/particles-O2.ll) · [Indexed-view IR](evidence/indexed-O2.ll)

```powershell
.\bootstrap\tests\migration.ps1 -WorkDir build\migration-verification
.\bootstrap\tests\float.ps1 -WorkDir build\float-verification
```

## Machine code compared with C, C++, and Rust

The test uses Windows x64, default x86-64 features, and `-O2`. Dahl and the Clang C and C++ baselines use LLVM 20.1.2. Rust 1.89.0 uses LLVM 20.1.7. The disassembly comparison strips alignment NOPs and normalizes branch addresses.

| Kernel | Dahl instructions | C | C++ | Rust |
| --- | ---: | --- | --- | --- |
| Wrapping integer mix | 3 | Identical | Identical | Identical |
| Saturating damage calculation | 4 | Identical | Identical | Identical |
| Checked slice read | 5 | Identical | Identical | 6 instructions, including a second `ud2` in the trap block |
| Wrapping integer sum | 33 | Identical | Identical | 33 instructions in a different sequence |
| In-place float translation | 29 | Identical | Identical | Identical |

The probes matched outputs across all four implementations for 16 slice lengths, including empty slices and vector tails, and for over 500 scalar input pairs. Dahl preserved bounds, overflow, and signed-division traps at `-O0` and `-O2`. LLVM vectorized both loops. [Disassembly](evidence/instructions.txt) · [Direct LLVM IR](evidence/kernels-direct.ll) · [Optimized LLVM IR](evidence/kernels-O2.ll)

The timing probe used 4,096 elements per call and 12,000 calls per sample. It rotated compiler order and took medians over nine measured rounds after warm-up. Timing varied on the host even when the normalized instructions matched. The instruction comparisons establish code generation parity for these kernels.

| Compiler | Wrapping sum, ns per call | Float translation, ns per call |
| --- | ---: | ---: |
| Dahl | 139.842 | 153.925 |
| C | 138.875 | 162.500 |
| C++ | 137.808 | 161.658 |
| Rust | 140.250 | 162.508 |

[Performance log](evidence/performance.txt) · [Raw timing samples](evidence/timings.txt)

The comparison harness uses PowerShell, Rust for `x86_64-pc-windows-gnu`, GNU `objdump`, and the same LLVM and linker tools.

```powershell
.\bootstrap\tests\performance.ps1 -WorkDir build\performance
```

## For-loop and tuple code generation in 0.22

The comparison uses Windows x64 and `-O2`. Dahl and the C and C++ baselines use Clang/LLVM 20.1.2 through Zig 0.15.2. Rust 1.89.0 uses LLVM 20.1.7. The baselines use the same wrapping unsigned arithmetic, with a C struct, C++ `std::tuple`, and a Rust tuple for the aggregation case. Rust uses ordinary range and slice iteration. The output checks matched for 4,100 slice lengths and 1,024 scalar input cases, including empty and reversed ranges. [Dahl example](examples/loops-tuples.dahl)

| Kernel | Dahl instructions | C | C++ | Rust |
| --- | ---: | --- | --- | --- |
| Half-open range fold | 33 | Identical | Identical | 57 |
| Wrapping sum over a slice | 33 | Identical | Identical | 39 |
| Return and destructure a pair | 5 | Identical | Identical | Identical |

The comparison removes alignment NOPs and normalizes branch targets. LLVM vectorized the slice reduction. The loop and tuple kernels made no calls to allocate or free memory. In the tuple kernel, LLVM eliminated the aggregate and its helper call entirely. [Normalized disassembly](evidence/loops-tuples-instructions.txt)

The aligned timing run rotated the compiler order over nine measured rounds after two warm-ups, with 16,000 calls per sample. The values below are medians across five runs, in nanoseconds per call. They describe this host and these kernels. [Timing samples](evidence/loops-tuples-timing.txt)

| Compiler | 64 range items | 4,096 range items | 4,096/4,097 slice elements |
| --- | ---: | ---: | ---: |
| Dahl | 6.287 | 756.344 | 289.381 |
| C | 6.287 | 803.438 | 292.906 |
| C++ | 6.412 | 768.031 | 273.869 |
| Rust | 9.469 | 943.869 | 290.931 |

## Scope of the migration

The native implementation runs the migrated language features without a Python fallback. The tests establish compatibility for the shipped examples and the recorded rejection cases. Conservative lifetime analysis, concrete worker entry points, and limited nested writes and recursive owned destructors still restrict some draft 0.25 programs. The executable and runtime target Windows x64.
