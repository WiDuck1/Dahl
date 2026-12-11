# Dahl Language Specification

**Draft specification 0.65**

## 1. Purpose and scope

Dahl is a statically typed, functional-first language for general-purpose native software, including games, simulations, desktop applications, services, and command-line tools. A design goal is for functional abstractions to match the runtime performance of equivalent imperative code. Dahl combines pure functions with explicit ownership, effects, and memory allocation. An update can consume an owned array, change its elements in place, and return the same buffer to the caller.

The source uses indentation to group code. A colon opens a block, and returning to the previous indentation level closes it. This function declares its parameter and result types. The compiler infers that its effect set is empty.

```text
def healthAfterHit(health: u32, damage: u32) returns u32:
    if damage >= health:
        return 0
    return health - damage
```

The current native compiler targets Windows x64. This draft covers local bundles, compile-time evaluation and reflection, scoped threads and worker pools, mutexes, and cooperative async tasks. A public bundle registry and a concrete foreign-function interface are future design topics.

## 2. Source syntax and evaluation

- Source files use UTF-8 and the extension `.dahl`. Identifiers match `[A-Za-z_][A-Za-z0-9_]*` and are case sensitive. A newline separates statements. Inside parentheses, brackets, or braces, newlines are whitespace and continuation lines can be aligned for readability.
- Keywords are lowercase, such as `def`, `with`, and `await`. Built-in names and example identifiers use lower camel case, such as `array`, `tryFilled`, `mutableSlice`, and `healthAfterHit`. For multiword names, the first word starts with a lowercase letter and each later word starts with a capital. User-defined identifiers follow the identifier rules above.
- A block header ends with `:`. The next line with code must be indented further than the header. Sibling lines in a block start at the same indentation level, and top-level declarations start at the left margin. Dedenting must return to an existing enclosing level, and the compiler closes any open blocks at the end of the file. Indent with spaces. The examples use four spaces per level. An unexpected indent, an unmatched dedent, or a tab in indentation is a compile error. Use `pass` for a statement block that intentionally does nothing.
- `name = value` introduces a mutable local when no local binding of that name is visible. The compiler infers its type and scopes it to the current block. The initializer is checked before the binding becomes visible.
- If a local binding is visible, `name = value` assigns to the nearest one. It must be mutable, and the new value must have its type. This also reinitializes a mutable binding after a move. Assignment never writes a module declaration.
- The compiler can warn when a bare assignment creates an unread local whose name is one edit from a single visible mutable local. Further assignments alone leave a local unread. A read in a nested scope counts toward the binding it resolves to. Names beginning with an underscore are exempt. The warning leaves the program and its exit status intact.
- `name += value`, `name -= value`, and `name *= value` update an existing mutable numeric local. The compiler reads the local first, evaluates the entire right-hand side once, applies the corresponding arithmetic operator, and stores the result. For example, `total += a + b` behaves as `total = total + (a + b)`. Ordinary traps, type checks, evaluation order, and cleanup apply. Compound assignments target named locals in functions and in compile-time, quoted, and resumable handler code where the explicit read, operator, and assignment are available.
- `const name = value` introduces an immutable local. Its initializer can run at runtime, and the declaration may shadow an outer binding. The compiler rejects a second declaration of the same name in the same block. Use a different name to introduce a separate mutable local in a nested block. Both declarations require an initializer and accept a type annotation, as in `const limit: i32 = 10` or `speed: f32 = 4.0`. A typed mutable declaration requires a fresh name.
- In a named function header, each parameter can be written as `name` or `name: valueType`. Add `returns valueType` to specify the result explicitly. The compiler infers omitted types under the rules in §4. Omit `uses` to infer effects, list the allowed effects with `uses`, or write `pure def` to require an empty effect set (§6). Use `async def` for an async function (§8). `return value` returns explicitly. A bare `return` requires a `unit` result. Falling through the function body is allowed for `unit` functions and the executable entry point (§3). An expression of type `unit` can be a statement on its own.
- `if condition:` runs its body when the condition is true. Optional `elseif condition:` and `else:` headers align with the `if`, and only the first matching body runs. `while condition:` checks the condition before each iteration. Both constructs require a `bool` condition. `break` exits the innermost loop and `continue` starts its next iteration. `scope:` creates a nested lexical scope.
- `match value:` selects the first matching arm. Each arm header is indented under `match`, and each arm body is indented beneath its own header. A variant pattern can bind payload names, as in `case hitResult.alive(health):`. A match must cover every variant or have an `else:` arm aligned with the `case` arms. A match on a move-only value uses `match move value:` and transfers its payload into the selected arm.
- Values and call arguments are evaluated eagerly, left to right. `and` and `or` short-circuit and take boolean operands. In descending precedence, expressions bind by postfix calls, fields, indexing, and `?`, then unary operators such as `not`, unary `-`, `move`, `borrow`, and `await`, then `*` and `/`, then `+` and `-`, then comparisons and equality, then `and`, then `or`. Postfix operations chain from left to right. Arithmetic operators at the same precedence associate left to right. Assignment is a statement.

### Named arguments

A direct call to a named Dahl function can label arguments with `parameter = expression`. Arguments follow declaration order. A call can start with positional arguments and continue with labeled ones. Every remaining argument after the first label needs a label. Imports, aliases, and generic instantiations retain the declaration's parameter names. A published parameter name is part of the source interface for labeled callers. Callable values use positional arguments.

```dahl
pure def add(start: i32, bonus: i32) returns i32:
    return start + bonus

def main():
    print(add(start = 10, bonus = 3))
```

The compiler resolves labels before checking each argument's type. Labels leave argument evaluation left to right, using the same effects, ownership transfers, and native calling convention as the positional form. Direct compile-time and resumable calls support labels where the existing call supports them. A quoted call can use labels when its target is a directly reflected function. A spliced callable selected by an evaluated expression uses positional arguments.

The supported intrinsic labels are `allocator, workerCount, jobCapacity, jobBytes` for `pool.new`, `pool, input, output, kernel, grain` for `par.mapIntoOn`, and `pool, input, output, predicate, grain, mask, counts` for `par.filterIntoOn`. `print` uses positional values.

### Comments

A single `#` outside a double-quoted text literal starts a line comment that ends at the newline or end of file. Two consecutive hashes, `##`, start a block comment that ends at the next `##`. A block can span any number of lines and cannot nest. Its contents are ignored, including quotes and single hashes. An unclosed block is a compile error at its opener. Hashes inside a text literal are literal characters.

Comments can appear where whitespace is allowed. Code can resume on the same line after a closing `##`. Newlines inside a block comment follow the same statement and delimiter rules as other newlines. Blank lines and lines containing only comments leave indentation unchanged. On a physical line that contains code, the leading spaces determine its indentation, even when a block comment precedes the first token. The old `--` spelling is parsed as two minus signs.

```dahl
# Explain the purpose of this function.
pure def bonus(score: u32) returns u32:
    ##
    This comment can span several lines.
    ##
    return score + ## fixed bonus ## 5
```

### For loops

`for index in (start, stop):` uses a step of `1`. To choose another step, write `for index in (start, stop, step):`. The compiler evaluates the supplied expressions once from left to right before entering the loop. The bounds and explicit step must have the same integer type, which is also the type of `index`. A trailing comma is allowed.

Iteration starts at `start`. A positive step visits values strictly below `stop`, and a negative step visits values strictly above it. A negative step requires a signed integer type. If `start` already equals or lies beyond `stop` in the direction of the step, the body runs zero times. A zero step traps before the first iteration, even for equal bounds. If advancing would overflow the index type, the loop ends. The compiler lowers the range header directly to a loop.

`for value in items:` visits an array, slice, or a reference to either in increasing index order. The compiler evaluates the source once and retains a shared borrow for the loop. Each iteration copies its element. Elements must be copyable data without borrowed storage. The source remains readable through shared access and cannot be mutated or moved while the loop is active. The borrow ends when the loop exits. A buffer iteration cannot suspend while that borrow is active.

The iteration binding is immutable and scoped to the body. Use `for (x, y) in points:` to bind each element of a sequence of pairs by position. `continue` ends the current iteration and advances to the next one. `break` leaves the innermost loop. Both perform normal cleanup for the scopes they leave. Iteration itself allocates no heap memory and contributes no effects. Any effects from evaluating or cleaning up the source, and from running the body, follow the ordinary rules. The loop test proves each element access in bounds, so iteration needs no separate element bounds check.

```dahl
pure def countdownTotal():
    total = 0
    for value in (7, 0, -2):
        total = total + value
    return total

pure def total(first, stop):
    sum = 0
    for value in (first, stop):
        sum = wrappingAdd(sum, value)
    return sum

pure def totalSlice(values: slice<u32>):
    sum = 0
    for value in values:
        sum = wrappingAdd(sum, value)
    return sum
```

## 3. Bundles, libraries, and modules

A **bundle** is a directory containing Dahl modules. A **module** is a `.dahl` source file. A bundle can group local modules, build an executable with a `main` function, or expose a library. A buildable bundle may contain one library and multiple named executables. Each executable links the libraries it uses into a native program using the compiler's target toolchain.

### Build roots and targets

A directory build uses the selected directory as its bundle root. A file build uses the selected file as the target entry and the nearest enclosing directory with a `bundle.toml` as its bundle root. For a file with no enclosing manifest, the directory containing that file is the bundle root.

| File at a bundle root | Default target |
|---|---|
| `main.dahl` | An executable named `main`. |
| `lib.dahl` | The library and its public entry module. |

A directory build selects the sole executable by default. Use `--target NAME` to select one of several executables, or `--library` to select the library. A bundle with only a library builds that library by default. A requested target must exist. A directory with neither kind of target is a build error. A directory's `bundle.toml` can also be passed directly to select targets from that bundle.

### Manifest and dependencies

A bundle can have a `bundle.toml` file. The `cavern` example uses one to name its executable and a sibling `gameMath` dependency.

```toml
[bundle]
name = "cavern"
version = "0.1.0"

[executables]
cavern = "src/main.dahl"

[dependencies]
math = { path = "../gameMath" }
```

`[bundle]` contains optional metadata. A supplied `name` is a Dahl identifier and a supplied `version` has three numeric components. `[library]` names the library root with the `root` key and takes precedence over `lib.dahl`. `[executables]` maps target names to entry files and replaces the default `main` target. Target paths are relative to the bundle root and must point to `.dahl` files inside it. An executable in a named bundle can access its library's public interface through the bundle name.

A dependency key such as `math` is the alias used in source. Its `path` names a bundle directory relative to the manifest. That bundle must have a library target. Each bundle can use its direct dependency aliases. The compiler resolves dependencies by canonical directory and rejects cycles before compiling targets. Names use the identifier rules in §2. The qualifiers `root`, `self`, and `parent` are reserved, and dependency aliases must differ from the bundle's own name.

### Module files and imports

A root file is itself a module. A declaration such as `module vector` loads `vector.dahl` from that module's directory. A root module's directory is the directory containing its root file. A child module named `vector` uses the subdirectory `vector/` to find its own children. For example, `module units` declared in `src/vector.dahl` loads `src/vector/units.dahl`. The compiler reports a missing declared module file at its declaration. Files enter compilation through a target root, module declaration, or bundle import.

A module may contain modules, imports, named functions, records, enums, and constants. Names can refer to declarations elsewhere in the same module regardless of source order. Constants have the form `constant name: valueType = value`. Their initializers are literals or tuple, record, or enum constructions composed of literals, so module loading has no runtime initialization order.

| Syntax | Meaning |
|---|---|
| `import math.vec2` | Bring the dependency's exported `vec2` into this module. |
| `import math.vec2 as vector` | Bring the same declaration into scope with a local name. |
| `import root.combat.applyDamage` | Start the path at the current library or executable root. |
| `import parent.types.direction` | Start the path at the enclosing module. `self` starts at the current module. |
| `export import root.vector.vec2` | Make an existing exported declaration available through this module's public interface. |
| `import ui.hud` | Load `ui/hud.dahl` and qualify its members with `ui.hud`. |
| `import ui.menu as menu` | Load `ui/menu.dahl` and qualify its members with `menu`. |

Paths beginning with `root`, `self`, `parent`, a direct dependency alias, or the bundle's own library alias use ordinary module lookup. Later components select declarations. `root` selects the target's entry module and `parent` is available in declared child modules. A single-name import such as `import menu` looks up a module already in scope. `import menu as controls` gives such a module another local name.

### Bundles and import aliases

A dotted filesystem import resolves from the bundle root that owns the importing file. Each component before the last names a directory and the last names a file with `.dahl` appended. For example, `import ui.widgets.button` resolves to `ui/widgets/button.dahl` under that root. A dependency resolves its own filesystem imports from its own root. A dependency alias takes precedence over a local directory with the same name.

A directory with its own `bundle.toml` establishes a boundary. A filesystem import stays within its owning bundle. To access another bundle, use a declared dependency and its public exports.

Use the full path to qualify members after an unaliased bundle import, as in `ui.hud.draw()`. Append `as alias` to use a shorter name in the importing file. Different files can use different names for the same module. Two distinct targets bound to the same alias in a file are a compile-time conflict, as are collisions with declared module names or reserved roots. An `export` or `internal` bundle or single-name module import requires an alias and follows the ordinary visibility rules. Local bindings may shadow import names inside a function.

The compiler resolves imports and checks visibility at compile time. Imports of the same canonical source path share a module under its owning bundle. A file reached under two different bundle roots produces a conflicting ownership error. A missing filesystem import diagnostic includes the written import path and the filesystem path tried. A cycle of aliases or re-exports is a static error.

For a project with `main.dahl`, `ui/menu.dahl`, `debug/menu.dahl`, and `ui/hud.dahl`, the entry file can use both menu modules.

```dahl
import ui.menu as menu
import debug.menu as debug_menu
import ui.hud

def main() returns i32:
    menu.show()
    debug_menu.show()
    ui.hud.draw()
    return 0
```

### Visibility and a shared bundle example

Declarations are private by default and accessible within the declaring module and its descendants. `internal` allows access from all modules in the same library or executable target. `export` permits access through a public path, including from another bundle. Each component of a path must be accessible from the use site. An exported declaration inside a private module can be re-exported by a module that can access it. An export cannot widen the visibility of a private or internal declaration. When an exported signature mentions a named type, that type must be reachable through a public path.

Record fields follow the same visibility rules. Construction from another module requires access to all fields. An exported record can keep its fields private and offer an exported constructor or accessor. Enum variants are visible wherever the enum is visible.

The `gameMath` library declares its entry file in the manifest.

```toml
# gameMath/bundle.toml
[bundle]
name = "gameMath"
version = "0.1.0"

[library]
root = "src/lib.dahl"
```

```text
# gameMath/src/lib.dahl
module vector
export import root.vector.vec2
export import root.vector.horizontal

# gameMath/src/vector.dahl
import directions.planar as planar

export record vec2:
    export x: f32
    export y: f32

export def horizontal(speed: f32) returns vec2:
    return vec2 { x = speed, y = planar.zero() }

# gameMath/directions/planar.dahl
export pure def zero() returns f32:
    return 0.0
```

The game's manifest assigns the alias `math` to that library. The library resolves `directions.planar` under `gameMath/`. The executable resolves `scenery.wind` under `cavern/`.

```text
# cavern/src/main.dahl
import math.vec2
import math.horizontal
import scenery.wind as weather

def main():
    const wind: vec2 = horizontal(weather.speed())
    if wind.x <= 0.0:
        return 1

# cavern/scenery/wind.dahl
export pure def speed() returns f32:
    return 12.0
```

Every executable root declares a synchronous, non-generic `main` with no parameters. The result type is `i32` whether the function spells it out with `returns i32` or omits the annotation. The return value becomes the process exit status. Reaching the end of the body performs normal cleanup and implicitly returns `0`. Explicit returns such as `return 0` and `return 1` exit immediately after normal cleanup. A bare `return` is a type error in the entry point. The function can infer or specify effects like any other function.

Libraries expose resolved function types and effective effect sets through their exported interface. The build resolves inferred types and effects within the library before checking its callers.

## 4. Types and values

| Form | Meaning |
|---|---|
| `bool`, `unit`, `i8`, `i32`, `u8`, `u32`, `usize`, `f32`, `f64` | Booleans, the unit type, and fixed-width numbers. `usize` is an unsigned integer with the target's pointer width. |
| `record vec2:` | A named record with indented field declarations. Construct a value with `vec2 { x = 0.0, y = 1.0 }`, providing each field exactly once. Field initializers run in the order written. |
| `(u32, bool)` | A structural tuple type with ordered elements. Construct a value with `(7, true)` in a matching type context. |
| `enum hitResult:` | A tagged union with indented variant declarations such as `case alive(health: u32)` or `case dead`. Form a value with `hitResult.alive(5)` or `hitResult.dead`. |
| `array<itemType>` | An owner of a contiguous buffer of elements. Its length is fixed at creation. |
| `ref itemType`, `ref mut itemType` | A shared read-only reference or an exclusive mutable reference. |
| `slice<itemType>`, `mut slice<itemType>` | Shared and exclusive views of a contiguous sequence with a runtime length. |
| `text`, `string` | An immutable UTF-8 view and a move-only owner of UTF-8 data, respectively. |
| `typeInfo` | A copyable handle to an immutable runtime type descriptor. |
| `option<itemType>`, `result<itemType, errorType>` | Built-in tagged unions with `option.some(itemType)` and `option.none`, or `result.ok(itemType)` and `result.err(errorType)`. |
| `def(itemType) returns outputType uses io` | A callable type. Calling it may perform any stated effect. |
| `mutex<itemType>` | A move-only owner of data accessed through a lock. |
| `pool` | A move-only owner of persistent native worker threads and preallocated job storage. |

Thread and task handles have compiler-inferred types. A handle is tied to the group that created it and can be used once to collect its result.

Generic parameters follow the declared name in angle brackets. `def identity<itemType>(value: itemType) returns itemType:` introduces a type parameter. A constraint such as `itemType: copy` requires an implicitly copyable type. A call infers type arguments from its arguments and expected result type when those determine a unique answer. For example, `const mask: array<u8> = ...` gives the element type explicitly. Generic operations must be valid under the declared constraints.

### Short enum cases

Use a leading dot when the surrounding code supplies a concrete enum type. A pattern such as `case .alive(health):` takes its enum type from the matched value. A constructor such as `return .ok(port)` can take it from a declared result, local, parameter, or field type. The type context must determine the enum and its generic arguments independently of the short case. Use a qualified name or add an annotation when the type is still ambiguous.

Short and qualified cases follow the same payload, visibility, ownership, and exhaustiveness rules. They count as duplicates when they name the same case in one match. Compile-time code can use the short forms with the enum values already supported by its evaluator.

```dahl
enum hitResult:
    case alive(health: u32)
    case dead

pure def applyDamage(health: u32, damage: u32) returns hitResult:
    if damage >= health:
        return .dead
    return .alive(health - damage)

pure def healthRemaining(hit: hitResult) returns u32:
    match hit:
        case .alive(health):
            return health
        case .dead:
            return 0
```

### Tuples

Tuples have one to eight ordered elements. Two tuple types are identical when their lengths and element types match in order. A trailing comma distinguishes `(value,)` from a parenthesized expression. Tuple literals evaluate elements once, left to right. A tuple annotation supplies the expected type for each position. Without an annotation the compiler uses each element's resolved or default type and may need annotations for otherwise ambiguous elements.

Use a numeric projection such as `pair.0` or `pair.1` to select a position. The position must exist in the tuple type and is checked at compile time. A mutable tuple binding or an exclusive reference to a tuple permits an element assignment. Borrowing a position follows the ordinary rules for fields, including conservative overlap between positions of the same binding.

`const (left, right) = pair` destructures a tuple into immutable locals in positional order. Write `(left, right) = pair` to declare mutable locals. Every name in a mutable pattern must be new in the visible scope. The pattern must bind one name for each element. To destructure a named move-only tuple, write `const (left, right) = move pair`. Individual move-only elements can be borrowed, and moves use a whole binding or a destructuring pattern.

```dahl
pure def spawnPoint(x: f32, y: f32) returns (f32, f32):
    return (x, y)

pure def spawnHeight() returns f32:
    const (x, y) = spawnPoint(2.0, 5.0)
    return y
```

Tuple positions have fixed layout and are stored inline, like record fields. A tuple carries no runtime tag, dynamic dispatch, or heap allocation of its own.

### Type inference

The compiler resolves all types before execution. A parameter, result, or local binding may have an explicit type. Annotations are requirements. For example, a `u32` annotation can determine the type of an unsuffixed literal, and an expression already typed as `i32` must match its context or produce a type error. Annotations can be mixed with inferred types in the same function. Inference leaves no runtime type checks, conversions, or dispatch of its own.

Inference gathers requirements from the function's own body. An initializer or assignment connects a local binding to the value it holds. An annotated return type constrains the expressions returned. A call to a function with resolved types constrains the arguments and result. Record constructors, enum variants, and other operations with known input types provide the same kind of information. A condition in `if` or `while` requires `bool`. Numeric arithmetic and ordered comparisons require matching numeric operand types. Arithmetic results use the operand type, and comparisons return `bool`. A field access alone does not identify which record type the receiver has.

The executable entry point has the fixed result type and fallthrough rule in §3. For other functions with an omitted result type, all value-returning statements must agree on one type. A reachable bare `return` or a path that can fall through the body requires `unit`. A function with no value-returning statements defaults to `unit` when its result is omitted. A function with a non-unit result must return a value on every path that exits normally.

The compiler resolves explicit annotations and constraints together before applying numeric defaults. The same rules apply to parameters, return values, locals, and literals:

1. A numeric suffix or literal annotation, such as `0u32` or `1.0: f32`, fixes the literal's type. An unannotated integer literal can use an integral or floating-point type supplied by context. An unannotated decimal literal requires a floating-point type.
2. If values must share a numeric type and none has a fixed type yet, the compiler defaults that group to `f64` if it contains an unsuffixed decimal literal, or to `i32` otherwise. The rule also applies to a literal on its own. A literal must fit the selected type under the numeric rules. A large literal does not select a wider integer type by itself.
3. If a type is still ambiguous or if the requirements conflict, compilation fails. An untyped parameter used only as `return value`, for instance, needs an annotation. A non-generic function gets one fixed signature. A generic function may infer omitted types using its declared type parameters. To add a type parameter, declare it explicitly. The compiler may infer its type argument at each call as described above.

Signatures are inferred independently of how callers use the function. A caller may supply type information to a generic instantiation, but it cannot change an inferred signature. The compiler resolves dependencies between function signatures before checking their callers. A fully annotated signature is available immediately. If omitted types create a cycle between signatures, including a function that depends on its own signature, the compiler requires enough complete signatures to break the cycle.

The fully inferred variant of `healthAfterHit` resolves to two `i32` parameters and an `i32` result. The arithmetic and ordered comparison link the parameter types, and there is no explicit numeric type in the body.

```text
def healthAfterHit(health, damage):
    if damage >= health:
        return 0
    return health - damage
```

Writing just `health: u32` in the header also works. The same constraints then make `damage` and the result `u32`. The example in §1 explicitly writes all three types.

### Error handling

Use `option<T>` for ordinary absence and `result<T, E>` when the caller needs a reason for a recoverable failure. For example, a cache miss can be `option.none` and a missing required configuration file can be `result.err(error)`. A checked runtime invariant, such as bounds, integer overflow, or integer division by zero, can trap. A trap on any thread terminates the process. Cleanup during a trap is unspecified.

#### Propagate an error with `?`

`expression?` evaluates its operand exactly once. The operand must have type `result<T, E>`. The innermost enclosing function or lambda must return `result<U, E>`. The error types must be equal under Dahl's ordinary type equality. The success types may differ. If the return type is inferred, `?` constrains its error type and the other return expressions or annotations must determine `U`. Use `match` or a function that converts the error explicitly when the error types differ.

On `result.ok(value)`, the expression yields `value`. The following postfix operations apply to that value, as in `loadConfig(path)?.port`. On `result.err(error)`, the function returns `result.err(error)` immediately. The rest of the expression is skipped. Live owned locals and previously evaluated arguments or other temporaries that would have been consumed later are cleaned up. An owned payload moves on its active path. Write `(move pending)?` to consume a named move-only result. Lifetimes and effects apply to both paths, including cleanup on the error path. The compiler reports both error types when they differ. The operator itself uses the existing tagged union, a branch, and a return. Any heap effect comes from evaluating or cleaning up values.

```dahl
enum configError:
    case invalidPort

pure def parsePort(port: u32) returns result<u32, configError>:
    if port == 0 or port > 65535:
        return result.err(configError.invalidPort)
    return result.ok(port)

pure def doubledPort(port: u32) returns result<u32, configError>:
    return result.ok(parsePort(port)? * 2)
```

The last function can also use `match parsePort(port)` to multiply the success payload or return the error from its selected arm. At an application boundary, use `match` to decide whether to retry, add context, report the error, or exit. For example, an executable's `main` can print a startup error and return exit status `1`.

#### Discard a result deliberately

An expression statement of type `result<T, E>` that leaves its result unused produces a warning. This includes calls, projections, and standalone value expressions. Assigning, matching, propagating, or returning the result counts as using it. Unused local bindings follow the ordinary rules for locals.

`discard(expression)` evaluates its single result argument once, consumes it, and destroys any active owned payload using ordinary cleanup. It returns `unit`. Use `discard(move pending)` to consume a named move-only result. The compiler checks the effects of evaluating the operand and destroying its payload.

### Typed numeric literals

Write a type suffix such as `10u32` or put the type after a colon on the same source line, as in `10: u32` or `10:u32`. Both forms use the same type, range checks, and code generation. The supported numeric types are `i8`, `i32`, `u8`, `u32`, `usize`, `f32`, and `f64`. The sign is checked with the literal in both forms, so `-128: i8` and `-128i8` denote the same value, and `256: u8` is out of range.

The annotation binds to the literal in an expression such as `count + 2:u32` or a range header such as `for index in (first, 10: u32):`. Existing colon delimiters take precedence when ambiguous. Use parentheses to mark the annotation explicitly. A block header can contain a literal annotation followed by a block-opening colon.

```dahl
pure def offset(count):
    if count == 10: u32:
        return count + 2:u32
    return 0u32
```

A source formatter that emits the colon spelling uses one space after the colon.

### Text and strings

Double-quoted literals such as `"Hello"` and `"Hei, Kongsberg ☃"` have type `text`. The compiler stores their UTF-8 bytes in read-only memory for the lifetime of the program. Creating or copying a view of a literal requires no heap allocation. A literal must end on the same source line. It can include Unicode characters directly or use these escapes:

| Escape | Value |
|---|---|
| `\"`, `\\` | A double quote or a backslash. |
| `\n`, `\r`, `\t`, `\0` | Line feed, carriage return, tab, or the zero byte. |
| `\u{1F3AE}` | The Unicode scalar with the indicated hexadecimal value. Use one to six hexadecimal digits. Surrogates and values above U+10FFFF are errors. |

Unknown escapes and unescaped control characters in U+0000–U+001F are compile errors. Text is length-delimited and can contain embedded zero bytes. Equality with `==` and inequality with `!=` compare the exact UTF-8 bytes of two `text` or `string` values, including mixed pairs. Comparing an owned string borrows it for the operation. Comparisons are case-sensitive and preserve distinctions between different Unicode encodings of the same visible text.

A `string` owns immutable UTF-8 bytes. You can replace it in a mutable binding or move it to another owner. A `text` view can point at a literal or borrow an owned string. A view does not copy the bytes or extend their lifetime. The compiler rejects moving, replacing, or destroying the owner while a view of it is live. §5 defines how text views and their derived byte slices may be returned.

| Operation | Result and effects |
|---|---|
| `message.asText()` | Borrows a `string` as `text` without copying. The view is tied to the owner. |
| `view.byteLen()` | Returns the number of UTF-8 bytes as `usize` in constant time. |
| `view.scalarLen()` | Counts Unicode scalars as `usize` by scanning the bytes. A visible character can consist of more than one scalar. |
| `view.bytes()` | Returns a read-only `slice<u8>` over the same bytes with the same storage lifetime. |
| `view.sliceBytes(start, stop)` | Returns `option<text>` for the half-open range `[start, stop)`. Both offsets are `usize`. Returns `option.none` if the range is out of bounds, reversed, or cuts through a UTF-8 sequence. The returned view keeps the same storage lifetime. |
| `string.tryCopy(heap, source)` | Copies a `text` view into an owned string. Returns `result<string, allocError>` and requires `heap`. |
| `string.tryConcat(heap, left, right)` | Joins two `text` views into an owned string. Returns `result<string, allocError>` and requires `heap`. |
| `string.tryFromUtf8(heap, bytes)` | Validates a `slice<u8>` and copies valid UTF-8 into an owned string. Returns `result<string, textError>` and requires `heap`. |

The view operations may also be called on a `string`. The receiver is borrowed as if through `asText()`. These operations and text comparisons are effect-free. Argument and receiver evaluation and cleanup follow the normal effect rules. The string constructors report allocation failure and size overflow as errors. `textError.invalidUtf8` reports malformed bytes and `textError.allocation(allocError)` carries an allocation error. Invalid UTF-8 is rejected before the constructor attempts a heap allocation. Dropping an owned string requires `heap`.

### Formatted strings

An `f"..."` literal produces an owned `string`. It can be bound, returned, or passed to `print` like another owned string. Each `{expression}` is evaluated once, from left to right. The resulting text, string, Boolean, or number uses the same representation as one argument to `print`, with no spaces or line break added. Use `{{` and `}}` for literal braces in formatted strings. Braces in an ordinary text literal are literal characters.

`{expression:.Nf}` formats a floating-point value to `N` decimal places. `N` is a nonnegative decimal integer that fits in `usize`. Rounding uses the exact binary value and rounds ties to even. Trailing zeros fill the requested precision. `.0f` omits the decimal point and fractional digits. Nonfinite values retain the spellings `inf`, `-inf`, and `nan`.

At the outermost level of a field, a colon introduces the format. A numeric annotation inside parentheses, including a call's argument list, remains part of the expression. Malformed fields, unknown names, unsupported formats, and incompatible types are static errors. A formatted string stays on one source line. Its literal segments accept the same escapes as ordinary text. Construction has the `heap` effect, and allocation failure or output size overflow traps. Fields contribute their own effects.

```dahl
def showValue():
    const number = 3.14159: f64
    const message = f"Value: {number:.2f}"
    print(message)
    print(f"{{{(3.14159: f64):.2f}}}")
    print(f"{(10: u32)}")
```

### Numeric behavior

Ordered comparisons use the ASCII operators `<`, `<=`, `>`, and `>=`.

Ordinary integer operators trap on overflow in every build mode. Integer division by zero and ordinary out-of-bounds indexing also trap. Arrays and slices are zero-indexed. Floating-point operations use IEEE 754 binary32 or binary64 with round-to-nearest, ties-to-even. The compiler preserves operation order and cannot implicitly fuse floating-point operations. NaN payload representation is unspecified.

### Explicit wrapping arithmetic

`wrappingAdd(a, b)`, `wrappingSub(a, b)`, and `wrappingMul(a, b)` accept two operands of the same integer type and return that type. They retain the low bits of the mathematical result, interpreted as two's complement for signed types. They never trap on overflow and require no effects. For example, `wrappingAdd(255u8, 1)` returns `0u8`, and `wrappingAdd(2147483647i32, 1)` returns `-2147483648i32` in every build mode.

The compiler can remove an ordinary overflow check when it proves the result fits. It can likewise remove or combine ordinary bounds checks where doing so preserves the program's behavior, including when it traps and which effects happen before it traps.

## 5. Ownership and borrowing

A `copy` value can be copied implicitly. Scalars, shared references, shared slices, and `text` views are `copy`. A tuple, record, or enum is `copy` when all its elements, fields, or variant payloads are `copy`. Arrays, arenas, owned strings, exclusive references, and mutable slices are move-only. Arrays own their elements. Moving an array or owned string transfers its cleanup obligation and preserves the buffer address.

1. **Transfer ownership with `move`.** A named move-only value used by value must be written `move value`. The caller loses access to the source binding until it is assigned a replacement. Temporaries from calls and constructors transfer directly. The language supports moves from whole bindings and consuming matches for extracting variant payloads.
2. **Read with `borrow`.** Use `borrow value` to create a shared reference. The owner and other shared references may read the same place. While a shared borrow is active, the compiler rejects writes, moves, drops, and exclusive borrows of that place.
3. **Write with `borrow mut`.** Use `borrow mut value` to create an exclusive reference to a writable place. The reference grants access to the underlying value. While it is active, the original name and competing references cannot access that place. The checker conservatively treats fields and indexes from the same root as overlapping. Field and index access through a reference uses the same syntax as access through an owner. An exclusive reference or mutable slice allows writes to its referent even when the binding holding it is immutable.
4. **Track how long references remain valid.** Named borrows last through the block where they are introduced. A temporary borrow used as a call argument ends after the call unless the result carries a derived reference, slice, or `text` view. A function with a borrowed result may have at most one borrowed input, with a `text` parameter counting as a borrowed input. With one borrowed input, the result must derive from that input or from program-lifetime storage, and callers tie the result to the input's lifetime. With no borrowed inputs, a borrowed result must derive from program-lifetime storage, such as a text literal. The same rules apply to borrowed values inside fields or variants. Returning a reference or view into owned local data or frame storage is a static error.
5. **Check every path.** A binding is usable at a branch join or loop back edge only if it is initialized on all paths reaching that point. The compiler tracks conditionally live owners and destroys each live value exactly once.

Normal exits, including early returns and loop exits, destroy remaining owned locals in reverse declaration order. Reassignment evaluates the new value first, destroys any previous live value, then stores the replacement. Tuple destruction drops owned elements in reverse position order. Array destruction drops elements in reverse index order before releasing its storage. A trap on any thread terminates the program. Cleanup during a trap is unspecified. §8 defines how scopes wait for concurrent work before borrowed storage can be reclaimed.

`mut` acts as a modifier in `ref mut T`, `borrow mut place`, and `mut slice<T>`. The spellings `ref mutable T`, `borrow mutable place`, and `mutableSlice<T>` denote the same types and operations. A name such as `mut` remains an identifier in an ordinary declaration or a complete operand such as `borrow mut`. View modes such as `@ write` apply to both slice spellings.

## 6. Effects

A function's **effective effect set** determines what a caller must account for. A function with an empty set is pure. It may change its own locals and consume and update an owned buffer. The caller cannot observe the old contents through another reference.

| Declaration | Effective effect set |
|---|---|
| `def greet():` | The compiler infers the effects of the body, including its calls and cleanup. |
| `def greet() uses io, blocking:` | The listed effects form an explicit upper bound. The compiler rejects any effect outside that list. Callers account for the entire list even if the body uses only some of it. |
| `pure def greet():` | The compiler requires an empty set and rejects any operation with effects. |

`pure` is a declaration modifier and cannot be combined with `uses`. Visibility comes first when present, as in `export pure def`. When combining purity with `async`, write `pure async def`. The purity requirement applies to the body, while starting or awaiting the function still carries the operation's own effects (§8). A callable **type**, such as `def(itemType) returns itemType`, has no body to infer from. Its effect set is empty when it omits `uses`.

| Effect | Operations it permits |
|---|---|
| `heap` | Allocate or free heap storage. This includes compiler-inserted cleanup of a value that owns heap storage. |
| `scratch` | Reserve memory in a preallocated arena and reset an arena frame. |
| `mutation` | Write through an exclusive reference or mutable slice. Assignment to the function's own local by its original name is effect-free. |
| `io` | Interact with the host, including input, console output, clocks, drawing, and audio. |
| `threads` | Start or wait for native threads, or submit and wait for worker-pool jobs. |
| `sync` | Create a mutex or acquire and release its lock. |
| `schedule` | Start, drive, or await cooperative tasks. |
| `blocking` | Run an event loop to completion with `run`, or perform synchronous host I/O that may block the calling thread. |

### Infer and check effects

After resolving types, the compiler collects effects from operations, calls, and implicit cleanup on possible control-flow paths. A call contributes the callee's effective set. A call through a callable value contributes the set in its type. Cleanup contributes the effects of destroying the values that may still be live. Reading through a shared borrow is effect-free. An `io` operation also has `heap` if it may allocate or free heap storage, or if its allocation behavior is unknown.

For an unannotated effect set, the compiler takes the union of those requirements. For recursive calls, it starts unannotated sets empty and propagates effects until no set grows. Explicit `uses` lists and `pure` bounds stay fixed. The compiler checks that a restricted function's body stays within its bound. Inference does not require effect annotations on recursive functions. The separate rules for inferring recursive function types still apply (§4).

When passing a callable to an operation expecting a callable type, its effective effects must fit within the expected set. The restrictions on async bodies, pool workers, and lock blocks apply to inferred effects as well as explicit ones. The compiler reports where a forbidden effect originates or enters through a call. Effect inference finishes at compile time and adds no runtime tracking or dispatch.

An inline `lambda parameter: expression` passed to an array operation takes its parameter and result types from the expected callable type. It returns the value of the expression and can capture `copy` values by value, using inline or stack storage. In this draft a lambda is an immediate argument to an array operation, and its body ends at the next comma or closing delimiter in the enclosing argument list. A function without effects may still trap or fail to terminate.

### Print to standard output

`print(values...)` accepts zero or more arguments of type `text`, `string`, `bool`, or any built-in numeric type. It borrows owned string arguments for the call. An argument still needs a resolved type if its use in `print` alone leaves it ambiguous. Arguments are evaluated once, from left to right, before any output from the call.

The function writes the UTF-8 bytes for each argument to standard output, with one ASCII space between arguments and a line feed at the end. `print()` writes a single line feed. Text is written verbatim, booleans are written as `true` or `false`, and integers are written in base ten. Finite nonzero floating-point values use a shortest decimal representation that round-trips to the same value and type. It may use an exponent. The zero and non-finite spellings are `0`, `-0`, `inf`, `-inf`, and `nan`. Numeric formatting does not depend on the system locale.

`print` returns `unit` and has the effects `io` and `blocking`. The primitive itself allocates and frees no heap memory. Actions taken while evaluating or cleaning up arguments follow the normal effect rules. Writes from separate threads may interleave. A failure to complete the write traps, and any bytes already written can remain visible.

```text
def showHealth(health: u32, damage: u32):
    const remaining = healthAfterHit(health, damage)
    print("Health:", remaining)
```

The compiler infers `io` and `blocking` for `showHealth` and propagates both to its callers. Using the `healthAfterHit` definition in §1, `showHealth(100, 30)` writes `Health: 70` followed by a line feed.

```text
def showArea(areaName: text) uses heap, io, blocking:
    const label = string.tryConcat(heap, "Entering ", areaName)
    match move label:
        case result.ok(message):
            print(message)
        case result.err(error):
            print("Could not build the area label")
```

The allocation and later cleanup in `showArea` come from its owned string. `print(message)` borrows that string for output.

## 7. Arrays and frame memory

### Owned arrays

The compiler provides these core operations. The `heap` argument selects the built-in process allocator. A zero-length buffer uses no backing storage. Allocation failure and capacity overflow return `result.err(allocError)`.

| Operation | Contract |
|---|---|
| `array.tryFilled(heap, length, value)` | Creates an `array<itemType>` for `itemType: copy`, filling the buffer with `value`. Requests at most one backing allocation. Returns `result<array<itemType>, allocError>` and contributes `heap`. |
| `items.len()` | Returns the array length as `usize`. Takes a temporary shared borrow. |
| `items[index]` | Reads a `copy` element or provides a place to borrow. Writing requires a writable place and includes any cleanup of the old element. Moving an element out by index is outside this draft. |
| `items.asSlice()` or `items.asMutableSlice()` | Returns a shared or exclusive view and ties it to a borrow of the array. The mutable form requires a writable receiver. Writes through the view contribute `mutation`. |
| `array.mapInPlace(move items, transform)` | Consumes an `array<itemType>` for `itemType: copy`. Calls an effect-free `def(itemType) returns itemType` on each element in increasing index order and writes the result to that same index. Returns the same buffer with the same length and address. Performs zero heap allocations or deallocations. |

### Validate an index once

`with tiles.indexed() as grid:` opens an indexed view from a writable `array<itemType>` owner or an exclusive reference to one. The view holds an exclusive borrow until the block exits. It uses the array's existing storage at its fixed length. The original access path is unavailable during the block, and the view itself cannot escape or be passed to another function. An open view counts as an active reference for the async suspension rules in §8.

`grid.validate(rawIndex)` takes a `usize`. It checks the index against the view's length and returns `option.some(index)` if it is in range, or `option.none` otherwise. The returned index is a `copy` value whose type is inferred and tied to that particular view. It cannot be fabricated from an integer, used to index another view even if the lengths match, or moved into storage that outlives its view. These restrictions apply through enclosing records, enums, and arrays. In this draft, validated indices can be stored locally and used by compiler-provided operations in the function that opened the view. They cannot cross a user-defined function call or a thread boundary.

`grid[index]` with a validated index from `grid` accesses the element with no additional bounds or identity check. At runtime the validated index can be represented by its original `usize` alone. Raw `usize` indexing on a view still follows the ordinary checked rules. Either form has the same element access and cleanup rules as array indexing. As with a mutable slice, writing through the view contributes `mutation`.

```text
def creditDestination(tiles: ref mutable array<u32>, destination: usize, ticks: usize) uses mutation:
    with tiles.indexed() as grid:
        match grid.validate(destination):
            case option.some(target):
                remaining = ticks
                while remaining > 0:
                    grid[target] = grid[target] + 1
                    remaining = remaining - 1
            case option.none:
                return
```

The example checks the destination once, then uses it on each tick. The addition to the tile is still checked for overflow. An engine can keep its indexed view open across many ticks and retain validated destinations inside that scope. When the grid is replaced, the engine opens a new view and validates the destinations against it.

### Frame storage

`arena.tryNew(heap, capacityBytes)` acquires a fixed-capacity buffer, contributes `heap`, and returns `result<arena, allocError>`. The original arena binding must be mutable to open a frame. The name introduced by `as` is the frame's allocator, and the arena's original name is unavailable until the frame ends.

```text
with frameArena as temporary:
    const reservation = temporary.tryFilled(256, 0u32)
    # A successful result contains a mutable slice valid in this block.
```

`with frameArena as temporary:` and its allocation operation contribute `scratch`. `temporary.tryFilled(length, value)` reserves and fills an aligned slice of `copy` elements. It returns `result<mutableSlice<itemType>, allocError>`. Successful reservations in a frame are disjoint. A failed reservation leaves the cursor unchanged. The compiler rejects references that escape the frame, including references stored inside another value. On normal exit, including early return, the frame releases its live slices and resets the cursor to its entry value. The backing buffer stays the same size throughout the frame.

A function whose effective set excludes `heap` cannot allocate or free heap memory, including through its callees or at scope exit. The compiler must preserve that guarantee through code generation. A heap-free function can use its call stack, preallocated buffers, and frame storage when its effects allow them.

## 8. Threads, synchronization, and async tasks

Use threads for work that needs CPU time in parallel. Use async tasks for work that can suspend while waiting, such as a timer. Starting a task does not create a thread.

### Start and join a thread

`with threads as workers:` opens a thread group. `workers.start(functionName, arguments...)` evaluates the arguments on the calling thread and starts the named synchronous function on a new native thread. It returns a handle to that run. `workers.join(move handle)` waits for the thread and returns its result. Only the creating group can join the handle. The compiler rejects a second join and any attempt to return a handle, store it in an aggregate, or pass it to an ordinary function.

```text
def moveParticles(positions: array<f32>, distance: f32) returns array<f32>:
    return array.mapInPlace(move positions, lambda x: x + distance)

def updateOnWorker(positions: array<f32>, distance: f32) returns array<f32> uses threads, heap:
    with threads as workers:
        const job = workers.start(moveParticles, move positions, distance)
        return workers.join(move job)
```

The same particle allocation comes back from the worker. Native thread management may allocate and joins may block, so the group and its operations contribute `threads` and `heap`. A `start` also contributes the worker function's effective set. The compiler checks the effects of dropping an unused result in the same way it checks cleanup of a local value of that type.

On every normal exit from a thread group, including early return, `break`, and `continue`, the group waits for all children that have yet to be joined and drops their unused results. Leaving a handle's local scope gives up access to its result. Its group still waits for the child. Return expressions are evaluated before this cleanup, while the group's borrows are still active. The group and its children have no detached mode. Failure to create a thread or allocate its runtime state traps in this draft.

### Share data safely

A thread can receive owned values the compiler can verify are safe to transfer. Scalars, `unit`, and owned strings qualify, as do records, enums, arrays, and mutexes whose contained types qualify. References, slices, `text` views, validated indices, and worker pools do not qualify as transferable owned data, including when stored inside other values. A thread's result must be transferable.

A scoped worker may also receive a named reference, slice, or `text` view as a top-level argument. The referent's type must be transferable, and its storage and the borrow must outlive the thread or job group. The compiler keeps that borrow active in the parent until the group exits, even after an explicit join. Shared borrows can be passed to multiple workers. An exclusive borrow or mutable slice is moved to one worker. The original data remains unavailable for competing writes or reads according to the rules in §5. References in frame storage can be passed under these rules if their frame encloses the group.

`with positions.splitAt(index) as left, right:` gives out two exclusive mutable slices from a writable array owner or an exclusive reference to an array. The index has type `usize`. The compiler checks `index <= positions.len()` once before entering the block and traps if it fails. The left slice covers indices before `index`, and the right slice covers the rest. Either can be empty. The slices cannot escape the block, and the original access path is unavailable until the block exits. This construct is an exception to §5's conservative overlap rule because the two ranges are disjoint by construction.

```text
def addDistance(positions: mutableSlice<f32>, dx: f32) uses mutation:
    index: usize = 0
    while index < positions.len():
        positions[index] = positions[index] + dx
        index = index + 1

def updateTwoChunks(input: array<f32>, midpoint: usize, dx: f32) returns array<f32> uses threads, heap, mutation:
    positions = move input
    with positions.splitAt(midpoint) as left, right:
        with threads as workers:
            const first = workers.start(addDistance, move left, dx)
            const second = workers.start(addDistance, move right, dx)
    # Both workers have finished. Return the original buffer.
    return move positions
```

A slice's `len()` is an effect-free read. The same array can be read and rendered after the split scope closes. The workers perform no heap work on its elements, while thread creation and group management may allocate.

Starting a thread publishes the caller's preceding writes to that worker. Joining a thread, explicitly or at group exit, makes its writes visible to the joining thread. The order in which sibling workers run is unspecified.

### Reuse worker threads each frame

`pool.new(heap, workerCount, jobCapacity, jobBytes)` starts persistent native workers and preallocates queue, completion, and argument storage. All three size arguments are `usize` and must be positive. `jobCapacity` is the maximum number of submissions in one group, and `jobBytes` is the maximum size of a job's argument payload using the target's argument storage layout. Creation contributes `threads` and `heap`. Invalid sizes, allocation failure, or failure to create a worker trap. A pool stays on the thread that created it. Destroying it waits for its workers to shut down and releases its storage, also contributing `threads` and `heap`.

`with workerPool.jobs(limit) as jobs:` opens one group on a writable pool owner or an exclusive reference to a pool. The group exclusively borrows the pool. `limit` is a `usize` and may be zero. Opening a group with a limit above `jobCapacity` traps. `jobs.start(worker, arguments...)` submits a named synchronous function returning `unit`. It evaluates the arguments on the submitting thread and transfers them into an existing slot. The ownership and lifetime rules for scoped workers apply to every argument. A group accepts at most `limit` total submissions, even if some jobs have already finished. Exceeding that count or the configured argument size traps before the job is published. The group name cannot escape its block.

Submitting a job contributes the worker function's effective set to the caller. The effective set of a pooled worker cannot contain `threads`, `schedule`, or `blocking`. This keeps workers from waiting on nested work, driving an event loop, or doing blocking host I/O on a pool thread. A group has one completion point. On every normal exit, it waits for all submitted work and releases its slots for reuse after the jobs' arguments and local values have been cleaned up. Submission and group exit publish writes with the same ordering guarantees as thread start and join. Sibling jobs can execute in any order.

Opening a job group, submitting work, and waiting at exit contribute `threads`. These operations themselves allocate and free no heap memory and create no native threads. Worker code can still require `heap` for its own work or cleanup. When the workers and caller have no such requirement, the complete per-frame batch can run without heap allocations or deallocations.

```text
# Create the pool once with pool.new(heap, 4, 8, 128).
# This function reuses it on each tick and calls addDistance from above.
def updateWithPool(workerPool: ref mutable pool, positions: ref mutable array<f32>, midpoint: usize, dx: f32) uses threads, mutation:
    with positions.splitAt(midpoint) as left, right:
        with workerPool.jobs(2) as jobs:
            jobs.start(addDistance, move left, dx)
            jobs.start(addDistance, move right, dx)
    # Both chunks have finished and positions is ready to render.
```

### Protect shared mutable data with a mutex

`mutex.new(heap, value)` takes ownership of `value` and returns a move-only `mutex<itemType>`. It contributes `heap` and `sync`, and a failure to allocate or initialize its state traps. Destruction of the mutex releases its storage and drops its payload, checking the applicable cleanup effects.

`with lock sharedStats as value:` accepts a mutex owner or a shared reference to one and contributes `sync`. It waits for the lock, gives the block exclusive access to the protected value, and releases the lock on every normal exit. The reference to the protected value cannot escape the block. Writing through it contributes `mutation`. Safe code can access the payload only through this construct. A shared reference to the mutex permits lock operations while the mutex enforces exclusive access to its payload.

```text
record stats:
    completed: u32

def recordCompletion(sharedStats: ref mutex<stats>) uses sync, mutation:
    with lock sharedStats as state:
        state.completed = state.completed + 1
```

Two workers may call `recordCompletion` with shared borrows of the same mutex. Releasing the lock makes previous writes visible to the next holder. Lock acquisition is blocking and its order is unspecified. Operations inside a lock body cannot contribute `threads`, `schedule`, `sync`, or `blocking`, including through calls, intrinsics, or implicit cleanup. The outer construct contributes `sync` for acquiring and releasing the lock.

### Run and await async tasks

`async def` declares a function that can suspend and later resume on the same thread. Its parameters and result must be transferable. This draft permits calls to named async functions in three contexts:

| Form | Behavior |
|---|---|
| `run(loadLevel(id))` | A synchronous caller starts an event loop on its own thread and drives the async function to completion. `run` returns its result and blocks the caller until then. |
| `await loadLevel(id)` | An async caller begins the operation and suspends as needed until it has the result. |
| `group.start(loadLevel(id))` | Inside `with tasks as group:`, schedules the operation and returns a handle. `await move handle` waits cooperatively and returns its result. |

```text
async def delayedValue(value: i32, delay: u32) returns i32 uses schedule, heap, io:
    await sleepMs(delay)
    return value

async def combinedValue() returns i32 uses schedule, heap, io:
    with tasks as group:
        const first = group.start(delayedValue(10, 20))
        const second = group.start(delayedValue(20, 10))
        const a = await move first
        const b = await move second
        return a + b

def main() returns i32 uses schedule, heap, io, blocking:
    const combined = run(combinedValue())
    if combined == 30:
        return 0
    return 1
```

`sleepMs` is a built-in async timer with parameter `u32`, result `unit`, and effect `io`. It suspends until the deadline on a monotonic clock. The two timers in the example can wait concurrently on one thread. The scheduler runs at most one task at a time per event loop. A ready task can make progress when the running task completes or suspends. A long CPU-bound loop with no suspension occupies the thread until it finishes; native threads are available for that work.

The compiler checks that `run` appears in synchronous code and that `await` and task groups appear in async code. Calling an async function directly outside the three contexts is a static error. An async function's effective set cannot contain `threads`, `sync`, or `blocking`, including effects inherited from callees. This also prevents a synchronous helper from starting a nested event loop on the async caller's thread. The compiler rejects any ordinary reference, slice, `text` view of owned data, or open arena frame that is active across a possible suspension, including implicit waits at task group exit.

Running, scheduling, or awaiting an async call contributes `schedule` and `heap` plus the async function's effective set. `run` also contributes `blocking`. The task group and `await move handle` contribute `schedule` and `heap`. A task handle follows the same group, single-use, and escape rules as a thread handle. On any normal exit, the group waits cooperatively for all children and drops their unused results. Task storage may allocate or be released as tasks start and finish. Failure to allocate required task state traps. Cancellation, detached tasks, and event-based I/O beyond the timer are future design topics.

## 9. Gameplay examples

### Update particles without allocating

```text
record vec2:
    x: f32
    y: f32

pure def advance(positions: array<vec2>, wind: vec2, dt: f32) returns array<vec2>:
    const dx = wind.x * dt
    const dy = wind.y * dt

    return array.mapInPlace(
        move positions,
        lambda position: vec2 { x = position.x + dx, y = position.y + dy }
    )
```

The caller can pass the returned owner into the next tick. When the simulation needs both states, as for interpolation or conveyor updates based on the start of a tick, it can allocate two buffers at startup. A step reads one through a shared slice and writes the other through a mutable slice. After the borrows end, the caller exchanges the owners without copying the elements.

### Use variants for game rules

```text
enum hitResult:
    case alive(health: u32)
    case dead

def applyDamage(health: u32, damage: u32) returns hitResult:
    if damage >= health:
        return hitResult.dead
    return hitResult.alive(health - damage)

def healthRemaining(hit: hitResult) returns u32:
    match hit:
        case hitResult.alive(health):
            return health
        case hitResult.dead:
            return 0
```

A test can call `applyDamage` directly. A separate function can match on the result and play a sound. Its inferred or explicit set includes `io` and any other effects the audio operation requires.

## 10. Compiler contract and conformance

An implementation may generate machine code directly or use a native backend such as LLVM. The frontend resolves bundles, modules, and names, checks types, ownership, and effects, and establishes cleanup on each normal exit. Debug and optimized builds preserve the same language behavior, including traps, evaluation order, and allocation guarantees. Diagnostics identify the offending operation and relevant declaration, borrow, move, or cleanup where applicable.

### Windows x64 distribution

The Windows x64 release provides a portable ZIP with the compiler, Dahl runtime, LLVM 20.1.2 (`LLVM-C.dll`), and PowerShell launch and update commands. The compiler, Windows driver, LLVM bindings, startup, runtime, and linker are written in Dahl. The driver calls the LLVM C API in the compiler process. It passes LLVM IR from a Dahl-owned buffer, then passes the Windows x64 COFF bytes directly from LLVM's output buffer to Dahl's linker or archive writer. The target is `x86_64-unknown-windows-gnu` with the baseline `x86-64` CPU. `--opt 0` through `--opt 3` select the corresponding standard LLVM IR pipeline and machine-code optimization level. The default is `--opt 2`.

Dahl's linker resolves the objects against the Dahl runtime and emits a PE32+ executable or a static archive. It constructs Windows DLL imports from built-in declarations. Native builds need no installed compiler, linker, Windows SDK, or C runtime. They create no intermediate LLVM IR or object files and start no code-generation subprocess. The final output is published atomically, so a backend failure preserves the previous artifact. Generated programs use the Dahl runtime and Windows system libraries independently of the LLVM toolchain.

| Command | Output and LLVM behavior |
| --- | --- |
| `build --emit llvm` | Front-end IR. The LLVM library is never loaded. |
| `build --emit optimized-llvm` | Text IR after the selected in-process optimization pipeline. |
| `build --emit asm` or `build --emit object` | Target assembly or a COFF object, generated in memory and written to the requested file. |
| `build --emit native` | Executable or library. Load LLVM only when the object cache misses. |
| `link` or `archive` | Dahl's built-in operations on existing native objects. The LLVM library is never loaded. |

The incremental linker may reuse relocated sections from an earlier build when the input bytes, section addresses, and resolved external addresses match. An object cache hit requires identical generated IR and optimization level, a matching managed LLVM build identity, and a matching target and pipeline revision. Old-format and damaged entries are cache misses. Cache reuse and invalidation must produce the same executable bytes as a clean link from the same objects. Changes to source in a bundle may require LLVM to regenerate the target's object. Set `DAHL_CACHE=0` to bypass both caches. An absolute `DAHL_LLVM_LIBRARY` override is available for source development and bypasses the object cache.

A user can extract the ZIP into a writable directory and invoke `bin\dahl.ps1` from PowerShell or add its `bin` directory to `PATH`.

`updatedahl.ps1` checks the latest published release and verifies the SHA-256 of each downloaded ZIP before extraction. It reuses a complete local cache for the toolchain ID recorded in the new release and downloads a toolchain only when that ID is absent or incomplete. It builds and runs a sample before switching the active release. The installation path, `PATH` entry, and project files remain in place.

To migrate a 0.30 installation, verify and extract the new portable ZIP to a separate directory. From that directory run `.\updatedahl.ps1 -InstallRoot 'C:\path\to\existing\Dahl'`. It stages and tests the new version before activating it in the existing installation. Later updates use the ordinary `.\updatedahl.ps1` command from the existing installation directory.

| Case | Required outcome |
|---|---|
| Build a Windows x64 executable with the portable distribution on a path containing only Windows system tools | Dahl emits COFF with the bundled code generator and produces a runnable PE32+ executable with its own linker. |
| Request raw IR, link existing objects, or archive existing objects with LLVM unavailable | The operation succeeds for valid inputs. A cache miss on a native build reports the backend failure and preserves any previous executable. |
| Build unchanged source with a matching object cache | The compiler reuses the object without loading LLVM. |
| Change a function body while reusing a previously linked runtime | A cached build and a clean build produce identical executable bytes from the same objects. |
| Build `cavern` against the `gameMath` example | Its public imports resolve, and `main` returns `0`. |
| Build a manifest-free directory containing only `main.dahl` or only `lib.dahl` | The first builds an executable and the second builds a library. |
| Build an executable under `src/` and import `scenery.wind` | The compiler loads `scenery/wind.dahl` from the executable's bundle root. |
| Build a library dependency that imports `directions.planar` | The compiler loads the file from the dependency's own bundle root. |
| Use a filesystem import to reach a nested bundle that declares its own manifest | The compiler reports a bundle boundary error. |
| Import the same bundle file under two aliases and pass a record from one alias to a function expecting the other | The record has one type identity within the build. |
| Import two distinct bundle modules under the same alias in one file | The compiler reports an alias conflict. |
| Import a missing bundle file | The diagnostic reports the written import path and the filesystem path tried. |
| Let executable `main` reach the end of its body with or without an explicit `returns i32` | Normal cleanup runs, and the process exits with status `0`. |
| Execute `return 0` or `return 1` in `main` | The process exits with the specified status after normal cleanup. |
| Use a bare `return` in `main` or let an ordinary non-unit function fall through | Static type error. |
| Run `for i in (254u8, 255u8, 2u8)` or `for i in (6, 3)` | The first loop yields `254u8` once and ends without overflow. The second loop has no iterations. |
| Run `for i in (7, 0, -2)` | The loop yields `7`, `5`, `3`, and `1`. |
| Run a range with a step of zero | The program traps before executing the body. |
| Sum a slice using `for value in values` | The compiler traverses the elements in order without allocation or an independent bounds check per element. |
| Mutate an array through its owner while iterating over it | Static borrow error. |
| Destructure a tuple of two elements into two local names and select `.0` from the original copyable tuple | Each binding receives its corresponding element, and `.0` selects the first. |
| Use `.2` on a two-element tuple or destructure it into three names | Static error. |
| Import `math.vector.vec2` directly from `cavern` | Static error because `vector` is private. `math.vec2` resolves through the re-export. |
| Give two library bundles path dependencies on each other | The build reports the cycle before compilation. |
| Put comment-only lines between an indented header and its first statement | The first code line establishes the indentation. |
| Put `#` or `##` inside a text literal | The literal contains those characters. |
| Reach the end of a source file with an open block comment | Compile error at the opening `##`. |
| Dedent a statement to an indentation level that has no enclosing block | Static error at the incorrectly indented line. |
| Compile the unannotated `healthAfterHit` in §4 | Both parameter types and the result type are `i32`. |
| Compile the same example with just `health: u32` annotated | Both parameter types and the result type are `u32`. The literal `0` is `u32`. |
| Compile a function with `return 0.5` and an omitted result type | The result type is `f64`. With `returns f32`, the literal and the result are `f32`. |
| Compile `if count == 10: u32:` with an indented body | The first colon annotates `10` and the second opens the block. |
| Compare `-128: i8` and `-128i8` | Equal signed-byte values. `-129: i8` is a compile error. |
| Evaluate `f"{{{(3.14159: f64):.2f}}}"` | An owned string containing `{3.14}`. |
| Use `f"{10:u32}"` or apply `.2f` to a text field | Static format error. |
| Return an `i32` variable from a function declared `returns u32` | Static type error. |
| Leave a parameter untyped and use it only in `return value` | Static error requesting an annotation. |
| Infer two function signatures that depend on each other recursively | Static error requesting a complete signature to break the cycle. |
| Read an array after passing `move array` | Static error at the read. |
| Take `borrow mutable array` while a shared borrow of it is active | Static error at the competing borrow. |
| Return a slice reserved inside a `with frameArena as temporary:` block | Static error because a frame reference would escape. |
| Call a function with `uses io` from a `pure def` | Static error for the forbidden `io` effect. |
| Call `print("Hello!")` inside an ordinary `def` with no `uses` clause | The function and its unannotated callers infer `io` and `blocking`. |
| Call `print` from a function restricted to `uses io` | Static error for `blocking`, which is outside the explicit bound. |
| Check a recursive group with fully annotated types but inferred effects, where one member can print | `io` and `blocking` propagate around the call cycle. |
| Read a `text` view after its owned string has left scope | Static error for the escaping borrow. |
| Return a text literal from a function with no borrowed inputs | The returned view points to program-lifetime storage and performs no heap allocation. |
| Evaluate `"å".byteLen()`, `"å".scalarLen()`, and `"å".sliceBytes(0, 1)` | The results are `2`, `1`, and `option.none`, respectively. |
| Copy malformed bytes with `string.tryFromUtf8` | Returns `result.err(textError.invalidUtf8)` without allocating. |
| Run `showHealth(100, 30)` with standard output captured and heap activity instrumented | Writes exactly `Health: 70\n` and performs no heap allocation or deallocation. |
| Call `print` directly or indirectly from an `async def` with inferred effects | Static error because `blocking` is forbidden in async functions. |
| Let an owned array be dropped at normal exit | An unannotated function infers `heap`. A `pure def` or an explicit `uses` bound excluding `heap` rejects the implicit deallocation. |
| Run `advance` on a nonempty buffer with instrumented allocations | Correct positions, identical address and length, and zero allocations or deallocations during the call. |
| Return from inside a frame after reserving memory | The cursor resets to its entry value. A later frame can reuse that space. |
| Index outside the buffer | Both debug and optimized builds trap. |
| Validate an out-of-range destination | Returns `option.none` without accessing an element or trapping. |
| Reuse a validated index in an indexed view on each tick | Correct element is accessed without repeating the bounds check. The compiler rejects the index on a different view or after the original view closes. |
| Run `wrappingAdd(255u8, 1)` and ordinary `255u8 + 1` | Wrapping addition returns `0u8`. Ordinary addition traps when evaluated. Both behaviors hold in debug and optimized builds. |
| Apply `?` to a successful result in a call argument | The operand is evaluated once and later arguments run in source order. |
| Apply `?` to an error after an earlier argument has moved an owner | Later arguments are skipped. The early return cleans up the moved argument and live locals and transfers the active error payload to the caller. |
| Apply `?` to an option or use it in a function returning `i32` | A compile error at the operator explains the required result type. |
| Apply `?` when the operand's error type differs from the enclosing result's error type | A compile error at the operator identifies both types. |
| Use a result-valued statement or pass it to `discard` | The bare statement warns. Explicit discard acknowledges the unused result and performs normal cleanup. |
| Divide by zero while evaluating the operand of `?` | The program traps. |
| Join a worker that updates an owned particle buffer | The returned buffer keeps its original address, with the worker's writes visible to the caller. |
| Start two workers on the disjoint slices of `splitAt` | Both can update their own range, and every update is visible after the groups close. |
| Move the same mutable slice to two workers or pass a borrow whose lifetime ends inside the worker group | Static error at the second move or the short-lived borrow. |
| Increment one mutex-protected counter from two workers, then leave the group | The counter contains both increments. |
| Await inside a lock block or with a live arena frame | Static error at the suspension or the conflicting block. |
| Call a synchronous helper that uses `run` from an async function | Static error for the `blocking` effect. |
| Start a thread or async task from a function with an explicit `uses` bound excluding `heap` | Static error for the missing effect. |
| Run two successive `updateWithPool` batches with allocation and native thread creation instrumented | Both batches update their slices, reusing the original threads and job slots. Each batch performs zero heap allocations or deallocations. |
| Submit beyond a pool group's job limit, or submit a payload larger than its slots | Traps before publishing the excess or oversized job. |
| Return early before collecting a worker or task result | The group waits, and unused results are destroyed exactly once. |
| Run `combinedValue` on a test event loop | Both timers can be pending together, and the function returns `30`. |

## 11. Advanced language features in the 0.65 draft

The following features are implemented within the scope described in this section.

| Feature | Design influence | Dahl support |
| --- | --- | --- |
| [Effect polymorphism](#effect-rows) | Koka | Generic effect rows carry callback effects to the caller. |
| [Effect handlers](#effect-handlers-and-one-shot-continuations) | OCaml | Deep and shallow handlers interpret user-defined operations with one-shot continuations. |
| [Compile-time reflection](#compile-time-execution-generation-and-metadata) | JAI | Compile-time code inspects types and target layouts, generates typed declarations, and validates builds. |
| [Modes](#mode-annotations) | OxCaml | Static contracts refine lifetimes, access, and callable usage. |
| [Data-parallel operations](#bulk-slice-operations) | Futhark | Bulk slice operations support fusion, SIMD where valid, and execution on persistent worker pools. |

### Effect rows

An explicitly declared `effects E` parameter can appear after type parameters in a function's generic list. A braced `uses` row accepts built-in labels, visible effect families, and row tails such as `..E`. Aliases of the same family share one canonical identity. The union is unordered and idempotent. `uses {}` is empty. An unbraced `uses io, blocking` retains its existing meaning. A function with effect parameters declares its bound explicitly.

`uses E` abbreviates `uses {..E}` in a function declaration or callable type when `E` unambiguously names the sole row term. A visible nominal effect with the same name retains its unbraced meaning where nominal labels are accepted. Write `uses {..E}` to select the binder and `uses {E}` to select the family. Mixed rows and unions use braces.

```dahl
def apply<T: copy, U: copy, effects E>(
    value: T, transform: def(T) returns U uses E
) returns U uses E:
    return transform(value)
```

The compiler infers a row from the effects of a callback passed to the function. Callback types that share a parameter contribute to the same row. The bound of a call with an effect-free callback can be empty. A callback whose effects exceed an expected closed row is rejected. For a callback row with multiple unresolved tails, specify the effect arguments explicitly, as in `apply<i32, i32, effects {}>(21, twice)`. `where E within {io}` adds a closed upper bound. `where E excludes {blocking}` removes a set of permitted labels. Both bounds also accept visible effect families. Join constraints using `and`. Instantiation and effect checking add no runtime row representation.

A callback can carry a user-defined family whose operations use the argument-free tail-resume path. Generic instantiations forward the same hidden scalar arguments that a named call uses. A statically named function can widen to a callable row with additional tail families through a native adapter. A callable value whose target is already unknown retains its concrete set of user families. Payload operations and resumptions that require a continuation frame use named protected calls in this draft.

### Effect handlers and one-shot continuations

An effect family contains one to eight operations. Operations accept at most eight typed payloads. The supported payload and result types are integers, `f32`, `f64`, Boolean, unit, program-lifetime `text`, owned `string`, and owned `array<T>` over supported copyable elements. Synchronous functions can declare multiple families alongside built-in effects. Effects follow ordinary module visibility and imports. A function's visibility cannot exceed that of an effect in its signature. A `perform` or call forwarding a family requires a matching enclosing handler or declaration. Entry points and worker entry functions must discharge user-defined effects before returning. The compiler accepts at most 16 families in one build.

```dahl
effect Reader:
    op ask(channel: i32) returns i32

def readNumber(channel: i32) returns i32 uses Reader:
    return perform Reader.ask(channel)

pure def fixed() returns i32:
    return handle local Reader in readNumber(2):
        case return(value):
            return value + 3
        case ask(channel, rest):
            const value = resume(move rest, 20 + channel)
            return value * 2
```

The example returns `50`. Write one clause per operation. Operation clauses bind the payload values in declaration order, then bind the continuation. Every reachable case exit must return the handler's answer type. An explicit `case return(value):` can transform the protected result or change its type. With that clause omitted, normal completion returns the protected value directly, transferring ownership when needed. The operation clauses must then produce the same answer type. Deep and shallow handlers retain their resume and cancellation behavior.

`resume(move rest, value)` consumes the continuation and continues the protected computation at the original request. For a unit operation, `resume(move rest)` supplies unit. A deep handler reinstalls itself for later requests. A deep `resume` expression yields the answer produced by the resumed computation and its selected clauses. `handle shallow local` and `handle shallow heap` instead yield the raw protected result after resumption. Their normal-return clause runs when the protected computation finishes without a request. If there are several statically visible request sites, a matching enclosing tail handler or declared tail effect supplies requests made after shallow resumption.

`cancel(move rest)` consumes the continuation and yields unit. Returning before consuming it cancels it implicitly. The checker rejects use after consumption, including consumption in a branch that can reach a second use. A clause can consume its continuation in either of two mutually exclusive branches.

The resumable path supports scalar captures by value, scalar clause bodies, and concrete scalar calls in the protected expression. It accepts `if`, locals, and scalar arithmetic in those calls. A deep `handle heap` also accepts `while` and recursive calls, including mutual recursion. Its dispatcher grows heap storage for protected calls and waiting cases when needed. Recursive suspension and resumption use that storage instead of nesting native calls. Local and shallow handlers require an acyclic, bounded protected call graph.

Floating-point values can cross a suspension as captures, operation arguments, resume values, and answers. The continuation stores the original bits. Operations in the handler use the same floating-point arithmetic and comparisons as ordinary Dahl code, including signed zero and unordered NaN comparisons.

Clauses run outside the matched handler. A clause can perform an argument-free scalar operation supplied by an outer tail handler or declared tail effect. Active borrows, bulk plans, arena frames, locks, and unfinished worker and task groups prevent suspension.

Heap handlers accept owned strings and supported owned arrays as immutable locals, operation payloads, resume arguments, and answers. Use `move` to transfer a bound owner. A case owns the payload it receives. A named protected function may take owned values in its first eight argument positions and return an owned result. The normal-return clause can consume the owned result of the protected expression. Explicit and implicit cancellation drop live owners in suspended protected frames from innermost to outermost. Normally leaving a scope or case drops its remaining owners. A concrete synchronous helper with an effect bound of at most `heap` can create or consume owners. The runtime boxes a small pointer-and-length descriptor when ownership first enters the handler, transfers the descriptor between activations, and unboxes any final answer. The backing buffer stays in place.

Both local and heap frames can pass program-lifetime `text` through payloads, resume arguments, and results. Use a string literal, an existing text value from the same region, or a named protected call that produces supported text inside the region. A case can read this text through a synchronous helper. Text borrowed from a `string` owner cannot cross suspension. Literal-backed text uses an immutable descriptor table and requires no allocation in a local handler. General borrowed payloads, other move-only types, general nested resumable delegation, and cleanup through `?` in handler cases remain outside this draft.

The compiler emits native LLVM blocks and explicit saved program counters. `handle local` reserves bounded stack storage without heap allocation. `handle heap` accounts for `heap` and releases its frame after producing an answer. Deep, argument-free handlers with scalar literal or compile-time tail resumptions retain the existing ordinary-call lowering. This path passes scalar substitutions and allocates no continuation frame.

### Compile-time execution, generation, and metadata

`comptime(expression)` evaluates a typed expression in the compiler and can embed integers, `f32`, `f64`, `bool`, `unit`, literal-backed `text` and `slice<u8>`, and tuples, records, or enums composed of supported values. Fully annotated compile-time and ordinary synchronous functions may be evaluated with supported types. The evaluator supports calls and recursion, lexical locals and assignment, `if`, `while`, `for`, and checked and wrapping integer arithmetic. Logical operators short-circuit. A `comptime def` is unavailable as runtime code. Evaluated calls can allocate and mutate only evaluator-owned storage. An explicit effect bound must allow `heap` for allocation and owner cleanup, including work performed by callees. Host I/O, scheduling, threads, and foreign calls are unavailable. Exceeding the 100,000-step or 64-frame budget produces a compile error. Integer overflow and integer division by zero during evaluation also produce compile errors.

Tuple, record, and enum constructors evaluate their operands in source order. Tuples support positional projection and destructuring with `const (first, second) = value` or `(first, second) = value`. Record fields follow ordinary visibility rules. A record literal must initialize each field once. A generic record or enum constructor uses a concrete type supplied by context. Compile-time enums require copyable payloads supported by the evaluator, with the exception of a `result` that owns an evaluator array or string in its success case. Copyable aggregates can pass through evaluator calls. Aggregates containing only runtime-representable values can be embedded with their ordinary native layout. Evaluation supports up to 64 levels of nested data and shares the 65,536-entry allocation limit for values and generated declarations.

`match` evaluates its enum operand once. Each arm exposes its payload bindings in that arm's block. A match must cover all cases or end with an `else` arm. A case may appear only once. `option<T>` and `result<T, E>` follow the same rules as user-defined enums. Inside a result-returning compile-time function, postfix `?` evaluates a result operand once. It yields the success payload or returns the original error from that function. The operand and function must have the same error type. Their success types may differ.

Floating-point literals and operators use the result width inferred by the usual numeric rules. The evaluator supports `+`, unary and binary `-`, `*`, `/`, `==`, `!=`, `<`, `<=`, `>`, and `>=` for both widths. Literals round to nearest with ties to even, and a literal that overflows its type is a compile error. Each arithmetic operation rounds at its own width and follows IEEE 754 behavior for signed zero, subnormals, infinities, and NaNs. Compile-time floating-point division can produce infinities or NaNs. Embedding a floating-point result preserves the resulting bits. Runtime code needs no evaluator to use these values.

`for index in (start, stop, step):` evaluates the bounds and step once, from left to right, and binds an immutable integer for the block. As at runtime, the stop is exclusive, the omitted step is one, and signed negative steps count down. A zero step is a compile error, even if the range is empty. Advancing past the integer type's limit ends the range. In compile-time `for` and `while` loops, `break` exits the innermost loop and `continue` starts its next iteration.

`array.tryFilled(heap, length, value)` evaluates `length` and `value` once and creates an evaluator-owned array of copyable elements without borrowed storage. Allocation size overflow returns `result.err(allocError)`. The evaluator supports `.len()`, checked `array[index]`, and element writes through a mutable named array. As at runtime, element assignment evaluates the right-hand value before the index. `for item in items:` reads a named array in increasing index order and binds a copy of each element. The iteration borrows the array, so its body cannot move, replace, or write it. A named array or its owning result requires `move` when transferred to another binding, passed by value, returned from an evaluator function, or matched. Taking a `result.ok` arm or using `?` on an owned result transfers its success payload. A bounds error or use of a moved value on an executed path fails compilation.

Each evaluation has a fresh 32,768-word arena shared by arrays, strings, derived views, and owning results. Scope exit, reassignment, loop control, and early returns end ownership of the relevant live values. Arena space counts against the evaluation until it finishes. Exceeding the arena limit produces a compile error. An array, string, or owning result may be returned to another evaluator function. At a `comptime(...)` boundary, return a copyable, reifiable value. The compiled program contains that value directly.

Compile-time text uses the runtime UTF-8 literal and escape rules. `==` and `!=` compare bytes without normalization, and a named string operand can be borrowed for comparison. `byteLen()`, `scalarLen()`, `bytes()`, and `sliceBytes(first, stop)` follow the runtime rules, including UTF-8 boundary checks on both slicing offsets. A byte view supports `len()` and checked `usize` indexing. A byte index out of range fails compilation. A literal-backed text slice and its byte view can cross the phase boundary using a pointer into the original read-only literal with an offset and length. Decoded literals share a 65,536-byte budget for the compilation. Operations that scan or copy text count the bytes against the evaluation step budget.

`string.tryCopy`, `string.tryConcat`, and `string.tryFromUtf8` create evaluator-owned strings. `tryFromUtf8` accepts byte views, including `asSlice()` on a named `array<u8>`, and reports malformed sequences as `textError.invalidUtf8` before allocating the string. Use `move` to transfer a named string. The text operations can borrow a named owner directly or through `asText()`. Non-byte array views and general references into evaluator storage remain outside this draft.

Formatted literals `f"..."` also create evaluator-owned strings. They use the same escapes, field syntax, numeric formatting, and `.Nf` rounding as native formatted literals. An untyped leading numeric literal in a fixed-format field defaults to `f64`. Use a typed `f32` operand to format a binary32 value. Fields evaluate once from left to right, and each field's bytes are appended before the next field evaluates. A named string can be borrowed for a field. A `?` failure returns from the enclosing function before evaluating any later field. Interpolation and temporary owner cleanup require `heap`. Construction counts the bytes it appends and copies against the evaluation step budget, and its intermediate and final storage count against the evaluator arena. Excessive precision or output that exhausts these budgets produces a compile error. The ordinary phase-boundary rules apply to the resulting string and any borrowed view of it.

A named compile-time view keeps its owner borrowed through the end of its block. Arguments borrow through the call, and a derived result keeps the same origin. The compiler rejects moving or replacing an owner with a live view and writing to a byte array with a live view. It also rejects return of a view into an owned local, including through a tuple, record, enum, or `?` propagation. A borrowed return may instead refer to a literal or derive from the function's sole borrowed input. Views into evaluator storage cannot be embedded in native code or generated constants.

At module level, `comptime(expression)` must yield `unit`. `meta.require(condition, "message")` checks a compile-time assertion. In runtime function bodies, `comptime if condition:` selects an indented body before type checking it. An optional `else:` supplies the other body. The discarded block is skipped. Generic functions may declare explicitly supplied integer or Boolean parameters such as `const Limit: u32`. Place type parameters first, then constant parameters, then effect parameters. A const-generic function has a complete value signature. Its body is checked at specialization, and each const argument is a scalar literal or a compatible compile-time expression.

`meta.sizeOf<T>()` and `meta.alignOf<T>()` report the Windows x64 target layout. `meta.fieldCount<T>()` counts visible record fields or tuple elements, and `meta.caseCount<T>()` counts enum cases. `meta.type<T>()` returns an opaque `meta.Type` handle. Use `==` and `!=` to compare canonical type identities. `meta.typeOf(expression)` checks the type of an expression whose value could be embedded in runtime code, without running the expression.

On a type handle, `fields().typeAt(index)` returns the type of a visible field in declaration order. `cases().arityAt(index)` returns a case's payload count, and `cases().payloadAt(caseIndex, payloadIndex)` returns a payload type. `elements().typeAt(index)` queries tuples. `arguments().typeAt(index)` queries instantiated nominal type arguments. These collections have `len()`, use zero-based indices of type `usize`, and diagnose out-of-range access during compilation. Their handles stay in the evaluator.

`fields().offsetAt(index)` and `elements().offsetAt(index)` return a visible record field or tuple element's byte offset for the target layout. Record indices count visible fields. Offsets include the space occupied by intervening fields and padding.

```dahl
comptime def actorFields(info: meta.Type) returns meta.Declarations:
    return meta.code.constant("ActorFieldCount", info.fields().len())

@derive(actorFields)
record Actor:
    id: u32
    active: bool

emit meta.code.constant("ActorBytes", meta.type<Actor>().size())
```

Derives on concrete records and enums run in declaration order, then module-level compile-time actions run in source order. `meta.code.constant` makes one module-local typed constant from a literal identifier and a supported scalar or literal-backed `text`. `meta.code.getter(name, type, index)` makes one module-local pure function over a shared reference to a concrete record. The zero-based index selects a visible numeric or Boolean field, and that field determines the function's result type. `emit` or a derive inserts the typed declaration subject to ordinary name-collision rules.

`meta.code.concat(first, second)` combines two immutable `meta.Declarations` batches and inserts their declarations left to right. `meta.code.exported(batch)` requests public visibility for each declaration in a batch. An exported generated getter requires an exported nongeneric record defined in the emitting module. Module imports can refer to generated exports when their declarations are available in the required phase. Declaration batches can nest up to 64 levels and share the existing generated-declaration quota.

### Typed scalar function quotations

```dahl
comptime def makeAdder(offset: i32) returns meta.Declarations:
    return quote def addOffset(value: i32) returns i32:
        return wrappingAdd(value, splice(offset))

emit makeAdder(14)
```

`return quote def` in a compile-time function constructs an immutable declaration. Quoted parameters and results have explicit types. Results are numeric or Boolean. Parameters also accept shared references to nongeneric records. A body may contain local bindings, assignment, `if` with optional `elseif` and `else` blocks, `while`, integer `for` ranges, `break`, `continue`, `return`, `pass`, and statement splices. The body must return the declared type on every path that exits the function. Written blocks permit up to 64 statements and nest up to 32 levels. `const name = value` creates an immutable binding. A bare `name = value` assigns to a visible mutable binding or declares a mutable local when no binding exists. Parameters and range indices are immutable. An assignment preserves the binding's exact type. A `const` declaration can shadow an outer binding. Each initializer evaluates when its block executes.

Quoted expressions support parameters, locals, scalar literals, arithmetic, comparisons, unary minus, `not`, and short-circuit Boolean operators. `splice(expression)` in an expression evaluates its operand in the generator's compile-time scope and inserts the resulting numeric or Boolean value. Generated locals and parameters have no effect on lookup inside `splice`.

The compiler checks the generated expression's operand and result types. Runtime evaluation preserves checked arithmetic and short-circuit order. Emitting the quotation installs a pure runtime function in the receiving module under the ordinary visibility and collision rules. Quoted declarations can use `meta.code.concat` and `meta.code.exported` like other generated declarations.

`meta.code.literal(value)` creates an immutable `meta.Expression` for a number or Boolean. `meta.code.wrappingAdd`, `wrappingSub`, `wrappingMul`, and `equal` combine two expression handles and check their types when the builder runs. Use `splice<T>(node)` to insert an expression handle under an explicit numeric, Boolean, or supported shared reference type. Use `splice<T>(functionHandle)(arguments...)` in a quotation, or `meta.code.call(functionHandle, nodes...)` in a builder, to generate a direct call to a resolved concrete synchronous function with an explicit pure bound. Argument and result types must match exactly. A handle introduced through `meta.function<name>()` uses the ordinary visibility rules at its lookup site.

`quote:` followed by an indented block produces immutable `meta.Statements`. It may be returned, used as a compile-time local initializer, or assigned to a mutable compile-time local. A statement `splice(fragment)` inserts that fragment in a quotation. Names bind within the fragment, and locals introduced by a splice remain scoped to that fragment. Each insertion creates its own bindings, including repeated or nested insertions of the same template. Use `meta.code.parameter(index, meta.type<T>())` to make an expression handle for a zero-based parameter of the receiving function. The compiler checks its index and type against that function when expanding the quotation. Direct names from the receiving function are unavailable inside a fragment.

```dahl
comptime def makeTotal() returns meta.Declarations:
    return quote def total(stop: i32) returns i32:
        sum = 0
        for index in (0, stop):
            if index == 2:
                continue
            sum = sum + index
        return sum

emit makeTotal()
```

`while` reevaluates a Boolean condition on each iteration. An integer `for` range evaluates the start, exclusive stop, and optional step once in that order. The operands must have the same integer type. The default step is `1`. A negative signed step descends, a zero step traps before executing the body, and stepping past the integer limit ends the loop. The induction binding is visible only in the body. `break` and `continue` apply to the nearest enclosing loop, including when spliced from another fragment. A `while true` with no `break` targeting it has no fallthrough path. Local scalar writes add no effect to the generated function. The generated loops and locals lower directly to native control flow and scalar storage.

| Statement builder | Generated code |
| --- | --- |
| `meta.code.empty()` | An empty fragment |
| `meta.code.sequence(first, second)` | The two fragments in order |
| `meta.code.branch(condition, yes, no)` | An `if` statement with a Boolean expression handle and two fragments |
| `meta.code.returnValue(expression)` | A return of the supplied expression node |
| `meta.code.evaluate(expression)` | Evaluation of the supplied expression node with its result discarded |
| `meta.code.withLocal(binding, body)` | One evaluation of the initializer and a local scoped to `body` |
| `meta.code.assign(binding, expression)` | An assignment to an in-scope mutable local of the same type |
| `meta.code.whileLoop(condition, body)` | A `while` loop with a Boolean expression handle |
| `meta.code.range(binding, stop, step, body)` | An integer range using an immutable `meta.code.local(start)` handle as its induction binding |
| `meta.code.breakLoop()` | A `break` statement |
| `meta.code.continueLoop()` | A `continue` statement |

`meta.code.local(initializer)` and `meta.code.mutableLocal(initializer)` create handles for immutable and mutable `meta.Local` bindings respectively. The handles are immutable compile-time values. `meta.code.read(binding)` creates an expression that may be used within the matching `withLocal` or `range` body. Compilation rejects parameter mismatches, out-of-scope reads and assignments, loop control without an enclosing loop, invalid return paths, and unreachable statements after expansion. Expanded quotations have a 64-level nesting limit and a 65,536-node limit that counts every occurrence of a reused fragment. Validation also counts toward the evaluator step budget.

### Shared record fields in quotations

A quoted function can take a shared `ref Record` to a named nongeneric record. Use ordinary dot syntax to read a visible numeric or Boolean field. Reading an inline field whose type is another named nongeneric record produces a shared reference to that subrecord. You can chain the reads, bind the reference with `const`, or pass it to a resolved synchronous pure function returning a scalar. The reference derives from the original parameter and is valid for the call. Quote results and mutable locals are restricted to numeric and Boolean values. Callers borrow the record under the ordinary ownership rules. Public quoted functions require a public type for each record parameter.

```dahl
record Scores:
    first: i32
    second: i32

comptime def makeTotal(info: meta.Type) returns meta.Declarations:
    const scores = meta.code.parameter(0, info)
    const first = meta.code.field(scores, 0)
    return quote def total(scores: ref Scores) returns i32:
        return wrappingAdd(splice<i32>(first), scores.second)

emit makeTotal(meta.type<ref Scores>())
```

`meta.code.field(receiver, index)` resolves the zero-based `usize` index in the same visible field order as `fields().typeAt(index)`. Named fields use the quotation's lexical visibility. Builder indices use visibility at the builder's source site. Splicing preserves the resolved field identity. An invalid index or unsupported field type is a compile error. The resulting function reads the field directly through its input pointer using the record's native layout. Nested projections address the subrecord in place. Array iteration, exclusive borrows, and general ownership operations in quotations remain outside this draft.

### Runtime type reflection

Mark a nongeneric record or enum with `@reflect` to opt in to a runtime descriptor. `reflect<T>()` returns a copyable `typeInfo` handle in an ordinary runtime expression. The referenced type must be visible and marked with the attribute.

The descriptor reports target size and alignment in bytes with `size()` and `align()`. A record reports its exported fields in declaration order through `fieldCount()`, `fieldName(index)`, and `fieldOffset(index)`. Offsets use the physical layout, including any padding or private fields that precede an exported field. An enum reports its cases in declaration order through `tagCount()`, `tagName(index)`, and `tagArity(index)`. Records have zero tags. Enums have zero fields. Indexed queries use zero-based `usize` indices and trap when out of bounds.

Names are immutable program-lifetime `text`. Runtime descriptors live in read-only compiled data. Requesting and reading them requires no heap allocation, mutable state, or compile-time evaluator. Ordinary type declarations and compile-time metadata queries alone produce no runtime descriptors.

### Build validation

The selected executable or library entry module may contain one `comptime build:` block. After declaration generation and constant checks, this block registers post-check validators by calling `build.check(functionName)`. A validator is a concrete, zero-argument `comptime def` that returns `unit`. Registration is limited to the selected module. Blocks in imported modules remain dormant. Validators run in registration order after runtime type, ownership, and effect checking. An assertion failure prevents artifact publication.

```dahl
pure def double(value: u32) returns u32:
    return wrappingAdd(value, value)

comptime def verifyDouble():
    const info = meta.function<double>()
    meta.require(info.parameterAt(0) == meta.type<u32>(), "double must take u32")
    meta.require(info.isPure(), "double must remain pure")

comptime build:
    build.check(verifyDouble)
```

In a validator, `meta.function<name>()` resolves a visible concrete runtime declaration. Its `meta.Function` handle exposes `arity()`, `parameterAt(index)`, `result()`, and `isPure()` after inference. `directCallCount()` counts the compiler's recorded distinct named call edges and is available to the function's defining module. `body()` gives that module a read-only `meta.Body` snapshot for an ordinary concrete pure function supported by the evaluator, including supported aggregate types. The snapshot exposes `nodeCount()`, `nodeTypeAt(index)`, `opcodeAt(index)`, and `calleeAt(index)`. Indices are zero-based, and `calleeAt` requires a named call node. Opcodes describe evaluator instructions and are specific to this draft. For example, literal, local read, named call, and return have opcodes 1, 3, 8, and 9 respectively. Validators inspect the original checked facts before any edit is applied.

`isExported()` checks a function declaration's visibility. `uses<Label>()` tests its effective effect row for a built-in effect or a visible nominal effect family. Aliases resolve to the same family. `meta.module()` yields the current module and `meta.module<name>()` resolves a visible module or dependency library through its ordinary source spelling. Both yield an opaque `meta.Module` handle. `functionCount()` and `functionAt(index)` enumerate visible concrete runtime definitions in source order with generated definitions appended in generation order. Re-exported functions are accessible by name and are not included as new definitions. In the declaring module, `importCount()` and `importAt(index)` enumerate imports that refer to modules in source order.

`meta.Function.line()` and `column()` locate the declaration's name token. `meta.Body.lineAt(index)` and `columnAt(index)` locate the source token associated with a checked instruction. Coordinates are one-based and relative to the source file that supplied the token. Body coordinates follow the same defining-module restriction as the other body queries.

`module.bundle()` yields its canonical `meta.Bundle` handle. `hasLibrary()` reports whether a library module is available for this build, and `library()` returns that module or issues a compile error. Within the declaring bundle, `dependencyCount()` and `dependencyAt(index)` enumerate direct dependencies in manifest order. Module and bundle handles can be compared for canonical identity. Graph queries run only during post-check validation and use zero-based indices.

`build.replace(target, implementation)` takes two function handles. A validator defined in the selected root module can replace one of that module's synchronous ordinary function bodies with a direct call to a checked implementation. `build.rewrite(target, implementation)` instead installs the handwritten implementation body and its lexical parameter names under the target's original signature. Both rewrite bodies must belong to the selected root module. The compiler rechecks changed bodies, any new specializations, and their effects after validation. Both edits preserve the target symbol and types and require the target's effect bound and kernel-totality guarantees to hold. The validator rejects duplicate edits, replacement cycles, and edits to bodies used by compile-time evaluation or a resumable frame.

Inside the selected root module's `comptime build` block, `build.workspace("preview-check", "preview")` registers an isolated check of another executable declared in the same explicit `bundle.toml`. Both arguments are literals. After the parent validators pass, the compiler checks each child in registration order with a fresh module graph, symbol table, and compile-time state. Children can register further checks. The compiler rejects an attempt to select any active ancestor target. Each workspace can register up to 16 children with unique names and targets. One root build can run at most 64 child checks and nest up to eight levels below the root. Diagnostics include the slash-separated workspace path.

`build.workspace("preview-check", "preview", 0)` sets the child's optimization level. The optional third argument is a compile-time `i32` expression from `0` through `3`. It applies in the child and is inherited by descendants that omit an override. Each sibling inherits its own parent's effective level. The command-line `--opt` sets the root level and defaults to `2`. `build.optimization()` returns the active workspace's effective level as an `i32` during registration and registered validation, including in helpers called by either phase.

`build --workspace preview-check/inspect-check -o FILE` selects a child artifact by its case-sensitive path of registered labels. The compiler runs the full root and child validation tree before publishing the selected output. `--emit` chooses the output format. Optimized LLVM IR, assembly, objects, and native output use the selected workspace's effective level. `--emit llvm` writes raw LLVM IR. Without `--workspace`, the output belongs to the root target. A missing workspace or any validator error preserves the prior output.

#### Publish several workspace artifacts

An ordinary build can repeat `--artifact WORKSPACE FORMAT FILE` up to 64 times. Use `.` for the root or a slash-separated child workspace path. Each request names one output format from `llvm`, `optimized-llvm`, `asm`, `object`, and `native`. Several requests can use the same workspace with distinct destinations. Use this form by itself in place of `-o`, `--workspace`, and `--emit`. Optimization follows the selected workspace's effective level in each request.

```powershell
dahl build examples/build-workspaces --target game --opt 3 --artifact . native game.exe --artifact preview-check/inspect-check optimized-llvm inspect.ll
```

The driver checks the workspace tree once and rejects duplicate destinations using Windows path resolution and filename comparison. Each destination's parent directory must exist. The driver stages each output and backs up existing files before publishing any artifact. A validation or staging failure preserves the previous outputs. If publication fails, the driver restores replaced files and removes new files from that batch. If the filesystem blocks rollback, Dahl reports the affected file and leaves any backup available. Publication is atomic per file. The rollback covers failures handled by the compiler process. Native batch staging operates without the per-file build caches.

#### Declare workspace inputs

Use `build.input("relative/path")` in the selected root module's `comptime build` block to grant reads of a file in its explicit bundle. Each workspace declares its own inputs, up to 32 files. A child uses its own declarations. Paths are plain quoted literals with forward slashes and nonempty components containing ASCII letters, digits, underscores, hyphens, or internal dots. A component cannot begin or end with a dot. Windows case variants of an existing declaration are duplicates. Queries use the exact spelling in the declaration.

```dahl
comptime def verifyProfile():
    const profile = build.readText("config/profile.txt")
    meta.require(profile == "arcade\n", "expected the arcade build profile")

comptime build:
    build.input("config/profile.txt")
    build.check(verifyProfile)
```

After the declaration has run, the build block and registered validators can query the file, including through compile-time helpers. The first query opens the file and checks that the resolved path stays inside its bundle root. Dahl reads the file through that same handle and holds read-only sharing while it captures an immutable snapshot. Each snapshot contains at most 16,384 bytes. All queries for the file in that workspace use the same snapshot for the rest of the build. An unused declaration leaves the file unopened.

- `build.readBytes(path)` returns the snapshot as `slice<u8>`.
- `build.readText(path)` validates UTF-8 and returns `text` with the original bytes, including line endings.
- `build.inputDigest(path)` returns the lowercase SHA-256 digest of the snapshot as 64 ASCII characters of `text`.

The usual compile-time evaluator text and byte budget applies. Build input views are compile-time values. A failed read or validator fails the build and preserves previous artifacts. Each new invocation captures fresh snapshots.

Set `DAHL_BUILD_INPUT_TRACE=1` to print each consumed relative path and its digest to stderr in first-read order, with a workspace prefix for child inputs. The [build-input example](examples/build-inputs) queries all three views of one snapshot.

#### Declare workspace outputs

In an explicit bundle, the selected root module of each workspace may call `build.output("FORMAT", "relative/path")` during `comptime build`, including through a compile-time helper in that module. The two arguments are plain text literals. The call claims one artifact of the calling workspace in any of the same five formats as `--artifact`. Emission uses that workspace's finalized code and effective optimization level. Registered validators run after declaration. Imports alone cannot declare outputs.

```dahl
comptime build:
    build.output("llvm", "game.ll")
    build.workspace("preview", "preview", 0)

def main():
    print("Game ready")
```

Run the [complete bundle example](examples/declared-outputs) with an explicit output root.

```powershell
New-Item -ItemType Directory -Force out/tools | Out-Null
dahl build examples/declared-outputs --target game --output-root out
.\out\tools\report.exe
```

All declared paths are relative to the same existing directory granted by `--output-root`, including paths declared by children. Use forward slashes and nonempty components containing ASCII letters, digits, underscores, hyphens, or internal dots. A component cannot begin or end with a dot. Parent directories must already exist. The driver resolves existing ancestors and rejects a path that escapes the output root through a junction or symbolic link. An existing destination must be a regular file.

The grandchild in the example declares a native executable at `tools/report.exe`. The root and child declare `game.ll` and `preview.ll`. The compiler rejects a reached declaration without an output root, and a batch must contain at least one declared or requested output. Declared outputs and optional `--artifact` requests share the same destination conflict checks, 64-artifact limit, and staged publication. Explicit command-line artifact paths use the caller's working directory for relative names. Use batch options without `-o`, `--workspace`, or `--emit`.

#### Observe staged artifacts

Use `build.observe(callback)` from the selected root module's `comptime build` to register an emission observer. The named callback must be a concrete zero-argument `comptime def` returning `unit`. Each workspace can register up to 256 distinct callbacks. Importing a module leaves its build block dormant.

```dahl
comptime def inspectReport():
    meta.require(build.artifactCount() == 1, "expected exactly one report artifact")
    meta.require(build.artifactFormat(0) == "native", "the report must be a native executable")
    meta.require(build.artifactSize(0) > 0, "the report must contain machine code")

comptime build:
    build.observe(inspectReport)
    build.output("native", "report.exe")
```

The compiler checks the entire workspace tree, applies accepted body edits, and stages all requested files before invoking observers. An observer sees only its own workspace's staged artifacts, in request order, including both command-line requests and output declarations. Workspaces run in order of their first requested artifact, and callbacks within each workspace run in registration order. A workspace with no artifact in the build does not run observers. This also applies to single-output builds, where only the selected workspace can observe its artifact.

An observer and functions it calls can query the read-only snapshot with these operations.

- `build.artifactCount()` returns the number of staged artifacts as `usize`.
- `build.artifactFormat(index)` returns the format as `text`, using the same names as `--artifact`.
- `build.artifactPath(index)` returns the resolved absolute destination as `text` in Windows path syntax.
- `build.artifactSize(index)` returns the number of bytes staged as `usize`.
- `build.optimization()` returns the current workspace's effective LLVM optimization level as `i32`.

Artifact indexes are zero-based `usize` values. The compiler rejects an out-of-range index or a query outside an emission observer. Observers may use ordinary compile-time evaluation and assertions. They cannot register more build work, replace function bodies, or modify staged files. An observer error reports its source location and workspace path, removes staged files, and preserves all previous outputs. A single native build with an observer uses batch staging and skips per-file build caches.

The [emission observer example](examples/emission-observers) observes root LLVM IR and a child executable in one invocation.

### Mode annotations

The form `Type @ mode mode` checks guarantees already implied by a value's type and Dahl ownership. For example, `slice<u32> @ local read` checks that a parameter is a borrowed read-only view. `mutableSlice<u32> @ local unique` checks that it is an exclusive borrowed view. Write `(def(u32) returns u32) @ once stateless` for a pure callable that can be called at most once. It participates in ownership checking. Invoking a once binding consumes it. Moving it to an ordinary reusable callable parameter is rejected.

Available mode assertions include `local`, `global`, `unique`, `aliased`, `many`, `portable`, `uncontended`, `shared`, `contended`, `read`, `read_write`, `immutable`, `stateless`, `unyielding`, and `forkable`. Most assertions check guarantees implied by the type. For a text or shared slice binding or signature, `global` checks the backing storage and loans. `mutableSlice<T> @ write` narrows a mutable slice over supported copyable elements. Writing and `len()` are permitted. Reading, iterating, and borrowing its elements are rejected. Passing a write-only view as an ordinary readable mutable slice is rejected. The write-only view has the ordinary slice ABI.

```dahl
pure def forward<mode L: locality>(value: text @ L read) returns text @ L:
    return value
```

Mode parameters follow the type, constant, and effect parameters in a synchronous function declaration and count toward its eight generic binders. Each mode parameter binds one top-level input. A `mode L: locality` on a borrowed input and result preserves the argument's lifetime. The same implementation accepts a local borrow or a program-lifetime value, and the origin checks still prevent a local borrow from escaping.

```dahl
def clearFirst<mode A: access>(buffer: mutableSlice<u32> @ A) returns mutableSlice<u32> @ A uses mutation:
    buffer[0] = 0
    return move buffer
```

A `mode A: access` binds a readable or write-only concrete mutable slice. The body checks against write-only access. A `mode M: multiplicity` binds a concrete callable, which the body may invoke at most once. A signature can combine axes or bind separate parameters of the same axis. If the result shares an access or multiplicity mode, it must transfer the input bound by that particular mode directly. A direct call preserves that input's readability or callable reuse on the result. Every input still obeys ordinary lifetime and ownership checks. These modes add no runtime argument or wrapper. Other parameterized axes and broader mode inference remain future work.

#### Program-lifetime text and shared slices

`text @ global` and `slice<T> @ global` require program-lifetime backing without a local loan. These annotations are available on typed runtime locals and top-level parameters and results of synchronous Dahl functions. Text literals have program lifetime. A derived shared slice such as the result of `.bytes()` on global text keeps that lifetime. A view of an owned local string or array carries its ordinary shorter lifetime.

```dahl
pure def label(input: text @ global) returns slice<u8> @ global:
    return input.bytes()

def main():
    const bytes: slice<u8> @ global = label("Dahl")
    print(bytes.len())
```

An annotated local checks its initializer and each assignment. A global parameter requires that guarantee at each named call, including calls through a bundle import and named worker starts. Worker starts still obey the ordinary transfer and named-borrow rules. A global result checks every returning path and the caller receives the view without retaining a loan on the arguments. A function with a global result may accept multiple borrowed inputs. An ordinary borrowed result still permits at most one input with an unqualified lifetime.

Functions with a global view contract use the ordinary text and slice ABI. Build replacements and rewrites preserve the contract. An implementation can accept a less restrictive input or promise a stronger result. Standalone borrowed-view field annotations, calls from the evaluator or a resumable path, and async or platform signatures remain outside this draft.

#### Global view contracts on callables

Callable types can carry `@ global` on their text and shared-slice inputs and results. A function value with a global view contract infers a callable type with the same qualifiers. A qualified callable can be stored, returned, or passed to another runtime function. The call checks the actual arguments against its callable type, and a global result carries no loan on the arguments.

```dahl
pure def bytesOf(input: text @ global) returns slice<u8> @ global:
    return input.bytes()

pure def measure(read: def(text @ global) returns slice<u8> @ global) returns usize:
    return read("Dahl").len()

def main():
    const reader = bytesOf
    print(measure(reader))
```

In a callable conversion, the implementation may accept a less restrictive input than the destination type requires. It may return a stronger lifetime guarantee. The destination type determines the guarantees visible after conversion. An ordinary borrowed result permits at most one borrowed input with an unqualified lifetime. Nested callable signatures retain matching locality contracts. Effect bounds and once-only usage are checked separately, and effect-row specialization and multiplicity changes preserve the qualifiers. These annotations are erased from the native ABI.

### Bulk slice operations

Direct `par` operations use shared input slices and caller-owned exclusive output slices over supported copyable array elements. Kernels have a closed empty effect row. Direct operations process indices in their defined order and preserve existing trap semantics. LLVM may vectorize legal loops. Direct operators make no implicit heap allocations.

Map, zip and prefix fold require equal lengths. `filterInto` requires capacity for the full input, compacts stably, returns the number written, and leaves the unused tail intact. `gatherInto` permits repeated `usize` indexes and validates every index before writing any output. `fold` takes an initial value and performs an exact left fold. `prefixFoldInto` writes the corresponding inclusive prefixes using the same accumulator rule. Output writes contribute `mutation`. The aliases and lifetimes of the input and output—including views made from the same owner—must satisfy ordinary Dahl borrowing.

`par.reduce(input, par.wrappingSum<u32>())` uses a certified associative operation and returns its identity for an empty input. `par.scanInto(input, move output, par.wrappingSum<u32>())` writes the inclusive prefixes to a same-length output. The supported unsigned-integer monoids are `wrappingSum`, `bitAnd`, `bitOr`, `bitXor`, `minimum`, and `maximum`. Their types must match the input element type. Use the ordered fold or prefix fold to preserve arbitrary callback order, including strict floating-point addition.

`par.affineU32()` composes affine maps represented by `(u32, u32)` pairs. Combining `(a, b)` then `(c, d)` yields `(c * a, c * b + d)` with wrapping arithmetic, starting from the identity `(1, 0)`. The combination is associative and preserves operand order.

`par.treeReduce(input, identity, combine, move scratch)` combines adjacent pairs left to right at each level, carries an odd trailing element, and repeats until one value remains. Empty input yields the identity. For input of two or more elements, supply readable scratch for the first level rounded up. `par.treeReduce(input, identity, combine)` accepts a named, provably total scalar kernel and computes the same grouping with a depth-first traversal. The depth-first form performs linear work, uses logarithmic stack depth, and requires no scratch, heap allocation, worker threads, or mutation effect of its own. The scratch form preserves level-by-level call order for a callback that might trap or diverge.

`par.segmentedScanInto(input, offsets, move output, monoid)` performs an inclusive scan per segment, including empty segments. The offsets must start at zero, be nondecreasing, and end at the input length. It checks offsets and lengths before writing.

`par.scatterInto(values, indexes, move destination, move scratch)` returns `result<unit, parError>`. Scratch is a `u8` slice with space for one marker per destination element. The operation validates equal input lengths, scratch capacity, and valid distinct indexes before writing the destination. Errors are `parError.length`, `parError.scratch`, `parError.bounds`, or `parError.duplicate`. A failed operation preserves the destination. Scratch contents are temporary.

`par.mapIntoOn(pool, input, move output, kernel, grain)`, `par.mapInPlaceOn(pool, move output, kernel, grain)`, and `par.zipMapIntoOn(pool, first, second, move output, kernel, grain)` use an exclusive reference to a persistent worker pool. They check the grain, input/output shape, job count, and job payload size before submitting jobs. The scalar kernel must be provably total and have no effects. The operation waits for all disjoint ranges and contributes `threads` and `mutation`. It uses the pool's existing workers and slots. Nonempty map and zip batches require 24 and 32 bytes per slot, respectively.

`par.filterIntoOn(pool, input, move output, predicate, grain, move mask, move counts)` returns the number of elements retained. Output capacity must be at least the input length. Supply a mutable `u8` mask with one byte per input element and a mutable `usize` count slice with one entry per chunk. For nonempty input the chunk count is the smaller of the worker count and `max(1, input.len() / grain)`. A nonempty filter batch requires 40 bytes per job slot. It validates all capacities before starting. Workers evaluate the predicate once per element and count each chunk's matches. Ordered chunk offsets give the copy jobs disjoint output ranges. The result preserves input order and leaves the unused output tail intact. The operation uses existing workers and caller-provided scratch, with no per-batch allocation.

`par.reduceOn(pool, input, monoid, grain, move scratch)` and `par.scanIntoOn(pool, input, move output, monoid, grain, move scratch)` accept the certified unsigned or affine monoids. Supply one `usize` scratch entry per chunk and at least 48 bytes per job slot for nonempty work. Each chunk computes ordered prefixes or a subtotal. For a scan, the compiler's runtime combines the subtotals in input order and applies the resulting prefix to each disjoint chunk. Empty reductions return the identity. Empty scans leave the output untouched. Both operations contribute `threads` and `mutation` and reuse the caller's pool and scratch.

`par.gatherIntoOn(pool, input, indexes, move output, grain)` validates lengths and every index before submitting a copy job. Repeated gather indexes are allowed. `par.scatterIntoOn(pool, values, indexes, move output, grain, move scratch)` uses the same `result<unit, parError>` preflight as serial scatter. Only valid, distinct destinations can reach dispatch. Both operations reuse the existing pool and need 40 bytes per job slot for nonempty work.

`par.segmentedScanIntoOn(pool, input, offsets, move output, monoid, grain, move scratch)` has the same offset and length requirements as the serial segmented scan. It computes per-chunk prefixes and then carries prefixes across chunk boundaries within each continuing segment. It preserves operand order, including for affine composition. Supply one `usize` scratch entry per chunk and at least 72 bytes per job slot for nonempty work.

`par.treeReduceOn(pool, input, identity, combine, grain, move firstScratch, move secondScratch)` uses the same fixed pairing order as the serial tree, independently of worker count or grain. `combine` must be a named, provably total scalar kernel. For at least two inputs, the first scratch slice needs `ceil(input.len() / 2)` entries. If that first level contains more than one element, the second scratch slice needs `ceil(firstLevelLength / 2)` entries. Levels alternate between the scratch slices. An odd trailing element advances unchanged. Empty input returns the identity and a singleton returns its element without dispatch. Nonempty batches with pairs need 24 bytes per job slot.

`par.scratchNeeded(filter, length, workers, grain)` returns `result<(usize, usize), parError>` with byte size and alignment. It includes the filter mask padded to alignment 8 and one eight-byte count per chunk. With `reduce`, `scan`, or `segmentedScan`, it includes only the chunk entries. Empty input requires zero bytes. Invalid worker or grain counts and unrepresentable sizes return `parError.scratch`. The pooled operations still take separate typed scratch slices.

Use `par.input`, `par.map`, and `par.zipMap` inline or bind them to immutable locals. Compose or reuse a named plan with `par.writeInto` or `par.reducePlan`. Its input loans remain live for the binding's scope. A plan stays inside the declaring function and cannot cross suspension. The compiler validates reachable shapes before execution and evaluates a shared node once per element per traversal, without intermediate arrays. Additional pooled operators and last-use loan shortening remain future work.

### Total kernels for fusion, pools, and fixed trees

Reorderable plans, pooled callback operations, and the scratch-free serial `treeReduce` require named, synchronous kernels with concrete signatures. Supported parameter and result types are integers, Booleans, `f32`, and `f64`, subject to the operation's supported slice element types. A kernel and every direct helper must have a closed empty effect row. The compiler checks typed bodies and their resolved call graph before emitting the operation. Scalar locals, assignment, branches, direct calls, wrapping integer arithmetic, comparisons, Boolean logic, and IEEE floating-point arithmetic can pass this check.

```dahl
pure def bump(value: u32) returns u32:
    return wrappingAdd(value, 1)

pure def adjust(value: u32) returns u32:
    if value >= 10:
        return value
    return bump(value)

def adjustedTotal(input: slice<u32>) returns u32:
    return par.reducePlan(par.map(par.input(input), adjust), par.wrappingSum<u32>())
```

The proof rejects checked operations that may trap, unproved loops, cycles in the direct call graph, indirect calls, external calls, and runtime operations involving non-scalar values. The proof is conservative about checked arithmetic even when a preceding condition narrows an operand. It limits its recursive analysis to 128 call frames. When a kernel fails the proof, use the corresponding ordered direct operation or the serial `treeReduce` overload with scratch. Build replacements and rewrites must preserve the proof for every affected kernel, including edits to a transitive helper.

#### Statically bounded integer ranges

An integer `for` range can pass the kernel proof when its start, exclusive stop, and step are compile-time integer values. Use integer literals, named scalar constants, or a `comptime(...)` result. The omitted step is one. An explicit step must be nonzero even when the range would be empty. The induction variable is immutable and advances toward the endpoint or exits at the integer type's limit. The proof checks the whole body, including nested loops and direct calls. A `break` or `continue` can shorten the work within the existing range bound.

```dahl
constant Stop: u32 = 4

pure def adjust(value: u32) returns u32:
    total = value
    for index in (0u32, Stop, 2u32):
        total = wrappingAdd(total, wrappingAdd(index, 1))
    return total

def adjustedTotal(input: slice<u32>) returns u32:
    return par.reducePlan(par.map(par.input(input), adjust), par.wrappingSum<u32>())
```

`while`, array and slice iteration, and ranges over runtime values still require the ordered path. Certification adds no runtime work. Floating arithmetic preserves the existing per-element evaluation rules, including NaNs and signed zero. Floating addition still uses ordered folds or the specified fixed pairing in tree reduction. More general termination and value-range proofs remain future work.

## Design references

- [The Rust Book on modules and privacy](https://doc.rust-lang.org/book/ch07-02-defining-modules-to-control-scope-and-privacy.html)
- [Futhark in-place updates](https://futhark-lang.org/examples/inplace.html)
- [Koka and Perceus](https://www.microsoft.com/en-us/research/project/koka/)
