# Krypton Platform Map

Use this page before selecting imports, binaries, or runtime assumptions.

## Current baselines

| Platform | Baseline | Native output | UI/objective layer |
| --- | --- | --- | --- |
| macOS arm64 | Krypton 2.4.9 | Mach-O arm64 | Objective-K, `k:okui`, Choc/AppKit |
| KryptOS Linux (x86_64/AArch64) | 2.5.0-alpha development line | Static ELF | Socam Wayland adapter; KapsuleUI; `libobjk` |
| Windows x86_64 | Krypton 2.3.0 | PE/COFF + `krypton_rt.dll` | Krypton/KryptScript; early Objective-K/Choc work |

Version labels are not interchangeable. A Linux image may contain a 2.4.4
driver beside newer frontend or ELF files. Check the actual files:

```sh
kcc --version
file bootstrap/kcc_* compiler/*/elf_host compiler/*/kcc-*
```

Keep the frontend, driver, backend, optimizer, stdlib, and `KRYPTON_ROOT` from
one verified build whenever possible.

## macOS

Application source stays in `.k`/`.ks`. Objective-K provides the language and
K-owned runtime layer; Apple system libraries remain the native boundary:

```text
Krypton → Objective-K runtime/compiler support → Apple ABI → libobjc/AppKit
```

Use `k:okui` for windows, controls, menus, callbacks, and semantic colors.
Use `k:objk_runtime_macos` for K-owned models and `k:objc` only for verified
low-level bindings. Keep AppKit calls on the main thread, use named `funcptr`
callbacks, and distinguish native retain/release from K-owned ownership.

`Socam` is two things. The macOS CLI (`socam explain/grep/list/gen/new app/
pack/repl/watch`) is a local source assistant and AppKit bridge scaffold; it is
not a replacement for `kcc`, `kr`, Objective-K, or AppKit. The Socam UI core is
cross-platform: `appkit_adapter.k` on macOS and
`socam/wayland_adapter.k` on KryptOS Linux. On Linux, Socam is the app-facing
window/text/event layer, not a macOS-only helper. Load the `kryptos`
companion skill for the Linux app stack.

## Linux And KryptOS

KryptOS is a Wayland-only Linux desktop built from the 2.5.0-alpha line. Linux
drivers in the image have reported `2.4.4` while paired with newer frontend
and ELF files, so treat release labels as local artifacts and inspect the
actual seed, driver, backend, and stdlib. KryptOS ships x86_64 and AArch64
toolchain paths; do not assume one architecture's binaries run on the other.

The native Linux path is:

```text
source.k/.ks → Linux seed → IR → compiler/linux_<arch>/elf_host → static ELF
```

KryptOS application source is built against installed framework modules:

```text
app .k
  → socam/wayland_adapter.k (wl* single-window, kapp* multi-window)
  → k:choc_linux + k:kapsuleui/compositor
  → k:wayland
```

Socam's `wayland_adapter.k` is the AppKit-shaped Linux layer; `kapp*`/KEvent
live in the same module. `k:choc_linux` is a single-window MVP with no
controls, and `k:kapsuleui/compositor` is an RGBA software surface. KapsuleUI's
`kapsuleui/core/*` is a separate BGRA32 rendering kit used directly by demos,
not the Socam surface. Do not mix their pixel formats.

`libobjk` is the Linux Objective-K runtime, not AppKit. It supplies K-owned
arena-backed objects, inheritance, dispatch, protocols, witness tables,
retained/weak fields, cleanup, text, and observers. Keep each arena alive while
its handles are used, do not mix handles between arenas, and serialize access
per arena/thread boundary. It is installed over the bundled
`stdlib/objk_runtime.k` in KryptOS.

For exact Socam/KapsuleUI/libobjk APIs, `.kapp`/`.kip` packaging, and the
seed→IR→`elf_host` commands, load the `kryptos` companion skill. The short
version of the build is:

```sh
KRYPTON_ROOT=/usr/local/krypton
"$KRYPTON_ROOT/bootstrap/kcc_seed_linux_aarch64" --ir app.k > /tmp/app.kir
"$KRYPTON_ROOT/compiler/linux_aarch64/elf_host" /tmp/app.kir /tmp/app
```

Use the `x86_64` seed/host pair on x86_64. A plain `kcc app.k -o /tmp/app` is
fine when the image driver is known-good; the two-step path is what KryptOS
image scripts use.

Docker Desktop on Apple Silicon may report `aarch64` in
`/proc/sys/kernel/arch` because Docker shares an ARM64 VM kernel. For a Linux
x86_64 image, build and run with:

```sh
docker build --platform linux/amd64 -t kryptos:latest docker/
docker run --rm -it --platform linux/amd64 kryptos:latest
file /usr/local/krypton/bootstrap/kcc_seed_linux_x86_64
```

The compiler binary must report `ELF 64-bit ... x86-64`. If the seed crashes or
reports an old version, rebuild the Linux seed, driver, ELF host, and ISO.

## Windows

The current Windows baseline is x86_64 Krypton/KryptScript. Use the PE/COFF
backend, Windows headers, and bundled native runtime DLL. Windows is not yet a
macOS Objective-K parity target. Do not copy `k:objk_runtime_macos`, AppKit,
Foundation, or `libobjc` assumptions into Windows code.

Future Windows Objective-K/Choc work needs its own ABI, handles, callbacks,
ownership rules, and tests. Share language syntax and K-owned concepts only
where the implementation is verified portable.

## Decision rules

1. Identify OS, CPU, compiler version, and root before choosing a module.
2. Use platform-specific runtime modules behind a shared facade only when every
   target implements the facade contract.
3. Never infer compiler output from the host kernel alone; inspect the binary.
4. Do not claim Objective-K, Choc, Socam, or `libobjk` parity across platforms
   without a verified seed, backend, runtime, and test probe.
5. Socam's macOS (`appkit_adapter.k`) and Linux (`wayland_adapter.k`) adapters
   share call words and scene code, not an ABI or widget set. Treat them as
   separate implementations.
