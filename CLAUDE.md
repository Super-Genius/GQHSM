<!-- GSD:project-start source:PROJECT.md -->
## Project

**Genius AI Boss** (genius-ai-boss)

A general-purpose AI Business Operating System: a pluggable native C++17 backend and pluggable Flutter frontend. The backend loads domain plugins (identity, restaurant, HRM, booking, commerce, inventory, …) as shared libraries, each generated from its OpenAPI spec in `api-specs/`. The frontend mirrors this with pluggable Flutter modules — a host app shell loads domain modules dynamically. Apps: `admin` (business operations) and `storefront` (customer-facing), plus `touch-pos-system` (POS front end) — each web + mobile from one Flutter codebase. Multi-location/multi-store is handled via API headers (`X-Tenant-Id`, `X-Organization-Id`, `X-Location-Id`), not separate apps.

**Payments:** [GeniusPaymentProcessor](https://github.com/GeniusVentures/GeniusPaymentProcessor) is pinned as a submodule at `backend/payment/GeniusPaymentProcessor`; Helcim comes first as an in-process native C++17 `GeniusPayment` library deriving from its shared provider interface. Merchant-owned Cloudflare (DNS, Worker webhook ingress, Tunnel to the on-prem C++ API) is the intended edge deployment — see `docs/PAYMENTS_CLOUDFLARE_DESIGN.md`. This is planned integration work, not a claim it has shipped.

**Core Value:** A modular, extensible business operating system where backend plugins and frontend modules are independently pluggable — any business vertical installs the modules it needs.

### Constraints

- **Language**: C++17 (native backend), Dart/Flutter (frontend apps). No C++20 features.
- **Contracts**: each domain's API is defined by its OpenAPI spec in `api-specs/*_openapi.json`; shared schemas live once in `api-specs/common/components.json` (drift is enforced by the `check_shared_schemas` ctest). Generated code is never hand-edited — change the spec and regenerate.
- **Architecture**: plugin-based backend (FNV-1a hash handler dispatch, PluginManager priority lifecycle, `IServiceLocator` service registry). Product domain implementations live in `backend/src/<domain>/` — the `backend/scaffold` submodule stays generic.
- **Dependencies**: prebuilt dependencies come from GeniusVentures/thirdparty releases, downloaded automatically at configure time. Never use system-installed libraries.
- **Platform**: cross-platform via the `build` submodule (cmaketemplate) — OSX, Linux, Windows, Android, iOS. Platform abstraction via `os/{platform}/Platform.hpp`, never `#ifdef` guards.
- **Testing**: Google Test; no `std::this_thread::sleep_for` in tests — use wait-condition templates.
- **Code generation**: OpenAPI Generator (`@openapitools/openapi-generator-cli`, `cpp-pistache-server` generator) plus Python/Jinja2 fixups; CMake creates the codegen venv automatically at configure time.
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

- **PRs target `develop`**, never `main`. Docs-only changes may push straight to `develop`; PRs remain for code.
- **Submodules first, then the gitlink**: `build`, `backend/scaffold`, and `backend/payment/GeniusPaymentProcessor` are submodules — commit inside the submodule, push, then bump and commit the parent's reference. Every shell starts fresh at the repo root: always `git -C <path>` or `cd <path> && ...` in a single command.
- **PR summaries are plain English** — lead with the human consequence; no tracking codes, arrow chains, or internal jargon.
- **Planning artifacts live in `.planning/`** at the repo that owns the workstream — never write submodule workstream planning to the root `.planning/` (see `.planning/SUBREPOS.md`).
<!-- GSD:conventions-end -->

<!-- GSD:architecture-start source:ARCHITECTURE.md -->
## Architecture

- `api-specs/` — OpenAPI specs, one per domain; `common/components.json` is the single home of shared schemas (drift-gated by `check_shared_schemas`).
- `backend/scaffold/` — submodule: the generic generator + server framework (identity/auth); product domains do NOT go here.
- `backend/src/<domain>/` — product domain implementations (`<domain>_plugin_impl.cpp`, `<domain>_pos_handlers.cpp`), built as plugin dylibs via `backend/cmake/ParentDomainPlugin.cmake`.
- `backend/generated/` — gitignored generated twins (per-domain + shared common models).
- `backend/payment/GeniusPaymentProcessor/` — payment processor submodule; providers (Helcim first) nest under its `providers/`.
- `frontend/apps/{admin,storefront,touch-pos-system}` — Flutter apps; `frontend/scaffold/` — frontend scaffold + the codegen venv.
- `build/` — cmaketemplate submodule; per-platform entry points at `build/<Platform>/CMakeLists.txt`.
<!-- GSD:architecture-end -->

<!-- GSD:skills-start source:skills/ -->
## Project Skills

No project skills found. Add skills to any of: `.claude/skills/`, `.agents/skills/`, `.cursor/skills/`, `.github/skills/`, or `.codex/skills/` with a `SKILL.md` index file.
<!-- GSD:skills-end -->

<!-- GSD:workflow-start source:GSD defaults -->
## GSD Workflow Enforcement

Before using Edit, Write, or other file-changing tools, start work through a GSD command so planning artifacts and execution context stay in sync.

Use these entry points:
- `/gsd-quick` for small fixes, doc updates, and ad-hoc tasks
- `/gsd-debug` for investigation and bug fixing
- `/gsd-execute-phase` for planned phase work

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