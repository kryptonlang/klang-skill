---
name: krypton
description: >
  Write, build, debug, and review Krypton (.k/.ks/.htk), KryptScript,
  Objective-K, and native macOS applications using kcc/kr. Covers the
  macOS arm64 2.4.9 toolchain, AppKit callbacks, K-owned objects, native
  ABI bindings, imports, memory/ownership, app bundles, signing, testing,
  and platform boundaries. KryptOS Linux app work (Socam, KapsuleUI, KApp,
  .kapp) is covered by the companion kryptos skill. Use for Krypton
  projects, not generic Swift or Objective-C development. Pairs with
  caveman for terse output.
license: Apache-2.0
metadata:
  category: language
  language: krypton
  companion-skill: caveman
  linux-companion-skill: kryptos
  macos-baseline: "2.5.0"
  verified-date: "2026-12-12"
  observed-revision: "2.5.0"
  updated-date: "2026-12-12"
---

# Krypton

Krypton, KryptScript, and Objective-K use the same self-hosted compiler.
Normal builds emit machine code, not C. Objective-K replaces Objective-C
source/compilation, not Apple's AppKit, Foundation, or libobjc runtime.

Verified baseline: **macOS arm64 2.5.0** (self-host: param-annotation skip, funcptr→fp tagging, __cap__ capture rewrite). KryptOS builds its Linux stack from
the 2.5.0 line; the Linux driver in an image may still report 2.4.4 even
when paired with newer frontend and ELF files. A local
`~/Documents/GitHub/krypton` checkout may now report **2.5.0** on macOS
arm64 too: treat it as a development revision, not a replacement baseline. The
certified 2.4.9 probes are not guaranteed to pass there (see
`references/troubleshooting.md`). KryptOS has x86_64 and AArch64 toolchain
paths; a successful build is not proof of cross-architecture or macOS parity.
Windows x86_64 remains 2.3.0; editor VSIX is 2.4.8. These are separate
versions, not evidence of runtime/API parity. Check the actual driver,
frontend, backend, and `KRYPTON_ROOT` together.

Source: <https://github.com/t3m3d/krypton> · Site: <https://krypton-lang.org>

## Start Here

1. Identify the actual compiler and root before editing. `/usr/bin/kcc` is
   Apple's unrelated Kerberos tool. A version string alone does not establish
   which frontend, backend, or stdlib the driver will use.
2. Pin `KRYPTON_ROOT` to the intended checkout or installation. The raw macOS
   driver can otherwise prefer `~/Documents/GitHub/krypton` over an installed
   copy. Never silently compile against another project's uncommitted stdlib.
3. Read the reference for the work, not every file in this package:

| Task | Reference |
| --- | --- |
| Any macOS project: setup, imports, data, diagnostics, validation | [macos.md](references/macos.md) |
| Syntax, values, loops, functions, structs | [language.md](references/language.md) |
| CLI, scripts, multi-file projects, platform versions | [cli.md](references/cli.md) |
| Library selection and builtin contracts | [stdlib.md](references/stdlib.md) |
| Native UI and K-owned objects | [objective-k.md](references/objective-k.md) |
| AppKit controls, exact callback ABIs, lifetimes | [appkit-controls.md](references/appkit-controls.md) |
| New Apple bindings, native messages, graphics ABI | [macos-ffi.md](references/macos-ffi.md) |
| macOS/Linux/Windows boundaries and platform map | [platforms.md](references/platforms.md) |
| KryptOS Linux apps: Socam, KapsuleUI, KApp/KEvent, `.kapp`/`.kip` | Load the `kryptos` skill |
| Bundles, signatures, notarization, release artifacts | [macos-release.md](references/macos-release.md) |
| Failure symptoms and older-release workarounds | [troubleshooting.md](references/troubleshooting.md) |

4. Compile and run the smallest relevant probe before integration. A function
   in a header/catalog is not proof its ABI is implemented or tested.
5. Keep source changes scoped. Do not scan a large compiler repo to answer an
   app question; start with the app imports, relevant module/header and tests.

## Compiler And Value Rules

- Use `just run { ... }` or `go run { ... }` for an executable. Function-only
  libraries need no entry block. Bare scripts require `kr` auto-wrapping.
- `emit` returns a value; `return` is an alias. No-result functions use
  `-> do`, not `-> void` or bare `void`.
- `print` is canonical output; `kp` remains a compatibility alias. `scan`
  reads a line; `get`/`getEcho` are key-input contracts, not file readers.
- Do not use keywords such as `callback`, `process`, `go`, `fn`, or `default`
  as bindings/parameters. Use `handlerBox`, `scanning`, or `fallback`.
- Values are **not all strings**: native integers, float boxes, buffers,
  function pointers, and Apple object handles coexist with text. Never apply
  text operations to a native pointer or persist that pointer as text.
- `+` can perform numeric addition on numeric-looking text. Build exact text
  using string fragments/builders, and convert integer values deliberately.
- Use `!=` for inequality. `is not` is prose, not a Krypton operator on the
  current compiler baseline.
- Lists are legacy comma-delimited text, not lossless arrays. `split(list,i)`
  indexes that representation; it does not split text on an arbitrary delimiter.
- Text lengths/indices are bytes, not Unicode characters. Text is
  NUL-terminated; use buffers and `writeBytes` for embedded zero bytes.
- `sbToString` exposes builder storage. Do not retain that interior view across
  builder mutation or `gcCollect`. `okCopyText`/`okObjectText` make independent
  copies; keep copies rooted. This does not implement transitive/interior GC.
- Generic equality is unsafe for native Apple pointer identity. Use
  `okSameHandle(a,b)`. Do not `toInt`/stringify `NSNotFound` or arbitrary 64-bit
  pointer-sized values; guard native bounds before converting them.
- Use `funcptr(namedFunction)` for callbacks, not closures/captured locals.
  General closures remain unsupported on this macOS baseline.
- macOS 2.4.9 fixes padding, signed conversion, URL character conversion,
  checked build outputs, and `-r`/`-e` status/streams. Sorting, lossless splitting,
  imported Objective-K declarations and richer diagnostics remain separate work.
- `--c`, `--gcc`, and `--llvm` are removed. Krypton builds use the native
  pipeline; do not add a C/Clang application build path.
- `--kbi` is an opt-in macOS arm64 ABI mode. It is not enabled by default and
  is not a cross-platform parity claim.
- `KRYPTON_TARGET=linux_x86_64` is a target hint, not a replacement for the
  correct Linux seed/backend. In Docker Desktop on Apple Silicon, `uname -m`
  can report the ARM64 VM kernel while the userland and compiler are x86_64;
  verify binaries with `file`.

## Working Program

```krypton
just run {
    print("Hello, Krypton!")
}
```

With a chosen checkout root:

```sh
export KRYPTON_ROOT="/absolute/path/to/krypton"
KCC="$KRYPTON_ROOT/bootstrap/kcc_driver_macos_aarch64"
"$KCC" --version
"$KCC" hello.ks -o /tmp/krypton-hello
/tmp/krypton-hello
```

`kcc -r file.ks [args...]` compiles/runs temporarily; on macOS 2.4.9 it
preserves literal/empty arguments and child exit status. Explicit `-o` is still
useful to separate compilation from execution. Never treat a stale executable
left after a failed compile as the newly built program.

When compiler source changes, rebuild the frontend/backend binaries before
testing new grammar or enum features. `./build.sh` restores the committed seed;
it does not rebuild `compiler/compile.k` into a new frontend. Keep the driver,
frontend, Mach-O host, and `KRYPTON_ROOT` on the same checkout. A stale frontend
can falsely report `expected '{' to start a block` for valid `just run` code.

## Native Applications

For KryptOS Linux app work, stop and load the companion `kryptos` skill.
The Linux stack is Socam `socam/wayland_adapter.k` + `k:choc_linux` +
`k:kapsuleui/compositor`, with KApp/KEvent for multi-window apps and `libobjk`
(`k:objk_runtime`) for K-owned model state. It is not `k:okui`, AppKit, or the
macOS callback ABI documented below.

Use `import "k:okui"` as the macOS app facade. Use `k:objk_runtime` for
K-owned models and `k:objc` only when a verified low-level binding is needed.
Keep macOS app code in Krypton: no `.m`/`.mm`, generated C, Clang or C fallback.

Start from [assets/macos/app.ks](assets/macos/app.ks): a live field, action,
semantic system colors, resizing and native Quit/Edit menus. It is a starter,
not a complete document framework or session manager. [objective-k.md](references/objective-k.md)
covers model objects, tables and native data sources.

Critical callback signatures:

| Registration | Named function receives | Result |
| --- | --- | --- |
| `okClick` / `okMenuAction` | `(self,command,sender)` | Usually ignored |
| `okFieldOnChange` | `(field)` | Ignored |
| `okOnClick` / `okOnDoubleClick` | `(table)` | Ignored |
| `okOnKeyDown` | `(table,event)` | Integer 1 consumes; 0 keeps native fallback |
| `okWindowShouldClose` | `(win)` | Integer 1 permits; 0 vetoes |
| `okWindowOnClose` | `(win)` | Notification; not Quit |
| `okAppOnOpenFile` | `(app,pathText)` | Integer 1 handled; 0 rejected |
| `okAppOnReopen` | `(app,visible)` | Integer 1 allows default handling |
| K-owned methods | `(runtime,self,...)` | Declared runtime contract |

Keep AppKit work on the main thread and callbacks short. Do not replace foreign
delegates or release an owner inside its callback. Borrowed callback arguments
need explicit lifetime handling. Native retain/release and K-owned retain/release
are different systems; native objects do not become arena objects.

Closing a window need not exit the app. Always provide Quit. Menus using native
selectors are macOS-specific. APIs named `ok*` are not automatically portable:
confirm the Windows/Linux adapter actually implements them before promising it.

### Platform split

- **macOS arm64:** Objective-K plus `k:okui`/Choc bridges to Apple `libobjc`,
  Foundation, and AppKit. No `.m`/`.mm` source or generated Objective-C is
  part of the application build. Socam's macOS adapter and CLI are separate
  from the compiler runtime; Socam's Linux adapter is a different UI layer.
- **KryptOS Linux (x86_64/AArch64):** static ELF and direct syscalls, Wayland
  only. Socam `socam/wayland_adapter.k` is the app-facing window/text/event
  layer; `kapp*` adds multi-window identity and KEvent. `k:choc_linux` is the
  single-window surface/input MVP and `k:kapsuleui/compositor` is its RGBA surface.
  `libobjk` (`k:objk_runtime`) is the K-owned object runtime, not AppKit.
  KapsuleUI `kapsuleui/core/*` is a separate BGRA32 kit. Load `kryptos` for
  exact APIs and packaging.
- **Windows x86_64:** the supported baseline is Krypton/KryptScript with the
  PE/COFF backend and native runtime DLL. Objective-K and Choc are not at
  macOS parity; do not import macOS runtime or AppKit bindings into Windows.
- **KryptScript:** `.ks` uses the same compiler and runtime contracts. It is a
  source/script form, not a separate compiler; use `kr` where the package
  provides it.

## Model-Assisted Krypton Work

When generating or fine-tuning code for Krypton, score generated source by
compiling and running it; do not trust prose similarity or syntax-only checks.
The local offline harness lives at `~/Documents/GitHub/harness`:

```sh
cd ~/Documents/GitHub/harness
export KRYPTON_ROOT="/absolute/path/to/krypton"
python3 harness.py probe                    # toolchain smoke check
python3 harness.py context --out CONTEXT.md  # pack these references for RAG
python3 harness.py run tasks/core.jsonl tasks/edge.jsonl --candidates DIR \
  --cache /tmp/klang-cache --out results.json --md results.md
python3 harness.py compare baseline.json candidate.json
python3 harness.py export-sft tasks/core.jsonl --results results.json --out sft.jsonl
python3 -m unittest discover -s tests       # harness self-tests
```

`context` produces a single markdown pack of these skill references for
retrieval-augmented prompting. `run` compiles and executes each candidate with
a pinned driver in a fresh temp directory, checks stdout/exit contracts, and
reports `pass`, `compile_error`, `runtime_error`, `output_mismatch`, `timeout`,
`missing_source`, or `harness_error`. Advisory lint flags common
cross-language mistakes (`-> void`, `is not`, reserved bindings) but never
substitutes for a compile-and-run check. Keep generated-code claims tied to
the exact checkout, driver version, and `KRYPTON_ROOT` recorded in the report.

## Verify Before Claiming Success

The package includes tested, copyable Krypton probes and a macOS-only runner:

```sh
KRYPTON_ROOT="/absolute/path/to/krypton" \
  ./krypton/scripts/check-macos.sh
```

Run from the skill repository, or use the runner's absolute path. It compiles
and executes data, model, process and Foundation probes, compile-checks the GUI,
and does not install software, sign releases, launch a GUI or contact a network.
Optional `--bundle` checks bundling when the chosen root has the helper source.
On a 2.5.0 checkout it warns about the version mismatch; a probe failure
there is a finding about that revision, not proof that 2.4.9 is broken. For
generated source, use the compile/run harness described above.

Validate actual interaction separately: type/edit/paste, click, resize, select
rows, test native arrow fallback and Quit as relevant. Report compile checks,
unit tests, real UI checks and packaging checks separately, including skips.
Never infer accessibility, IME, sandbox, Finder routing, async work, security
review or platform parity from a window merely opening.

## Communication

Use the companion caveman skill when requested/configured; its fallback is
[caveman-fallback.md](references/caveman-fallback.md). A user requesting
`caveman-ultra` controls response length, not implementation or verification.
Never compress code, paths, exact errors, security warnings or required steps.
