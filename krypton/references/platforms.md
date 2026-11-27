# Krypton Platform Map

Use this page before selecting imports, binaries, or runtime assumptions.

## Current baselines

| Platform | Baseline | Native output | UI/objective layer |
| --- | --- | --- | --- |
| macOS arm64 | Krypton 2.4.9 | Mach-O arm64 | Objective-K, `k:okui`, Choc/AppKit |
| Linux x86_64 | 2.5.0-alpha development line; not released yet | Static ELF | `libobjk`; Choc/SmackUI separately |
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

`Socam` is a separate macOS helper/bridge. It can explain, list, and generate
Krypton sources and scaffold AppKit bridge apps, but it is not a replacement
for `kcc`, `kr`, Objective-K, or AppKit.

## Linux

Linux x86_64 is actively moving toward 2.5.0-alpha. Treat 2.4.6 and older
artifacts as compatibility snapshots, not the current development baseline.
Linux AArch64 support is being brought up now and is expected within days, but
until its seed, driver, backend, and smoke tests are published, keep it marked
preview and do not assume x86_64 parity.

The native Linux x86_64 path is:

```text
source.k/.ks → Linux seed → IR → compiler/linux_x86/elf_host → static ELF
```

`libobjk` is a separate Linux runtime, not AppKit. It supplies K-owned
arena-backed objects, inheritance, dispatch, protocols, witness tables,
retained/weak fields, cleanup, text, and observers. Keep each arena alive while
its handles are used, do not mix handles between arenas, and serialize access
per arena/thread boundary.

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
