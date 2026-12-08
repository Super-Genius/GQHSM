@AGENTS.md

<!-- GSD:project-start source:PROJECT.md -->

## Project

**GQHSM**

GQHSM is a C# application for visual editing of Quantum Hierarchical State Machines — a WinForms editor (StateProto/MurphyPA incl. the H2D hierarchical 2-D drawing editor) on top of an XML-driven hierarchical state machine runtime (qf4net, the C# port of Miro Samek's Quantum Framework, plus the GQHSM glue layer). Originally a ~2005–2010 Google Code project, revived here to build and run again on modern machines with JSON import/export added alongside the existing XML persistence.

**Core Value:** Existing GQHSM XML state machines still load and run unchanged, and any state machine can round-trip losslessly between XML and JSON.

### Constraints

- **Runtime**: .NET Framework / Mono only — no modern .NET this milestone; editor must run on macOS/Linux via Mono's WinForms
- **Platforms**: macOS, Linux, Windows
- **Compatibility**: existing `.xml` state machine format is the source of truth and must keep loading unchanged
- **Build**: CMake via cmaketemplate submodule under `build/` (pattern per genius-ai-boss); cmaketemplate owns all cross-platform build mechanics — requirements stay tool-agnostic. Root `cmake/` must prevent zkLLVM, thirdparty, and all other GeniusVentures downloads at configure time — none are needed, none may ever be fetched
- **Repo layout**: code changes may land inside the `qf4net/` and `StateProto/` sub-repos; commits must route to the owning repo

<!-- GSD:project-end -->

## Build Rules (non-negotiable)

Full prerequisites and commands live in `README.md` — these are the rules that break builds when ignored:

- **Configure only from `build/<Platform>/<BuildType>/`** pointing at `..` (the platform-level CMakeLists). Never run cmake from the repo root. Build types: `Debug`, `Release`, `RelWithDebInfo`.
- **A broken build directory is deleted, not reconfigured** — a failed configure can leave sticky INTERNAL cache entries (e.g. an empty SDK path on macOS) that poison every later run in that tree.
- **macOS requires full Xcode**, not just Command Line Tools: `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer && xcodebuild -license accept`.
- **thirdparty auto-downloads**: on a fresh machine the first configure resolves the super root (`PROJECT_SUPER_ROOT`, via `build/cmake/functions.cmake`) and fetches the matching GeniusVentures/thirdparty release into `PROJECT_SUPER_ROOT/thirdparty`. No manual thirdparty clone is needed; the first configure needs network access.
- **Flutter SDK is a standalone pinned clone**: the thirdparty release archive ships only compiled `build/` artifacts — no flutter gitlink. Clone flutter/flutter anywhere, checkout the pinned SHA (`git -C <super-root>/thirdparty ls-tree HEAD flutter`), and put its `bin` on PATH.
- **Use the real OpenAPI CLI**: `pnpm install -g @openapitools/openapi-generator-cli`. The unscoped npm `openapi-generator-cli` is an anti-squatting placeholder that exits 0 without generating anything (configure now fails loudly on it — install the scoped one).
- Dev stack: `scripts/run_dev.sh [app] [device]` builds, starts the backend server, and launches the Flutter app in the foreground.

## Architecture Constraints (always follow)

Adapted from the standing global constraints (owner-directed 2026-09-30, ported from SuperGenius `CLAUDE.md`), mapped to this codebase's structure.

- **Separation of concerns:** domain logic (`backend/src/<domain>/`) · contracts (`api-specs/`) · generic framework (`backend/scaffold/` submodule) · presentation (`frontend/apps/`) · wiring (CMake). Name the one concern of the file you edit.
- **Encapsulation:** public contracts only; read another module's stores, caches, and records through its functions.
- **Cohesion / coupling:** one rule change touches one module.
- **DRY:** grep before writing logic; one home per rule, threshold, format, or schema fact. Shared API schemas have exactly one home: `api-specs/common/components.json`.
- **KISS / YAGNI:** simplest working shape; free function over class; no speculative hooks, flags, or frameworks.
- **Single responsibility:** if you describe it with "and", split it. Names say intent; comments say why.
- **Depend on contracts:** domain code takes and returns plain values; it never reaches into the scaffold's internals or another domain's generated twin.
- **Composition over inheritance · open/closed only where change has happened twice · Demeter (no `a.b.c.d`) · fail fast (validate at edges, never swallow errors) · optimize for deletion · boring tech.**

The hard invariants (never violate):

1. **One owning module per domain** — each business domain's logic lives in one module (`backend/src/<domain>/` plus its `api-specs/<domain>_openapi.json`); everyone else calls it. The `backend/scaffold` submodule is the generic generator + framework only: derivative backend handlers and tests go in `backend/src/` and `backend/tests/`, never inside the scaffold. A function-level include to dodge a cycle means the logic is in the wrong place.
2. **Never duplicate logic** — second use of existing logic: (1) move it to a shared module, (2) switch the original caller, tests green, no behaviour change, (3) then build the new use. First grep for the expression (the arithmetic, the format string, the threshold) and list every copy. Same for schemas: one fact, one field, one home in `api-specs/common/components.json`.
3. **No business logic in adapters or presentation layers** — generated server stubs, serializers, and Flutter view builders only marshal and display typed values; they never compute pricing, validation, or catalog rules. Arithmetic or rules on business data there is a bug; move it to the owning domain module. Who sees a value is decided in the C++ domain module, not by a Dart `if`.

How to work:

- **Refactor first, then change:** a behaviour-preserving refactor with tests green, then the change. Never both in one unverifiable diff.
- **Gates, not promises.** A prompted "never" alone does not protect the source of truth; a rule that matters is enforced by ctest, CI, or the `/gsd-code-review` gate.

## C++ Engineering Constraints

These are design constraints, not a checklist.

The **GNUS C++ Coding Standards are authoritative** for C++ syntax, naming, layout, language use, class design, error handling, file layout, includes, platform abstraction, and tooling. Do not override them with a general design principle or a local preference.

When two design principles conflict, choose the option that creates the lowest future cost **in this repository** while preserving correctness, clarity, and the existing architecture.

### Core rule: refactor first, then change behavior

When existing structure prevents a clean change:

1. Make the smallest behavior-preserving refactor needed.
2. Run the relevant tests and verification.
3. Only then change behavior.

Do not mix a structural rewrite and a behavioral change into one diff when they can be separated.

A refactor must preserve observable behavior, including error results, ordering, rounding, limits, ownership, lifetime, serialization, protocol behavior, and thread-safety.

### Design principles

1. **Separation of concerns**
   Give each module one kind of work. Keep domain rules, persistence, networking, protocol handling, platform integration, serialization, UI/API adaptation, and infrastructure separate where practical.

2. **Encapsulation and information hiding**
   Expose the smallest complete public interface. Hide storage, caches, internal containers, implementation types, synchronization, and other details behind that interface.

3. **High cohesion, loose coupling**
   Code that changes for the same reason belongs together. Independent parts communicate through narrow, explicit contracts.

4. **DRY means one source of truth**
   Keep one authoritative representation of each rule, formula, threshold, constant, schema fact, encoding rule, or other piece of knowledge.
   Do not abstract code merely because two blocks look similar.

5. **KISS**
   Prefer the simplest design that fully solves the current problem. Avoid extra layers, indirection, factories, wrappers, templates, or abstractions unless they remove real duplication or isolate a real dependency.

6. **Single responsibility**
   A class, module, or function should have one clear reason to change. If its purpose requires unrelated responsibilities joined by "and", split it.

7. **Depend on contracts, not implementation details**
   Higher-level policy must not reach through another component's internals. Use the existing public interface or introduce the smallest suitable interface when a real boundary exists.

8. **YAGNI**
   Do not add speculative features, extension points, configuration flags, abstractions, or "future use" APIs without a current requirement.

9. **Composition over implementation inheritance**
   Prefer composition when combining behavior. Use inheritance where the relationship is genuinely "is-a" or where an abstract interface defines the required contract.

10. **Open/Closed, with evidence**
    Do not create extension frameworks in anticipation of change. Introduce an extension boundary when repeated real changes show that a stable boundary exists.

11. **Law of Demeter**
    Do not reach through chains of objects to manipulate distant internals. Use named intermediate values and the owning object's public contract.

12. **Fail early and explicitly**
    Validate input and invariants at boundaries. Return errors through the project's established error mechanism. Never silently swallow failures.

13. **Make invalid states hard to represent**
    Use types, scoped enums, constructors/factories, ownership types, and validation to prevent invalid combinations where doing so keeps the code simpler and clearer.

14. **Optimize for deletion**
    Prefer code that can later be removed without affecting unrelated components. Avoid hidden dependencies and unnecessary framework code.

### Hard invariants

#### 1. One owning module per domain rule

Every domain rule must have one clear owner.

Before adding a rule, find its existing owner. If the rule already exists elsewhere, extend that owner rather than adding another implementation beside it.

Creating a new module requires a clear reason why the existing owner cannot own the rule.

A local include, helper, callback, global, or dependency inversion used only to avoid an architectural cycle usually means the responsibility is in the wrong place. Fix the ownership rather than hiding the cycle.

#### 2. Never duplicate domain knowledge

Before writing new business or protocol logic, search the repository for the formula, constant, threshold, enum, validation rule, serialization rule, format string, state transition, retry/backoff rule, error mapping, or equivalent helper.

On the second real use of the same knowledge:

1. move the existing implementation to its proper owner;
2. switch existing callers to it;
3. verify behavior is unchanged;
4. then add the new caller.

Do not create a shared helper while leaving old copies behind.

#### 3. No domain logic in adapters or presentation layers

API handlers, generated server stubs, CLI code, Flutter/Dart view code, serializers, and other boundary code should translate data and delegate work.

They must not independently implement domain rules such as pricing, validation, classification, or ownership policy.

Compute domain results in the owning C++ module and pass the result outward.

#### 4. Ownership and lifetime must be explicit

Use RAII.

Prefer stack allocation.

Use `std::unique_ptr` for exclusive heap ownership and `std::shared_ptr` only when ownership is genuinely shared.

A raw pointer or reference should normally express non-owning access, not ownership.

Do not introduce raw `new` or `delete` in application code.

Do not expose handles to private mutable internals.

Make object lifetime and ownership clear from the interface.

#### 5. Prefer the smallest C++ abstraction that fits

For stateless operations that do not require private class data, prefer non-member, non-friend functions as required by the GNUS C++ standards.

Use a class when state, invariants, ownership, or encapsulation require one.

Use an abstract interface when callers need to depend on a contract rather than an implementation.

Do not create a class merely to hold unrelated helper functions.

Do not create an interface for a single implementation unless it represents a real architectural boundary, test seam, platform boundary, or dependency that callers must not own directly.

#### 6. Keep public contracts small and stable

Public headers are contracts.

Do not expose internal containers, synchronization primitives, storage layouts, implementation-only types, or third-party details without need.

Minimize header dependencies and forward-declare types where the GNUS standards allow it.

Changes to public headers deserve more scrutiny than equivalent `.cpp` changes because they increase coupling and build impact.

#### 7. Errors are part of the contract

Return errors through the project's established error mechanism; never silently swallow failures.

Do not convert errors into success, empty values, logs, or ignored return values unless the contract explicitly requires that behavior.

Use assertions for programmer errors and invariants, not for expected runtime failures.

Destructors must never throw.

#### 8. Preserve portability

Keep platform-specific behavior behind the project's platform abstraction.

Do not add OS-specific `#ifdef` branches to normal source files.

Use `Platform.hpp` (`os/{OSX,Linux,Windows,iOS,Android}/`), platform-specific implementations, and CMake source/include selection as required by the GNUS standards.

### C++ implementation rules

For every new or modified C++ file:

- Target **C++17 only**. Do not introduce C++20 or later features.
- Follow the repository `.clang-format`; do not hand-format against it.
- Use the GNUS naming conventions for new code.
- Use Allman braces and always brace control statements.
- Initialize variables at declaration.
- Use `nullptr` for null pointers.
- Use explicit C++ casts where conversion is required.
- Preserve `const` correctness.
- Use `enum class` instead of unscoped enums.
- Do not use `goto`.
- Do not compare floating-point values directly for equality.
- Prefer `constexpr` or `inline constexpr` to value macros.
- Use `.hpp` for C++ headers and `.cpp` for C++ sources.
- Keep public functions and interfaces documented in the header.
- Give every source/header the required Doxygen-compatible file header.
- Prefer standard algorithms and range-based loops when they make the code clearer.
- Keep functions focused; roughly 100 lines is the upper guideline, not a target.
- Include only what a header directly needs.
- Use project-root-relative paths for internal includes.
- Use angle brackets for standard and third-party headers.
- Keep class member ordering consistent with the GNUS standard.

Do not invent a competing local C++ style.

### Change discipline

Before implementing a non-trivial change:

1. Find the domain owner.
2. Search for existing implementations of the same rule or knowledge.
3. Identify the public contract that should own the behavior.
4. Refactor existing code first if the new behavior would otherwise create duplication or cross-domain coupling.
5. Keep that refactor behavior-preserving.
6. Implement the behavioral change.
7. Add or update tests at the owning module's boundary.

Do not use function-level includes, globals, singletons, callbacks, friend access, inheritance, templates, macros, or new abstraction layers merely to route around a bad dependency. Fix the dependency when practical.

### Verification is a gate, not a promise

A rule that matters should be enforced by tests, the compiler, `clang-format`, CMake, CI, or another automated check whenever practical.

Before declaring C++ work complete:

1. format changed C++ files with the repository `clang-format`;
2. build the affected targets without errors or warnings;
3. run the relevant tests;
4. confirm that a refactor-only change did not alter behavior.

Never claim a check passed unless it was actually run.

If a required check cannot be run, state exactly which check was not run and why.

## Technology Stack

| Technology | Purpose |
|------------|---------|
| C++17 | Native backend domain plugins — the ceiling; no C++20 features. |
| CMake ≥3.24 + Ninja | Build system via the `build` (cmaketemplate) submodule; configure from `build/<Platform>/<BuildType>/`. |
| OpenAPI Generator (`@openapitools/openapi-generator-cli`, `cpp-pistache-server`) | `api-specs/*.json` → generated C++ server twins per domain + shared common models. |
| Boost.Beast | HTTP server, plugin loading, CORS, graceful shutdown. |
| RocksDB | Storage engine — CRUD, prefix scan, batch writes. |
| Flutter / Dart 3 | `frontend/apps/{admin,storefront,touch-pos-system}` — web + mobile from one codebase. |
| Python 3 + Jinja2 | Codegen fixups; CMake auto-creates the venv at `frontend/scaffold/.venv`. |
| GeniusVentures/thirdparty releases | All prebuilt dependencies (spdlog, GTest, Boost, …) — auto-downloaded at configure time. |

## What NOT to Use

| Avoid | Why | Use Instead |
|-------|-----|-------------|
| The unscoped npm `openapi-generator-cli` | Anti-squatting placeholder; exits 0 without generating. | `pnpm install -g @openapitools/openapi-generator-cli`. |
| Hand edits to generated code (`backend/generated/`, `*/generated/`) | Regeneration overwrites them; the spec is the contract. | Change the OpenAPI spec and regenerate. |
| System-installed libraries | Cross-platform breakage; the thirdparty release is the sanctioned source. | The auto-downloaded `PROJECT_SUPER_ROOT/thirdparty` build. |
| C++20 features (concepts, ranges, coroutines, modules) | Project constraint: C++17 only. | C++17 `std::variant`, `std::optional`, `std::filesystem`, structured bindings. |
| OS preprocessor guards (`#ifdef __APPLE__` etc.) in `.cpp`/`.hpp` | Breaks cross-compilation, scatters platform knowledge. | `os/{OSX,Linux,Windows,iOS,Android}/Platform.hpp` with CMake-resolved include paths. |
| `std::this_thread::sleep_for` in tests | Non-deterministic. | Wait-condition templates (`condition_variable` / polling). |
| `void*` for dependency injection | Untyped, unsafe. | Typed `IServiceLocator&` + `GetService<T>(Fnv1a("..."))`. |
| Raw `printf`/`fprintf`/`cout`/`cerr` | No diagnostics via stdio. | `spdlog::debug/warn/error`. |
| Product domains inside `backend/scaffold/` | The scaffold submodule is the generic framework; product code in it forks the framework. | `backend/src/<domain>/` + `backend/tests/`. |
| Magic numbers | Unmaintainable. | `constexpr` named constants in `kCamelCase`. |

<!-- GSD:conventions-start source:CONVENTIONS.md -->

## Conventions

Conventions not yet established. Will populate as patterns emerge during development.
<!-- GSD:conventions-end -->

<!-- GSD:architecture-start source:ARCHITECTURE.md -->

## Architecture

Architecture not yet mapped. Follow existing patterns found in the codebase.
<!-- GSD:architecture-end -->

<!-- GSD:skills-start source:skills/ -->

## Project Skills

| Skill | Description | Path |
|-------|-------------|------|
| spike-findings-gqhsm | Implementation blueprint from spike experiments. Requirements, proven patterns, and verified knowledge for building GQHSM (Uno + SkiaSharp pivot). Auto-loaded during implementation work. | `.claude/skills/spike-findings-gqhsm/SKILL.md` |
<!-- GSD:skills-end -->

<!-- GSD:workflow-start source:GSD defaults -->

## GSD Workflow Enforcement

Before using Edit, Write, or other file-changing tools, start work through a GSD command so planning artifacts and execution context stay in sync.

Use these entry points:

- `/gsd:quick` for small fixes, doc updates, and ad-hoc tasks
- `/gsd:debug` for investigation and bug fixing
- `/gsd:execute-phase` for planned phase work

Do not make direct repo edits outside a GSD workflow unless the user explicitly asks to bypass it.
<!-- GSD:workflow-end -->

<!-- GSD:profile-start -->

## Developer Profile

> Profile not yet configured. Run `/gsd-profile-user` to generate your developer profile.
> This section is managed by `generate-claude-profile` -- do not edit manually.
<!-- GSD:profile-end -->

## Build-System Pre-PR Checklist

Run `/gsd-code-review` with this checklist before any PR that touches builds (CMakeLists, *.cmake, build scripts, codegen wiring). These are the cross-platform / cross-tree failure modes that pass on the dev machine and only surface in external review:

- **Artifact routing:** a SHARED-library target needs BOTH `RUNTIME_OUTPUT_DIRECTORY` (Windows DLL) and `LIBRARY_OUTPUT_DIRECTORY` (macOS dylib / Linux .so), PLUS per-config `<PROP>_<CONFIG>` entries — multi-config generators (Xcode, Ninja Multi-Config, MSVC) append `$<CONFIG>` to the plain directories, landing artifacts in `plugins/Debug/`-style subdirs that loaders never scan.
- **Interpreter discovery:** NEVER `find_program(<var> python3)` — native Windows exposes `python.exe` / `py.exe`, and the lookup fails there even when Python is installed. Use `find_package(Python3 COMPONENTS Interpreter REQUIRED)` and alias to `Python3_EXECUTABLE`.
- **No POSIX shell in build commands:** `sh -c` breaks native Windows. Drive multi-command logic with `${CMAKE_COMMAND} -DPYTHON=... -P driver.cmake` script mode.
- **Absent submodules:** a non-recursive clone must still configure. Gate every `REQUIRED` lookup and `add_subdirectory` on an existence check — nothing tool-`REQUIRED` may run before the submodule guard.
- **Default-off opt-ins:** wiring behind an `option(... OFF)` must execute nothing in a default build — audit `ALL` custom targets chained on generation / dependency resolution.
- **Standalone subdir configures:** any `add_subdirectory`-able directory may be configured alone. `if(TARGET ...)`-guard every cross-directory link dependency; unguarded bare names degrade to `-l` linker flags.
- **Generated sources:** a target compiling generated files registers only when its producer wiring exists (flag or `TARGET` check); otherwise skip with a `message(STATUS ...)` — never fail configure on a file only another wiring produces.
- **Spec-driven regeneration:** generated code must regenerate when its spec changes (`CMAKE_CONFIGURE_DEPENDS` on the spec + newer-than stamp), including fresh trees (configure-time pre-generation before the globs).

## Sources

- `README.md` — prerequisites, build steps, run instructions (authoritative for commands).
- `.planning/PROJECT.md` — project definition and requirements (GSD source of truth).
- `docs/PROJECT_TECHNICAL_DESIGN_SPEC.md`, `docs/PAYMENTS_CLOUDFLARE_DESIGN.md` — design decisions.
- GeniusVentures/thirdparty releases — prebuilt dependency archives (auto-downloaded at configure time).

- **Spike findings for GQHSM** (implementation patterns, constraints, gotchas) → `Skill("spike-findings-gqhsm")`

## CI Policy: No Blind Reruns (MANDATORY)

**CI runners are limited, costly resources. Never waste runner time on builds that have no verified reason to succeed.**

This policy applies to all GitHub Actions workflows, including self-hosted Windows (`sh-win11`), Azure ARM, and other runners.

### 1. Never rerun CI to diagnose a failure

- **NEVER** use `gh run rerun --failed`, `gh run rerun --all`, or GitHub's "Re-run all jobs" as a diagnostic tool.
- **NEVER** rerun a failed build just to see whether it passes this time.
- **NEVER** assume a merged fix will appear in a rerun of an existing workflow.
- **NEVER** trigger expensive builds before checking the failure and the source being built.
- Do not run multiple CI attempts while guessing at fixes.

### 2. Diagnose failures before taking action

When a CI job fails:

1. Retrieve the failed job's logs using `gh run view <run-id> --log-failed`.
2. Identify the exact compiler error, test failure, missing dependency, or infrastructure problem.
3. Locate the relevant code and determine the cause.
4. Identify the specific fix and its commit SHA.
5. Verify that the fix addresses the observed failure.
6. Confirm that the fix exists in the **exact commit or merge ref** that the next build will check out.

Use local builds, targeted tests, static analysis, or code inspection whenever practical. Prefer these over consuming remote runner time.

### 3. Verify the actual build ref

**GitHub Actions reruns use the original run's commit and ref.**

For `pull_request` workflows:

- GitHub commonly builds a synthetic merge commit combining the PR branch and its base branch.
- A rerun uses the original workflow's SHA and ref, not a newly updated merge.
- Merging a fix into the base branch does not make that fix available to an earlier run's rerun.
- When the original merge ref lacks a fix, update the PR branch and push it to trigger a fresh workflow run.

Before rerunning, inspect the workflow's checkout behavior and determine the actual commit it will build. Do not rely solely on the current state of the base branch or the PR.

Where commit ancestry applies, verify inclusion with:

`git merge-base --is-ancestor <fix-sha> <build-sha>`

An exit code of `0` confirms that the fix commit is an ancestor of the build commit. If the fix was cherry-picked or applied differently, inspect the actual source contents instead.

**If the fix cannot be confirmed in the build ref, STOP. Do not rerun.**

### 4. Use the smallest possible CI workload

Once the fix and build ref have been verified:

- Prefer local validation before invoking CI.
- Run only the affected tests or jobs when possible.
- For source-code fixes, trigger a fresh run containing the fix rather than rerunning an obsolete workflow.
- For confirmed transient infrastructure failures, retry only the affected job, and only when evidence supports a retry.
- Avoid restarting successful jobs or unrelated matrix entries.
- Do not launch overlapping builds for the same change without a clear reason.

A transient failure is not permission to retry blindly. If its cause remains unknown, ask before spending more runner time.

### 5. Report evidence before triggering a build

Before starting another CI attempt, establish:

- **Failure:** The specific error from the failed job.
- **Cause:** Why the previous attempt failed.
- **Fix:** What changed and which commit contains it.
- **Build ref:** The commit or merge SHA the next workflow will use.
- **Verification:** Evidence that the fix is present in that ref.
- **Scope:** The minimum jobs required to validate the change.

If any critical detail is missing, investigate further rather than starting a build.

### 6. Resource conservation is a priority

Self-hosted CI runners consume real hardware, compute time, electricity, and developer capacity. A failed build may waste 4–13 minutes or more per job.

Treat runner time as a limited resource:

- Minimize redundant compilation.
- Avoid duplicate or speculative workflows.
- Reuse valid test results where appropriate.
- Prefer targeted tests over full matrix builds during development.
- Cancel obsolete runs when safe and appropriate.
- Never use remote CI as a substitute for basic local troubleshooting.

### Absolute rule

**NO VERIFIED FIX IN THE BUILD REF = NO CI RERUN.**

For a proven infrastructure failure, a single targeted retry may be justified. Otherwise, diagnose locally, correct the source, verify the exact build ref, and only then trigger the smallest necessary CI workload.

When uncertain, stop and report the findings instead of consuming runner resources.

<!-- GSD:stack-start source:research/STACK.md -->

## Technology Stack

## Recommended Stack (at a glance)

| Layer | Choice | Version | Confidence | Why |
|-------|--------|---------|------------|-----|
| Compile target | .NET Framework **4.8** (bump all in-scope projects from v3.5/v4.0) | 4.8 | HIGH | One TFM; Mono ships a 4.8 reference-assembly profile; VS 2022/2026 and the Windows CI runner cannot target 4.0–4.5.1 and have no 3.5 targeting pack |
| Windows build engine | MSBuild from VS Build Tools (or VS) | MSBuild 17.14 (VS 2022) / 18.x (VS 2026) | HIGH | Native net48 compiler, 4.8 targeting pack, no Mono needed to *build* on Windows |
| macOS/Linux build engine | **Mono 6.12 official packages + msbuild 16.10.1** | Mono 6.12.0.206 (macOS MDK), 6.12.0.200 + msbuild 16.10.1 (Linux apt) | HIGH | 6.14 has no official binaries and Homebrew/distro Mono builds ship **no msbuild**; 6.12 is the last packaged msbuild and supports net48 |
| macOS runtime (users) | Framework Mono via Homebrew + libgdiplus + XQuartz | Mono 6.14.1, libgdiplus 6.2, XQuartz 2.8.6 | HIGH | 6.14.0 was the first release with a native macOS arm64 slice; Apple Silicon must not rely on the x86_64 6.12 MDK |
| Linux runtime (users) | Mono 6.12 (official repo) or 6.14.1 (Ubuntu 26.04+/Fedora 44+) + libgdiplus + X11 libs | as above | HIGH | Distro Mono on Ubuntu 24.04 is 6.8 and has no msbuild, but runs net48 apps fine |
| JSON | **Newtonsoft.Json** (vendored `net45` DLL) | 13.0.4 | HIGH | Only practical net48 library with built-in XML⇄JSON node conversion; net35/net40/net45 support; MIT |
| JSON conversion | `XmlNodeConverter` (`SerializeXmlNode` / `DeserializeXmlNode`) over `XmlDocument` | — | MEDIUM-HIGH | Mirrors the XML DOM 1:1 with minimal new code; must be gated by semantic round-trip tests |
| Build wrapper | CMake + Ninja through `build/` (cmaketemplate); all C# wiring in root `cmake/` | CMake 4.5.x, Ninja 1.13.2 | MEDIUM | House pattern; no native targets, only custom commands driving msbuild |
| Packaging | CPack `TGZ` (Unix) / `ZIP` (Windows) | CMake/CPack 4.5.x | MEDIUM | Cross-platform, preserves Unix exec bits, avoids MSYS `tar` drive-letter issues |
| CI | GitHub Actions matrix + tag-driven release job | checkout v7, upload-artifact v7, download-artifact v8 | HIGH | Mirrors the genius-ai-boss workflow shape |

## 1. Target Framework: bump everything in scope to `v4.8`

### Decision

- `qf4net/qf4Net.csproj` — currently `v3.5`
- `qf4net/SampleLighter/SampleLighter.csproj` — currently `v3.5`
- `qf4net/TestXMLLoader/TestXMLLoader.csproj` — currently `v3.5`
- All six projects in `StateProto/MurphyPA/Modelling/H2D/src/H2D.sln` — currently `v4.0`

### Why (evidence, not preference)

- **Windows CI cannot build the current targets.** The `windows-2022` runner image has .NET Framework 4.5.2, 4.6/4.6.2, 4.7/4.7.1/4.7.2, 4.8, 4.8.1 targeting packs — **no 3.5 pack**. VS 2022+ also no longer supports targeting .NET Framework 4.0–4.5.1, so even the current `v4.0` projects need a bump. HIGH confidence (runner image README + Microsoft Q&A).
- **Mono's supported API level is the 4.x profile.** Mono officially implements "everything in .NET 4.7" except WPF/WWF, and ships **.NET Framework 4.8 reference assemblies** (verified in the 6.12 macOS package: `lib/mono/4.8-api/` with 242 assemblies including `System.Design.dll`, `System.Configuration.dll`, `System.Windows.Forms.dll`, `System.Drawing.dll`). HIGH confidence (package BOM + Mono compatibility page).
- **Mixed TFMs in one dependency chain.** StateProto (v4.0) references qf4Net.dll (v3.5) by file path; the H2D projects also compile against `System.Windows.Forms` and `System.Design` from different profile generations. One TFM removes a class of reference/identity problems.
- **API surface used is old and basic.** No `Span`, no async/TLS 4.8-only APIs; compiling against `4.8-api` while running on Mono is low-risk. HIGH confidence.

### Migration steps (small, surgical)

### What not to change

- Do not add `Directory.Build.props` to centralize the TFM: these are ToolsVersion 4.0 projects and do not all import `Microsoft.Common.props`. Per-project edits are more predictable.
- Do not retarget to `v4.7.2` "for Mono". 4.8 is the last framework, is in-box on Windows 10 1903+/11, and Mono's reference profile is 4.8. There is no Mono benefit to 4.7.2.

## 2. Build Toolchains by OS

| OS | Build engine | Version | Install route | Confidence |
|----|--------------|---------|---------------|------------|
| Windows | MSBuild (VS Build Tools) | 17.14 (VS 2022) or 18.x (VS 2026) + .NET Framework 4.8 targeting pack | VS Installer / `vs_buildtools.exe` | HIGH |
| macOS | Mono 6.12 MDK `msbuild` (x86_64) | Mono 6.12.0.206, msbuild 16.10.1 | Official 370 MB `.pkg`; Rosetta 2 on Apple Silicon | HIGH |
| Linux | Mono 6.12 + `msbuild` package | Mono 6.12.0.200, msbuild 16.10.1 | Official Mono apt repo (`stable-focal`) | HIGH |

### 2.1 Windows — MSBuild, not Mono

- Build with the in-box framework toolchain. This is the cleanest lane: no Mono, no X11, no Rosetta.
- Discover MSBuild with `vswhere` rather than assuming it is on `PATH`:
- The hosted `windows-2022` image already has VS 2022 Enterprise 17.14, `Microsoft.Component.MSBuild`, and the 4.8 targeting pack. The `windows-2025` image carries newer VS tooling. HIGH confidence.
- If a native compiler is needed only because cmaketemplate's platform CMakeLists declares `project(... LANGUAGES C CXX)`, either use the Visual Studio generator (CMake discovers MSVC itself) or add `ilammy/msvc-dev-cmd` before a Ninja configure. Do **not** patch the shared `build/` submodule.

### 2.2 macOS — the split-toolchain problem

- Building on an Apple Silicon dev machine or arm64 CI runner therefore requires Rosetta 2.
- If Rosetta disappears (macOS 28), the escape hatches are: (a) build `mono/msbuild` from source with the .NET SDK (archived repo, high maintenance, not recommended), or (b) copy the managed msbuild tree from the 6.12 package and run it under 6.14 `mono` (plausible because MSBuild is IL, but unverified/unsupported). Flag for a future milestone, not for this one.

### 2.3 Linux — distro Mono is not enough

- Ubuntu 24.04's `mono-complete`/`mono-devel` is **6.8.0.105** and depends on `mono-xbuild`, **not** `msbuild`; there is no `msbuild` package in noble. HIGH confidence (packages.ubuntu.com dependency and file lists).
- The official Mono apt repo provides both:
- Ubuntu 26.04 ships Mono **6.14.1** in universe, and Fedora 44+/EPEL 10 ship 6.14.1 — but the Debian/Ubuntu packaging split still omits msbuild (Debian bug #1033828). Treat distro 6.14 as a **runtime**, not a build toolchain, until verified per release.
- Use `stable-focal` repository metadata on noble (the upstream repo has no `stable-noble`); this is the commonly used workaround and is reported working. MEDIUM confidence.
- Do not build with `mcs` directly. The solutions contain 23 `.resx` files, all with binary resources (icons/bitmaps), and per-project resource/manifest semantics; reimplementing csproj semantics in CMake is a maintenance trap.

## 3. Runtime Requirements (what users install)

### Windows

### macOS (including Apple Silicon)

### Linux

# runtime

- `libgdiplus` is mandatory. Without it: `TypeInitializationException: System.Drawing.GDIPlus ... DllNotFoundException: libgdiplus`.
- X11 client libraries are needed for the WinForms GUI; a headless runner has no `DISPLAY`, so GUI launch is not a CI test.
- Font substitution: the editor hardcodes `Microsoft Sans Serif`. Mono falls back to installed fonts, so metrics/layout will differ from Windows. Install `fonts-liberation` and do visual QA manually; shipping Microsoft fonts is a licensing problem.

## 4. JSON Stack

### Library: Newtonsoft.Json 13.0.4 (vendored, not NuGet-restored)

| Criterion | Newtonsoft.Json | System.Text.Json |
|-----------|-----------------|------------------|
| net48 support | `net45` assembly | `net462` assembly |
| Project's TFM | 4.8 | 4.8 |
| XML⇄JSON conversion | Built-in `XmlNodeConverter` | None |
| Dependency footprint on net462+ | None | 8 packages (`System.Memory`, `System.ValueTuple`, …) |
| Mono track record | Long-standing, used by Mono-era apps | Less exercised on Mono |
| License | MIT | MIT |

### Integration with the house rules

- Put `Newtonsoft.Json.dll` + `LICENSE.md` under the **qf4net** repo (e.g. `qf4net/thirdparty/Newtonsoft.Json/13.0.4/lib/net45/`). The JSON code lives in the qf4Net library (`GQHSM/` folder next to `GHQSMXMLReader.cs`), so the dependency belongs to that repo, not the root repo or StateProto.
- Reference it by `HintPath` with `<Private>true</Private>` (the default), so `Newtonsoft.Json.dll` is copied to every output directory and into the release package.
- Do not add a `packages.config`/NuGet restore step. It adds `nuget.exe`/`msbuild -restore` requirements across two vendor toolchains and network access to CI for a single 700 KB DLL.
- Mono/libgdiplus/XQuartz are the **platform runtime**, not linked libraries; installing them system-wide does not violate the thirdparty rule (vendoring a Mono runtime is impractical and not the rule's intent).
- If a future feature needs a second NuGet dependency, revisit the vendoring choice then (YAGNI).

### Conversion approach

| XmlNodeConverter behavior | Effect |
|---------------------------|--------|
| Attributes become `@name` properties | Fine; `DeserializeXmlNode` restores them |
| Text mixed with attributes/elements becomes `#text` | Fine |
| Repeated sibling elements become JSON arrays; single elements do not | Round-trips, but hand-authored JSON must use `json:Array="true"` to force one-element arrays |
| Comments, processing instructions, DOCTYPE | Dropped |
| CDATA becomes escaped text | Semantically equal, not byte-equal |
| Whitespace/indentation | Lost unless preserved by the reader; semantic comparison only |
| Empty elements / null | Can collapse `<x/>` and `<x></x>`; verify against the GQHSM schema |

## 5. CMake Wrapping (cmaketemplate pattern)

### Layout

### Tool discovery (`cmake/DotnetToolchain.cmake`)

### Targets (`cmake/DotnetTargets.cmake`)

# $<CONFIG> is "Debug"/"Release"; both solutions use "Any CPU".

- **Do not rely on CMake dependency scanning of C# sources.** MSBuild is already incremental; make the CMake custom targets always-run and let MSBuild decide. This is simpler and correct; `file(GLOB CONFIGURE_DEPENDS)` is the alternative but adds churn.
- **Build order is mandatory.** The H2D projects resolve qf4Net.dll from `qf4net/bin/<Config>/qf4Net.dll` via `HintPath`, so `qf4Net.sln` must complete first.
- `StateProto` outputs to `StateProto/bin/<Config>` and all H2D libraries output to the same shared directory. `SampleLighter`/`TestXMLLoader` output under `qf4net/<Project>/bin/<Config>` with their own copy of `qf4Net.dll`.
- Windows generator choice: use the Visual Studio generator (the template README's Windows flow) to let CMake find MSVC and MSBuild without `vcvars`; use Ninja on Unix. If you want Ninja on Windows, add `ilammy/msvc-dev-cmd` first. Either way, invoke msbuild explicitly as above so behavior is identical across generators.
- The template declares `project(... LANGUAGES C CXX)`. GQHSM has no native sources, but every target runner has a C/C++ toolchain. Accept that (it keeps the submodule untouched) rather than patching the shared template. If the native compiler requirement becomes a friction point, raise it as a template change, not a GQHSM-only fork.

### Tests (ctest)

- `TestXMLLoader` is **not** a ctest candidate: its `Run()` is `while (true)` (interactive simulation). Do not wire it into ctest with a timeout as a fake pass.
- Add one small net48 console harness (no external test framework) that, for each sample XML, does XML→JSON→XML→model and compares canonical dumps; exit code 0/1. Run it through ctest:
- If the test corpus grows, NUnit 3.14 + `nunit3-console` is the mature Mono-compatible runner; it adds a second vendored dependency, so defer until justified.
- No `Thread.Sleep` in tests; use deterministic model comparisons. GUI launch is a manual/self-hosted smoke test, not a hosted-CI test.

### Packaging (`cmake/Package.cmake`)

- Stage into `${CMAKE_BINARY_DIR}/gqhsm` with `cmake -E make_directory` + `copy_if_different`/`copy_directory`.
- `install(DIRECTORY "${GQHSM_STAGE}/" DESTINATION ".")`, then CPack:
- Unix uses `TGZ` so executable bits on launcher scripts survive; Windows uses `ZIP`. This avoids the genius-ai-boss `ditto`/`tar --force-local` special cases (those exist for `.app` symlinks and MSYS drive letters; a plain directory needs neither).
- Launcher scripts (`run-stateproto.sh`, `run-samplelighter.sh`, `run-testxmlloader.sh`) should `cd "$(dirname "$0")"` then `exec mono <exe> "$@"`, because `SampleLighter` and `TestXMLLoader` resolve XML relative to the current directory.
- `StateProto.exe.config` has `<probing privatePath="lib\common;...">`. The flat package layout makes this irrelevant (app base wins), and backslashes are not path separators on Unix. Do not build the `lib/` layout.

## 6. GitHub Release Artifact Set

- `gqhsm-<version>-windows-anycpu.zip`
- `gqhsm-<version>-linux-anycpu.tar.gz`
- `gqhsm-<version>-osx-anycpu.tar.gz`
- optional `gqhsm-<version>-symbols.zip` (PDBs)
- The editor's runtime closure is the five H2D DLLs + `qf4Net.dll` + `StateProto.exe.config`; `LoggingUtil.dll` is **not** in the closure (the project is not in `H2D.sln`).
- `MurphyPA.H2D.QF4NetExtensions.csproj` sets `<AssemblyName>MurphaPA.H2D.QF4NetExtensions</AssemblyName>` (missing "y"). Package the actual filename.
- `ZombieAI.xml` and `XMLStateMachines/*.xml` are `<Content CopyToOutputDirectory="PreserveNewest">`, so they are already in the build outputs; copy them from there, not from source.
- `Newtonsoft.Json.dll` is a new fourth runtime DLL. A consumer of the standalone `qf4Net.dll` library also needs it.
- `README-RUN.txt` must state the runtime prerequisites per OS (Windows 4.8; macOS `mono` + `mono-libgdiplus` + XQuartz; Linux `mono-complete` + `libgdiplus` + X11 libs).

## 7. CI Workflow Shape (`.github/workflows/cmake.yml`)

| Lane | Runner | Toolchain install | Configure |
|------|--------|-------------------|-----------|
| Windows | `windows-2022` (or repo var → self-hosted) | none beyond the image (VS 2022 + net48 pack) | VS generator, `--config Release` |
| Linux | `ubuntu-24.04` (or self-hosted) | official Mono repo: `mono-complete msbuild libgdiplus libx11-6 libxext6 libxrender1 libfontconfig1` | Ninja, `-DCMAKE_BUILD_TYPE=Release` |
| OSX | `macos-15` arm64 (or self-hosted) | `softwareupdate --install-rosetta --agree-to-license`; install Mono 6.12 MDK (x86_64); `brew install cmake ninja` | Ninja, `-DCMAKE_BUILD_TYPE=Release` |

- Checkout with `submodules: recursive`.
- Self-hosted with hosted fallback: simplest robust form is a `resolve-runners` job or per-lane repository variables with hosted defaults, e.g. `runs-on: ${{ vars.GQHSM_RUNNER_OSX || 'macos-15' }}`. Do not copy the reference's hardcoded self-hosted labels; this repo may not have those runners.
- Build: `cmake --build <dir> --config Release` (VS) or `cmake --build <dir>` (Ninja). Test: `ctest --test-dir <dir> -C Release --output-on-failure --no-tests=error`.
- Package: `cmake --build <dir> --target package`; upload with `actions/upload-artifact@v7`.
- Release job: `on.push.tags: ['v*']`, `permissions: contents: write`, `actions/download-artifact@v8` with `merge-multiple: true`, then `gh release create "$GITHUB_REF_NAME" dist/* --generate-notes` (or `softprops/action-gh-release@v3`).
- Pin action majors by SHA as the reference does; current majors are checkout v7, upload-artifact v7, download-artifact v8.
- Do not attempt a GUI smoke test on hosted runners: Linux has no `DISPLAY`; macOS has no reliable XQuartz session. Put GUI launch in a self-hosted/manual job or the phase's human verification.
- Linux CI caveat: the official Mono repo has no `stable-noble`; use `stable-focal` metadata as documented by the runner-images workaround, and expect Debian 13+ SHA1-key warnings (pin the signing key / use `signed-by`).

## 8. Codebase-Specific Prerequisites (do these before the first CI run)

| Problem | Where | Fix |
|---------|-------|-----|
| Solution references `qf4net.csproj`, file is `qf4Net.csproj` | `qf4net/qf4Net.sln:4` | Correct the case in the `.sln` (Linux is case-sensitive) |
| `HintPath` points at `..\qf4Net\bin\...`, directory is `qf4net` | 4 H2D csproj files | Change to `..\qf4net\bin\$(Configuration)\qf4Net.dll` |
| `$(ConfigurationName)` is a VS-only macro | Same 4 `HintPath`s | Replace with `$(Configuration)` (or pass `/p:ConfigurationName=$Configuration`) |
| Mixed v3.5/v4.0 targets | 9 csproj files | Bump to v4.8 (§1) |
| No 3.5/4.0 targeting packs on Windows CI | n/a | Resolved by the v4.8 bump |
| Binary `.resx` resources (23 files) | WinForms projects | Use Mono `msbuild` (GenerateResource works); do not use `dotnet msbuild` |
| Wildcard assembly versions + deterministic build | `AssemblyInfo.cs` files (`1.0.*`) | `/p:Deterministic=false` or pin versions |
| `System.configuration` reference casing | `MurphyPA.H2D.TestApp.csproj` | Normalize to `System.Configuration` if Linux resolution warns |
| TestXMLLoader never exits | `qf4net/TestXMLLoader/Main.cs` (`while (true)`) | Do not use as a ctest; add a round-trip harness |
| User-settings persistence may not work on Mono | `Properties.Settings.Default.Save()` in TestApp/StateProto | Low-risk for load; validate save on macOS/Linux, fall back to a plain config file if it throws |
| `qf4Net` API use of 4.8-only members | none found (old codebase) | Low risk; if MissingMethodException appears, back off individual APIs |

## 9. Installation (developer machines and CI)

# ---- Windows (Build Tools; PowerShell/cmd) ----

# ---- macOS: build toolchain (Apple Silicon needs Rosetta) ----

# verify: /Library/Frameworks/Mono.framework/Versions/Current/bin/msbuild -version

# ---- macOS: runtime for users / manual QA ----

# ---- Linux: build + runtime ----

# ---- Dependency (once, vendored) ----

# Unix (Ninja)

# macOS: same from build/OSX/Release

# Windows (VS generator)

## 10. Alternatives Considered

| Recommended | Alternative | When the alternative is better |
|-------------|-------------|-------------------------------|
| net48 | Stay on v3.5/v4.0 | Never for this project: no Windows CI targeting packs, no VS 2022+ support, more Mono profile risk |
| Newtonsoft.Json + XmlNodeConverter | Hand-written DTO/JSON contract | If byte-level fidelity or a stable public JSON schema becomes a requirement and the DOM mirror proves too lossy |
| Newtonsoft.Json | System.Text.Json 11.x (`net462` build) | Only if you also drop XML conversion and accept 8 extra assemblies; not justified here |
| Mono 6.12 msbuild for build + Mono 6.14.1 for macOS runtime | Build Mono/msbuild from source | Only if Rosetta is unavailable or a 6.14-native build toolchain becomes mandatory |
| Official Mono apt repo on Linux | Ubuntu 24.04 distro Mono (6.8, xbuild only) | Runtime only; never as the build toolchain |
| CPack TGZ/ZIP | Manual `tar`/`ditto` in CI (genius-ai-boss style) | If you need `.app` symlink handling (not applicable) or a highly customized install tree |
| Console round-trip harness + ctest | NUnit 3.14 + `nunit3-console` | When unit tests multiply beyond the round-trip gate |
| Vendored `Newtonsoft.Json.dll` | `packages.config` + NuGet restore | When dependency count grows enough that manual vendoring is error-prone |
| Flat single-directory package | `lib/` subdirectory layout matching StateProto's `privatePath` | Not needed; flat layout wins app-base probing and avoids Unix backslash issues |

## 11. What NOT to Use

| Avoid | Why | Use Instead |
|-------|-----|-------------|
| Modern .NET 8/10/11 WinForms | Windows-only UI; explicitly out of scope | net48 + Mono |
| `dotnet build` / `dotnet msbuild` for these old-style WinForms csproj | Unsupported for non-SDK projects; GenerateResource with binary `.resx` is unreliable on non-Windows MSBuild Core | Mono `msbuild` 16.10 / VS MSBuild |
| Converting to SDK-style csproj this milestone | Mono's msbuild does not reliably build SDK-style projects; large unverifiable diff | Keep old-style csproj, change TFM only |
| `xbuild` | Deprecated; no net48 support | `msbuild` |
| Homebrew `mono` as the **build** toolchain | Formula ships `xbuild` but no `msbuild` | Official Mono 6.12 MDK (macOS) / official Mono repo (Linux) |
| Ubuntu 24.04 distro `mono-devel` as the build toolchain | No `msbuild` package; only xbuild | Official Mono repo `mono-complete` + `msbuild` |
| Mono 6.12 on Apple Silicon as the **runtime** | x86_64-only package; Rosetta, and Rosetta has an announced end date | Homebrew Mono 6.14.1 (arm64) for runtime |
| `mkbundle` / native single-file bundling | Fragile with WinForms/libgdiplus and platform natives; large artifacts | Ship IL + `mono` launcher scripts |
| `.app` bundle for the editor | WinForms under X11 has no native Cocoa UI to bundle; Gatekeeper complexity | Plain directory + `.sh` launchers |
| `packages.config` + `nuget.exe restore` for one DLL | Adds a second package manager to both vendor toolchains and network to CI | Vendored `Newtonsoft.Json.dll` |
| `System.Text.Json` for XML⇄JSON | No XML node conversion; 8-package net462 dependency chain | Newtonsoft.Json `XmlNodeConverter` |
| Byte-for-byte XML round-trip assertions | XmlNodeConverter drops comments/PIs/formatting and normalizes CDATA | Semantic model-dump comparison |
| Running GUI apps in hosted CI | No `DISPLAY` on Linux; no reliable XQuartz session on macOS | Console tests in CI; GUI smoke on self-hosted/manual |
| Ignoring path case | Linux is case-sensitive; the sln and HintPaths currently fail there | Fix case in sln/csproj (§8) |

## 12. Stack Patterns by Variant

- Preinstall Mono 6.12 MDK + Rosetta (macOS) / Mono 6.12 + msbuild (Linux) once; keep the same CMake flow.
- Optionally run the GUI smoke test there (`DISPLAY`/XQuartz available), while hosted CI remains build+console-test only.
- Try building `mono/msbuild` with the .NET SDK and running it under Mono 6.14; treat as an exploratory phase with a spike, not a roadmap assumption. LOW confidence.
- MSBuild 18.x + the 4.8 targeting pack are present; the same csproj and commands work. No change needed.
- The same `osx-anycpu` artifact runs with Mono 6.12 (x86_64) or 6.14.1 (x86_64 bottle where available); document the Mono install, not a separate package.
- Add NUnit 3.14 + `nunit3-console` as a vendored test stack; keep the ctest wrapper so CI stays generator-agnostic.

## 13. Version Compatibility

| Component A | Compatible with | Notes |
|-------------|-----------------|-------|
| .NET Framework 4.8 target | Mono 6.12 / 6.14 runtime | Mono implements the 4.7 API surface plus a 4.8 reference profile; verify any 4.8-only API at runtime |
| net48 target | Mono msbuild 16.10.1 | Mono 6.6+ ships 4.8 reference assemblies explicitly to enable this |
| net48 target | VS 2022 17.14 / VS 2026 18.x | 4.8 targeting pack required; VS 2022+ cannot target 4.0–4.5.1 |
| Newtonsoft.Json 13.0.4 (`net45`) | net48, Mono 6.12/6.14 | No dependency chain on net45 target |
| libgdiplus 6.2 | Mono 6.12/6.14 (macOS/Linux) | Required for `System.Drawing`; bundled in the official macOS MDK, separate in Homebrew/Linux |
| XQuartz 2.8.6 | macOS 15/26 | 2.8.6 fixes Apple Silicon alpha blending; known Tahoe resize/refresh issues remain |
| CMake 4.5.x | Ninja 1.13.2, cmaketemplate (min 3.22) | CMake 4.x works with `cmake_minimum_required(3.22)` |
| Mono 6.14.1 | macOS arm64 (native) | Latest release (Apr 2025); source-only upstream, Homebrew bottles are the practical install |

## 14. Risks and Open Questions

## 15. Sources

- WineHQ GitLab, Framework Mono 6.14.0 release — https://gitlab.winehq.org/mono/mono/-/releases/mono-6.14.0 (release notes; page is Anubis-protected to automated fetch, contents corroborated by Linuxiac/Phoronix)
- WineHQ GitLab, Framework Mono 6.14.1 release — https://gitlab.winehq.org/mono/mono/-/releases/mono-6.14.1 (bugfix release, 29 Apr 2025)
- WineHQ GitLab tags API — https://gitlab.winehq.org/api/v4/projects/mono%2Fmono/repository/tags (6.14.1 latest as of research)
- Linuxiac, "Framework Mono 6.14 Released..." — https://linuxiac.com/framework-mono-6-14-released-as-the-first-stable-update-in-five-years/ (macOS arm64, X11, libgdiplus 6.2, no binaries)
- Phoronix, "Wine Releases Framework Mono 6.14" — https://www.phoronix.com/news/Wine-Framework-Mono-6.14
- Mono download page — https://www.mono-project.com/download/stable/ (official 6.12.0.206 packages; WineHQ stewardship notice)
- Mono apt repository `Packages.gz` — https://download.mono-project.com/repo/ubuntu/dists/stable-focal/main/binary-amd64/Packages.gz (mono 6.12.0.200, msbuild 16.10.1)
- Mono macOS 6.12.0.206 package BOM — https://download.mono-project.com/archive/6.12.0/macos-10-universal/MonoFramework-MDK-6.12.0.206.macos10.xamarin.universal.pkg (contains `bin/msbuild`, `lib/mono/4.8-api`, `System.Design.dll`, bundled `libgdiplus.dylib`)
- Mono source tree (drivers) — https://gitlab.winehq.org/mono/mono/-/tree/mono-6.14.1/mcs/class/System.Windows.Forms (`X11Internal`, `CarbonInternal`; no Cocoa driver)
- Mono compatibility — https://www.mono-project.com/docs/about-mono/compatibility/ (.NET 4.7 surface, 4.8 reference assemblies)
- Mono WinForms FAQ — https://www.mono-project.com/docs/faq/winforms/ (libgdiplus, X11, no VisualStyles on Linux/macOS; macOS driver note is stale)
- Homebrew mono formula — https://formulae.brew.sh/formula/mono and https://raw.githubusercontent.com/Homebrew/homebrew-core/master/Formula/m/mono.rb (6.14.1; `xbuild` but no `msbuild`)
- Homebrew mono-libgdiplus — https://formulae.brew.sh/formula/mono-libgdiplus (6.2, arm64 bottles)
- Ubuntu mono-devel / mono-complete (noble) — https://packages.ubuntu.com/noble/mono-complete and .../mono-devel (6.8.0.105; no msbuild)
- Repology Mono versions — https://repology.org/project/mono/versions (Ubuntu 26.04 / Fedora 44 / Homebrew on 6.14.1; Ubuntu 24.04 on 6.8)
- GitHub runner images — https://github.com/actions/runner-images/blob/main/images/windows/Windows2022-Readme.md (VS 17.14, 4.8 targeting pack, no 3.5), .../ubuntu/Ubuntu2404-Readme.md (no Mono), .../macos/macos-15-arm64-Readme.md (Homebrew, no Mono)
- Microsoft, VS Build Tools component IDs — https://learn.microsoft.com/en-us/visualstudio/install/workload-component-id-vs-build-tools (4.8 targeting pack in VS 2026)
- Microsoft, .NET Framework versions & dependencies — https://learn.microsoft.com/en-us/dotnet/framework/install/versions-and-dependencies (4.8 in-box on Windows 11)
- NuGet Newtonsoft.Json — https://www.nuget.org/packages/Newtonsoft.Json (13.0.4; net20/35/40/45/standard; MIT)
- NuGet System.Text.Json — https://www.nuget.org/packages/System.Text.Json (11.0.0; net462 minimum)
- XQuartz releases — https://www.xquartz.org/releases/ (2.8.6, Jul 2026)
- GitHub Actions releases — https://github.com/actions/checkout/releases (v7.0.1), https://github.com/actions/upload-artifact/releases (v7.0.2), https://github.com/actions/download-artifact/releases (v8.0.2), https://github.com/softprops/action-gh-release/releases (v3.0.4)
- CMake / Ninja releases — https://github.com/Kitware/CMake/releases (v4.5.1), https://github.com/ninja-build/ninja/releases (v1.13.2)
- Local reference repo: `/Users/Shared/SSDevelopment/Development/GeniusVentures/GeniusNetwork/apps/genius-ai-boss` — `CMakeLists.txt`, `build/<Platform>/CMakeLists.txt`, `build/CommonBuildParameters.cmake`, `.github/workflows/cmake.yml`

## Roadmap Implications (for SUMMARY/roadmap creation)

<!-- GSD:stack-end -->
