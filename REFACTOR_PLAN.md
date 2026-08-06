# BlitzMax NG -- Compiler & Build System Refactor Plan

## Executive Summary

This document analyses open bugs in **bcc** (the BlitzMax NG compiler) and **bmk** (the build tool), prioritises them, identifies root causes, and proposes a four-phase plan to fix critical bugs, eliminate technical debt, implement missing language features, and redesign the AST and build pipeline for long-term extensibility.

---

## 1. Issue Inventory & Triage

### 1.1 Generics (bcc) -- 8 open issues

| # | Title | Severity | Root Cause Area |
|---|-------|----------|-----------------|
| [753](https://github.com/bmx-ng/bcc/issues/753) | Undefined references for TTreeMaps in imports | **P0 -- Blocker** | Generic instantiation not emitted for cross-file imports; linker symbol `gimpl_*` missing |
| [724](https://github.com/bmx-ng/bcc/issues/724) | Nested generics (`TLinkedList<TLinkedList<T>>`) | **P0 -- Blocker** | Type resolution flattens nested generic params; `AddLast` overload resolution fails when inner generic is itself generic |
| [501](https://github.com/bmx-ng/bcc/issues/501) | Segfault when stack-importing TStack across files | **P0 -- Blocker** | Null pointer in generic instantiation table when same generic is referenced from multiple translation units before instantiation completes |
| [617](https://github.com/bmx-ng/bcc/issues/617) | Unused nested generics unable to compile | **P1 -- High** | Dead-code paths still trigger incomplete instantiation |
| [614](https://github.com/bmx-ng/bcc/issues/614) | Generics self-increment issue | **P1 -- High** | Operator resolution inside generic methods does not propagate type parameter bindings |
| [376](https://github.com/bmx-ng/bcc/issues/376) | No semantic analysis of generic code before instantiation | **P1 -- Design debt** | Generics are template-style; no pre-instantiation checking -- semantic errors only surface at use site |
| [302](https://github.com/bmx-ng/bcc/issues/302) | FR: Generic functions and methods | **P2 -- Enhancement** | Not yet implemented |
| [299](https://github.com/bmx-ng/bcc/issues/299) | Generics and Reflection | **P2 -- Enhancement** | Reflection metadata not generated for generic types |

**Root cause summary -- Generics:**
The generics subsystem in bcc treats generics as textual templates. Code inside generic types is parsed but **not semantically analysed** until concrete type arguments are supplied (issue #376). This means:
- Cross-file generic instantiation can silently fail to emit the `gimpl_*` C symbol because the import graph does not track which concrete instantiations are needed by downstream files (#753).
- Nested generics (`T<T<U>>`) break because the type substitution pass is single-level; it does not recurse into generic arguments (#724).
- Concurrent/multi-file instantiation of the same generic causes null-pointer crashes because the instantiation table is shared mutable global state with no guard (#501).

### 1.2 Function Pointers (bcc) -- 9 open issues

| # | Title | Severity | Root Cause Area |
|---|-------|----------|-----------------|
| [686](https://github.com/bmx-ng/bcc/issues/686) | Function pointer assignment generates incompatible pointer type in C | **P0 -- Blocker** | C translator emits raw `Byte Ptr` return instead of proper function-pointer cast |
| [662](https://github.com/bmx-ng/bcc/issues/662) | Null-function-pointer wrapper commit causes segfaults | **P0 -- Blocker** | Wrapper functions for null-check emit incorrect call sequences; breaks overloaded methods |
| [626](https://github.com/bmx-ng/bcc/issues/626) | First-class functions do not work in NG | **P0 -- Blocker** | Array-of-function-pointer indexing then invocation parsed as string invocation |
| [664](https://github.com/bmx-ng/bcc/issues/664) | Incorrect variance checks for function type conversion | **P1 -- High** | Co/contravariance of return/param types is backwards in assignability check |
| [681](https://github.com/bmx-ng/bcc/issues/681) | Assigning function pointers ignores `Var` argument differences | **P1 -- High** | Type compatibility check for function types ignores `Var` modifier on parameters |
| [562](https://github.com/bmx-ng/bcc/issues/562) | Auto array element has no type (function pointer array) | **P1 -- High** | Array literal type inference does not handle function-pointer element types |
| [484](https://github.com/bmx-ng/bcc/issues/484) | Array-of-function literals cause errors when indexed directly | **P1 -- High** | Parser/AST treats `[F][0]` as two separate expressions rather than index-into-literal |
| [444](https://github.com/bmx-ng/bcc/issues/444) | Function/Method references wrongly interpreted as calls | **P1 -- High** | Missing parentheses on function ref in expression context silently treated as call |
| [698](https://github.com/bmx-ng/bcc/issues/698) | Wrong overload used when argument is a function result | **P2 -- Medium** | Overload resolution evaluates return type of call before selecting correct overload |

**Root cause summary -- Function Pointers:**
The C translator (`ctranslator`) does not model function-pointer types as first-class `TType` nodes. Instead, they are often collapsed to `Byte Ptr` during code generation, which:
- Loses the parameter/return signature, causing GCC 14+ to reject implicit conversions (#686).
- Makes the null-wrapper pass emit wrappers with wrong signatures (#662).
- Prevents the parser from recognising `expression()` on an array element of function-pointer type, because the element type resolves to non-callable (#626, #562, #484).

The variance check in `TFunctionType.ExtendsType()` (or equivalent) has the subtype relationship inverted for parameter types (#664). The `Var` modifier is simply not checked (#681).

### 1.3 Build System (bmk) -- Key issues

| # | Title | Severity | Root Cause Area |
|---|-------|----------|-----------------|
| [133](https://github.com/bmx-ng/bmk/issues/133) | bmk ignores configured options for some actions | **P1 -- High** | `config.bmk` loaded after version info display; options not applied to all code paths |
| [93](https://github.com/bmx-ng/bmk/issues/93) | Custom conditionals (`-ud`) not recognised in quick builds | **P1 -- High** | Quick-scan cache key does not include user-defined conditionals |
| [69](https://github.com/bmx-ng/bmk/issues/69) | Module recompile not enforced on big compiler changes | **P1 -- High** | No ABI/API version stamp in precompilate filenames |
| [123](https://github.com/bmx-ng/bmk/issues/123) | `@bmk` pragma ignored in main source file | **P1 -- High** | Pragma parsing in bcc exits the header loop before reaching pragma tokens (see bcc #656) |
| [138](https://github.com/bmx-ng/bmk/issues/138)/[137](https://github.com/bmx-ng/bmk/issues/137) | Incorrect `-no-exceptions` removal for cc_opts | **P1 -- High** | String replacement logic in option processing is fragile |

**Root cause summary -- bmk:**
bmk's architecture is heavily global-state driven. The file [`bmk_config.bmx`](bmk_config.bmx) declares ~50 mutable globals that are read/written from everywhere. The build pipeline in [`bmk_make.bmx`](bmk_make.bmx) (1942 lines) mixes configuration parsing, dependency scanning, compilation dispatch, and linking into a single monolithic flow. The `.bmk` scripting layer (Lua-based, in [`make.bmk`](make.bmk)) is powerful but lacks type safety and makes it hard to reason about build ordering.

Key architectural problems:
1. **No build graph** -- dependencies are scanned linearly; there is no DAG representation, making parallel builds fragile and incremental builds unreliable.
2. **Cache invalidation is filename-based** -- the quick-scan cache uses filename munging ([`bmk_config.bmx:14`](bmk_config.bmx:14) `ALL_SRC_EXTS`) but does not hash content or include all relevant flags.
3. **No ABI versioning** -- compiler changes do not force module recompilation (#69).
4. **Global mutable state** -- all options are globals, making it impossible to run multiple configurations in one process or test in isolation.

### 1.4 Other Notable bcc Bugs (Quick Wins)

| # | Title | Severity | Effort |
|---|-------|----------|--------|
| [656](https://github.com/bmx-ng/bcc/issues/656) | `@bmk` pragma broken since 0.139 | **P0** | Small -- move pragma check before `Default: Exit` in parser |
| [683](https://github.com/bmx-ng/bcc/issues/683) | Structs with fields "o1"/"o2" fail to compile | **P1** | Small -- name collision with internal C variables |
| [684](https://github.com/bmx-ng/bcc/issues/684) | Struct fields not modifiable via methods | **P1** | Medium -- struct method semantics pass self by value |
| [705](https://github.com/bmx-ng/bcc/issues/705) | Constructor chaining broken in structs | **P1** | Medium |
| [670](https://github.com/bmx-ng/bcc/issues/670) | Multi-line strings break error line numbers | **P2** | Small |
| [584](https://github.com/bmx-ng/bcc/issues/584) | DebugLog not ignored in release builds | **P2** | Small |

---

## 2. Priority Matrix

### Blockers (must fix before any refactoring)
1. **bcc #662** -- Null-wrapper segfaults (regression, breaks existing code)
2. **bcc #686** -- Function pointer type mismatch (breaks GCC 14+ builds)
3. **bcc #626** -- First-class function arrays broken
4. **bcc #753** -- Cross-file generic instantiation linker errors
5. **bcc #501** -- Generic segfault on cross-file import
6. **bcc #656** -- `@bmk` pragma broken (quick fix available)

### Quick Wins (high value, low effort)
1. **bcc #656** -- Pragma parse order fix (~5 lines in `parser.bmx`)
2. **bcc #683** -- Struct field name collision (~rename internal vars)
3. **bcc #670** -- Line number tracking for multi-line strings
4. **bcc #584** -- Strip DebugLog in release mode
5. **bmk #138/#137** -- Fix string replacement for `-no-exceptions`

### Deferrable (important but not blocking)
1. **bcc #376** -- Pre-instantiation semantic analysis of generics (large, Phase 3-4)
2. **bcc #302** -- Generic functions/methods (Phase 3)
3. **bcc #299** -- Generics reflection (Phase 4)
4. **bmk #67** -- Replace custom BMK-script with Lua properly (Phase 4)
5. **bmk #69** -- ABI version stamping (Phase 2)

---

## 3. Phased Plan

### Phase 1: Critical Bug Fixes

**Goal:** Make existing features work correctly. No architectural changes, just targeted patches.

#### 1A. Function Pointer Null-Wrapper Regression (bcc #662)

**Diagnosis:** Commit `600b543` added wrapper functions for null function-pointer error handling. The wrappers do not preserve the original function signature correctly when the target function has overloads.

**Proposed fix:**
- In `ctranslator.bmx`, locate the null-wrapper emission code (around `TransFunc`/`TransFuncPtr`).
- The wrapper must be generated with the exact same signature as the function pointer's declared type, not the resolved overload.
- Add a test case: function pointer to an overloaded method, called through the pointer.

#### 1B. Function Pointer Type Cast in C Output (bcc #686)

**Diagnosis:** When assigning a `Byte Ptr`-returning function to a typed function-pointer global, the C translator emits a raw pointer assignment without casting.

**Proposed fix:**
- In the C translator's assignment emission, when the LHS is a function-pointer type and the RHS is `Byte Ptr`, emit an explicit C cast: `(return_type (*)(param_types))rhs`.
- This is specifically needed in the pattern `Global fp:RetType(params) = HelperReturningBytePtr(...)`.

#### 1C. First-Class Function Arrays (bcc #626, #562, #484)

**Diagnosis:** Three related issues all stem from the same root: function-pointer types are not properly tracked through array operations.

**Proposed fix (in bcc):**
- **Array literal type inference** (`#562`): In the array literal handler, when elements are function references, propagate the function type as the array element type instead of falling through to "no type".
- **Direct indexing of array literals** (`#484`): The parser must recognise `[expr, ...][index]` as an index operation on a temporary array, not as two separate expressions. This likely needs a small grammar adjustment in the expression parser.
- **Invocation of array element** (`#626`): Once the element type is correctly a function type, the invocation `arr[i](args)` should resolve. The current error "Expression of type String cannot be invoked" indicates the element type collapsed to the return type.

#### 1D. Cross-File Generic Instantiation (bcc #753, #501)

**Diagnosis:** When a generic type is instantiated in an imported file, the compiler does not emit the `gimpl_*` symbol into the correct translation unit. The instantiation table is a global that gets corrupted when multiple files reference the same generic with different type arguments.

**Proposed fix:**
- Track which concrete instantiations are needed per translation unit. When processing imports, collect instantiation requests and ensure each required `gimpl_*` is emitted in at least one `.c` file that will be linked.
- For the segfault (#501): add null-checks in the instantiation table lookup. The crash occurs when looking up an instantiation that was started but not completed because a second file triggered re-entry.
- Long-term: this needs a proper instantiation registry (Phase 2), but a short-term fix of "emit on demand, guard against re-entry" should stabilise it.

#### 1E. Quick Wins

- **bcc #656**: In `parser.bmx`, `ParseMain()` method: move the pragma check (`If _tokeType = TOKE_PRAGMA`) into the `Default` case of the `Select` statement, before `Exit`. This was identified and patched by the reporter.
- **bcc #683**: Rename internal C variables `o1`/`o2` to `_bmx_o1`/`_bmx_o2` or similar to avoid collision with user-defined struct fields.
- **bmk #137/#138**: Fix the string replacement that strips `-no-exceptions` from `cc_opts` -- use proper token-based option manipulation instead of substring replacement.

#### 1F. Variance Check Fix (bcc #664, #681)

**Proposed fix:**
- In the function-type compatibility check (likely `TFunctionType.ExtendsType` or `EqualsFunc`), swap the direction of the subtype check for parameter types (parameters are *contravariant*: a function accepting `Object` can be assigned to a variable expecting a function accepting `String`).
- Add a check for the `Var` modifier: two function types are only compatible if `Var` modifiers match on all corresponding parameters.

---

### Phase 2: Technical Debt Elimination

**Goal:** Refactor the internals that cause recurring bugs. Make the codebase testable and maintainable.

#### 2A. bmk -- Eliminate Global State

**Current state:** [`bmk_config.bmx`](bmk_config.bmx) has ~50 `Global` declarations for options. These are mutated from `ParseConfigArgs`, from `.bmk` scripts, and from various points in the build pipeline.

**Proposed refactor:**
1. Create a `TBuildConfig` type that holds all build options as fields.
2. Pass `TBuildConfig` explicitly through the build pipeline instead of reading globals.
3. The entry point creates a single `TBuildConfig` from command-line args + config files, then passes it down.
4. This immediately enables: multiple configs in one process, unit testing of build logic, and eliminates hidden coupling.

#### 2B. bmk -- Introduce a Build Graph (DAG)

**Current state:** [`bmk_make.bmx`](bmk_make.bmx) processes files linearly. Dependency tracking is ad-hoc.

**Proposed refactor:**
1. Introduce a `TBuildNode` type representing a compilation unit (source file, object file, or link target).
2. Build a directed acyclic graph of dependencies during the scan phase.
3. The execution phase walks the DAG, parallelising independent nodes via [`TProcessManager`](bmk_pm_ng.bmx).
4. Cache invalidation becomes: hash the node's inputs (source content + compiler flags + dependency hashes). If the hash matches the cached output, skip.
5. This fixes bmk #93 (custom conditionals in cache key) and #69 (ABI versioning as part of the hash).

#### 2C. bmk -- ABI Version Stamping

Add a `BMK_ABI_VERSION` constant (alongside [`BMK_VERSION`](version.bmx:3) in `version.bmx`). Include it in the build hash for all module precompilates. When the ABI version changes, all cached outputs are invalidated.

#### 2D. bcc -- Separate Parser, Semantic Analysis, and Code Generation

**Current state (inferred from issue discussions):** The parser, type checker, and C translator are interleaved. The parser directly creates AST nodes that carry code-generation concerns. Semantic analysis happens partially during parsing and partially during translation.

**Proposed refactor:**
1. **Parser** produces a clean, untyped AST.
2. **Semantic analyser** walks the AST, resolves names, checks types, and annotates nodes with type information. This is a separate pass.
3. **C translator** walks the typed AST and emits C code. It does not do any name resolution or type checking.
4. This separation is critical for Phase 3 features (generics need pre-instantiation semantic analysis) and Phase 4 (adding new backends).

#### 2E. bcc -- Generic Instantiation Registry

Replace the current global instantiation table with a proper registry:
1. Each generic type declaration gets a unique ID.
2. When a concrete instantiation is requested, the registry checks if it already exists (by generic ID + type arguments).
3. If not, it performs instantiation in a controlled context (no re-entry).
4. The registry tracks which translation units need each instantiation's symbols.
5. At link time, ensure exactly one definition of each `gimpl_*` exists.

---

### Phase 3: New Language Features

**Goal:** Implement the requested language features, building on the clean architecture from Phase 2.

#### 3A. Working Function Pointers (complete)
- All Phase 1 fixes applied.
- First-class function values: functions and methods can be referenced as values, stored in arrays, passed as arguments, returned from functions.
- Proper type checking with co/contravariance.
- Function pointer arrays with correct type inference.

#### 3B. Working Generics (complete)
- Pre-instantiation semantic analysis (#376).
- Nested generics (#724).
- Generic functions and methods (#302).
- Generic structs (#301).
- Cross-file instantiation without linker errors.

#### 3C. Working Callbacks
- Formalise callback types as a distinct concept (not just function pointers).
- Support closures/delegates (#360) -- captured variables, proper lifetime management.
- Closure conversion in the C translator: emit a struct for captured variables + a trampoline function.

#### 3D. Const String Arrays
- Allow `Const` arrays of strings (and other immutable reference types).
- Emit them as `static const` in C for placement in read-only data sections.
- Optimisation: deduplicate identical const string arrays at link time.

#### 3E. Optional Named Parameters
- Syntax: `Function Foo(x:Int, y:Int = 0, z:String = "default")` already exists for defaults.
- Add named calling syntax: `Foo(z="hello", x=42)`.
- Implementation: the parser collects named arguments, the semantic analyser reorders them to match the declaration, fills in defaults for missing ones.
- The C translator emits a normal positional call after reordering.

#### 3F. Case-Sensitive Variables
- Add a compiler flag (`-casesensitive` or a module-level directive) that makes variable names case-sensitive.
- In the symbol table, stop lower-casing identifiers when this mode is active.
- Provide a migration path: warn when two identifiers differ only by case in the same scope.

#### 3G. Enhanced Compiler Directives

**Current state:** The conditional system ([`options_parser.bmx`](options_parser.bmx)) supports `?platform`, `?debug`, `?not`, and basic comparisons.

**Proposed enhancement:**
- Allow version comparisons: `?bcc >= 0.158`, `?bmk >= 3.56`.
- Allow build-tool version checks: `?gcc >= 12`, `?llvm >= 18`, `?clang >= 17`.
- Implementation: extend the [`TOptParser`](options_parser.bmx:17) to recognise tool-name tokens and look up their versions from the build environment. Add `>=`, `<=`, `!=` operators. The version values are populated by bmk at startup (it already queries [`GCCVersion()`](bmk_ng.bmx:29)).

#### 3H. Ternary Operator

- Syntax: `var = a ? b : c`
- AST: Add a `TTernaryExpr` node with three children: condition, true-branch, false-branch.
- Parser: handle `?` as a binary operator with low precedence, followed by `:` separating the two result expressions.
- Semantic analysis: condition must be boolean-convertible; true/false branches must have a common type.
- C translator: emit `(condition) ? (true_expr) : (false_expr)`.

#### 3I. C-Style Switch with Jump Tables

- Extend `Select/Case` to support integer-range cases with O(1) dispatch.
- When all case values are dense integers, emit a C `switch` statement (which GCC/Clang compile to a jump table).
- When case values are sparse, fall back to if-else chain but emit it as a C `switch` anyway (the C compiler will choose the best strategy).
- Add range syntax: `Case 1..10` for contiguous ranges.

#### 3J. O(1) Code Generation Priority

- Audit generated C code for unnecessary indirection.
- Issue #579 notes `o->clas->func` triple indirection for method calls. Replace with direct function pointers where the type is statically known.
- Use `static inline` for small methods when the C compiler supports it.
- Emit `__builtin_expect` hints for error paths.

---

### Phase 4: AST & Build System Redesign

**Goal:** A clean, modular, extensible architecture that can support new backends (LLVM, etc.) and new language features with minimal friction.

#### 4A. New AST Design

1. **Immutable AST nodes** -- each compiler pass produces a new tree (or annotated view) rather than mutating in place.
2. **Visitor pattern** -- all passes (semantic analysis, optimisation, code generation) are implemented as visitors, making it trivial to add new passes.
3. **Type system as first-class data** -- `TType` hierarchy with proper support for generics (`TGenericType`, `TTypeParameter`, `TConcreteType`), function types (`TFunctionType` with variance annotations), and structs.
4. **Source location tracking** -- every AST node carries file/line/column for accurate error messages.
5. **Serialisation** -- the AST can be serialised to/from a binary format for caching (precompiled module headers).

#### 4B. New Build System Architecture

1. **Build graph with content hashing** -- SHA-256 of source + flags + dependency hashes determines whether a node needs rebuilding.
2. **Modular compilation pipeline** -- each step (parse, analyse, translate, compile-C, link) is a distinct, testable module.
3. **Plugin system for backends** -- the C translator becomes one backend; LLVM can be added as another without touching the core.
4. **Parallel by default** -- the build graph enables maximum parallelism automatically.
5. **Reproducible builds** -- deterministic output given the same inputs.
6. **Proper error recovery** -- build errors in one module don't prevent building independent modules.

#### 4C. Module System Improvements

1. **Precompiled module headers** -- serialised typed AST, so importing a module does not require re-parsing its source.
2. **Module versioning** -- semantic versioning for modules, checked at import time.
3. **Dependency resolution** -- automatic download and version management of module dependencies.

---

## 4. Dependency Graph Between Phases

```
Phase 1 (Bug Fixes)
    |
    v
Phase 2 (Technical Debt)
    |
    +---> 2D (Parser/Analyser/Translator separation) is prerequisite for Phase 3B, 3C, 3H, 3I
    +---> 2E (Generic registry) is prerequisite for Phase 3B
    +---> 2A, 2B (bmk refactor) is prerequisite for Phase 4B
    |
    v
Phase 3 (Language Features) -- can be parallelised:
    3A (Function pointers)     -- depends on Phase 1B, 1C, 1F
    3B (Generics)              -- depends on Phase 2D, 2E
    3C (Callbacks/closures)    -- depends on Phase 2D
    3D (Const string arrays)   -- independent
    3E (Named parameters)      -- depends on Phase 2D
    3F (Case sensitivity)      -- mostly independent
    3G (Enhanced directives)   -- depends on bmk version info plumbing
    3H (Ternary)               -- depends on Phase 2D
    3I (Jump-table switch)     -- depends on Phase 2D
    3J (O(1) codegen)          -- depends on Phase 2D
    |
    v
Phase 4 (Redesign) -- builds on everything above
```

---

## 5. Estimated Effort

| Phase | Estimated Duration | People |
|-------|-------------------|--------|
| Phase 1 | 2-4 weeks | 1-2 developers |
| Phase 2 | 4-8 weeks | 2-3 developers |
| Phase 3 | 8-16 weeks (parallelisable) | 2-4 developers |
| Phase 4 | 12-20 weeks | 3-5 developers |

These are rough estimates assuming familiarity with the codebase. Phase 3 items can be developed in parallel once Phase 2 is complete.

---

## 6. Files to Request / Examine Next

To begin implementing Phase 1 fixes, we need access to the **bcc** repository, specifically:

1. `ctranslator.bmx` -- C code generation, function pointer emission, null-wrapper logic
2. `parser.bmx` -- expression parsing, array literal handling, pragma parsing
3. `decl.bmx` -- type declarations, generic instantiation table
4. `semant.bmx` or equivalent -- semantic analysis, type checking, `ExtendsType`
5. `types.bmx` or equivalent -- `TType` hierarchy, `TFunctionType`
6. `translator.bmx` -- base translator class

For bmk, the local repository already contains all needed files. The key files for Phase 2 refactoring are:
- [`bmk_config.bmx`](bmk_config.bmx) -- global state to encapsulate
- [`bmk_make.bmx`](bmk_make.bmx) -- build pipeline to restructure
- [`bmk_ng.bmx`](bmk_ng.bmx) -- core processor to modularise
- [`make.bmk`](make.bmk) -- build script definitions
- [`options_parser.bmx`](options_parser.bmx) -- conditional expression parser to extend
- [`version.bmx`](version.bmx) -- version constants

---

## 7. Next Steps

1. **Immediate**: Share the bcc source files listed above so we can begin writing patches for Phase 1.
2. **Week 1**: Implement and test fixes for #662, #686, #656 (highest impact, most constrained).
3. **Week 2**: Fix #626/#562/#484 (function pointer arrays) and #753/#501 (generics cross-file).
4. **Week 3-4**: Fix #664/#681 (variance), remaining quick wins, begin Phase 2A (config encapsulation).
5. **Ongoing**: Each fix should include a regression test case based on the reproduction steps in the issue.
