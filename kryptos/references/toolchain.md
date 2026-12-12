# KryptOS Toolchain And Runtime Layout

This page maps the installed Linux/KryptOS toolchain and the exact build path
for an app. It is not a macOS page; see the `krypton` skill for macOS 2.4.9.

## Installed Layout

| Path | Contents |
| --- | --- |
| `/usr/local/krypton/bootstrap/kcc_seed_linux_x86_64` | x86_64 seed frontend |
| `/usr/local/krypton/bootstrap/kcc_seed_linux_aarch64` | AArch64 seed frontend |
| `/usr/local/krypton/bootstrap/kcc_driver_linux_*` | native driver (optional convenience) |
| `/usr/local/krypton/bootstrap/elf_host_linux_*` | bootstrap ELF host |
| `/usr/local/krypton/compiler/linux_x86/elf_host` | installed x86_64 backend |
| `/usr/local/krypton/compiler/linux_aarch64/elf_host` | installed AArch64 backend |
| `/usr/local/krypton/stdlib/*.k` | `k:` modules, including `objk_runtime.k` |
| `/usr/local/krypton/socam/*.k` | Socam core + Wayland adapter |
| `/usr/local/krypton/kapsuleui/core/*.k` | KapsuleUI core modules |
| `/usr/local/krypton/examples/socam/` | Socam demos and tests |
| `/usr/local/krypton/examples/kapsuleui/` | KapsuleUI demos and tests |
| `/usr/local/krypton/examples/libobjk/` | libobjk runtime tests |
| `/usr/bin/kcc`, `/usr/bin/kr` | Krypton driver/runner when installed |
| `/kapsules/kash` | KASH sealed shell kapsule (locked, hidden/unlisted) |
| `/kapsules/kst` | kst KryptScript runner kapsule (locked, hidden/unlisted) |
| `/usr/bin/klaunch` | `.kapp` launcher/validator/packer |
| `/usr/bin/socam-demo` | headless Socam core smoke |
| `/usr/bin/socam-kapp-demo` | two-window KApp demo |
| `/usr/bin/kapsuleui-demo`, `kapsuleui-test`, `kapsuleui-linux` | KapsuleUI smoke/demo |
| `/kapsules` | system app bundles |

`/usr/bin/kcc` on KryptOS is the Krypton driver, not Apple's Kerberos `kcc`.
Still check it: `command -v kcc`, `kcc --version`, and `file`.

A Linux image may report a `2.4.4` driver while using newer frontend/ELF files.
The KryptOS line is built from 2.5.0-alpha-era sources. Do not use a version
string as a capability claim; compile a probe and inspect the selected files.

## Build Path

The image build helper (`lib/build.sh::build_krypton_native`) does two steps:

```sh
KRYPTON_ROOT=/usr/local/krypton
seed="$KRYPTON_ROOT/bootstrap/kcc_seed_linux_$arch"
host="$KRYPTON_ROOT/compiler/linux_$arch/elf_host"

"$seed" --ir app.k > /tmp/app.kir
"$host" /tmp/app.kir /tmp/app
chmod 0755 /tmp/app
```

`--ir` resolves imports and emits Krypton IR. The ELF host links a static
executable. Reproduce this path when the `kcc` driver is absent, stale, or
produces a binary that exits immediately.

For x86_64 use `kcc_seed_linux_x86_64` + `compiler/linux_x86/elf_host`. For
AArch64 use `kcc_seed_linux_aarch64` + `compiler/linux_aarch64/elf_host`.
Do not cross-run the wrong architecture binary and call it a runtime failure.

KryptOS's chroot script copies the bootstrap `elf_host_linux_*` over
`compiler/linux_*/elf_host` because the driver can self-host a broken host.
Do not overwrite a working installed host with an untested self-host.

`kcc app.k -o /tmp/app` is fine when that driver is known-good. Keep the
frontend, driver, host, stdlib, and `KRYPTON_ROOT` from one installation.

## Imports

```krypton
import "k:objk_runtime"             // <KRYPTON_ROOT>/stdlib/objk_runtime.k
import "head:wayland"               // <KRYPTON_ROOT>/headers/wayland.krh
import "socam/wayland_adapter.k"    // KRYPTON_ROOT fallback
import "../shared/model.k"          // relative to the importing file
```

Resolution order for an unprefixed path:

1. Relative to the importing file.
2. Relative to the current working directory.
3. `<KRYPTON_ROOT>/<path>`.

That fallback is why installed apps import `socam/wayland_adapter.k` rather
than a path inside the bundle. `k:` resolves only under `stdlib`; there is no
`k:socam/...` alias.

Imports are compile-time. A `.kapp` executable does not load `.k` at runtime.
Rebuild after changing Socam, KapsuleUI, or libobjk source.

## Native Scripting (`kr`)

Krypton scripts (`.ks`, or `.k` with shebang) run natively on KryptOS via
`kr` (and `#!/usr/bin/env kr`): scripts compile to native ELF and exec
directly — there is no interpreter. Verified on AArch64 and x86_64 (QEMU).

```sh
kr script.ks [args...]        # args visible via arg(0)/argCount()
kr -c 'print("hi " + arg(0))' world
printf 'print("from stdin")\n' | kr -
kr                            # accumulating REPL (import/func/let remembered)
kr --version                  # kcc version + cache location
kr --clear-cache              # drop compiled-script cache
```

* **Top-level style**: a script without `just run { }` (and without a
  `module` declaration) is auto-wrapped in `just run { }` by `kr`.
* **Exit codes** propagate from the compiled script (`exit(3)` → shell `$?`
  is 3); compile errors exit 1 with compiler diagnostics on stderr.
* **Compile cache**: scripts are cached by content hash (source + kcc +
  kr + `KRYPTON_ROOT`) under `${XDG_CACHE_HOME:-~/.cache}/krypton/kr/`.
  A cache entry is reused only if no `.k`/`.ks` within depth 3 of the
  script changed since it was built. `KR_NO_CACHE=1` always recompiles;
  `kr --clear-cache` clears. After a system/stdlib upgrade, clear it.
* `kr -` reads the program from stdin, so the script's own stdin starts at
  EOF. `kr -c` forwards trailing args the same way as files.

### `k:script` module

`import "k:script"` provides the bash-grade surface on verified native
primitives (`exec`, `environ`, `readLine`, `readFile`/`writeFile`,
`printErr` builtins plus `k:args`/`k:sh`/`k:fsx`/`k:path`). Boolean helpers
return `"1"`/`"0"` strings. The same module and `kr` runner are verified
on macOS arm64 as well (`krypton/tests/kr_smoke.sh`); platform userland
differences (`date %3N`, `sha256sum` vs `shasum`) are handled inside the
helpers, so scripts port between KryptOS and macOS unchanged.

| Area | Calls |
| --- | --- |
| Args | `scFlag("force")`, `scOpt("name", dflt)` (bare names match `--name`/`-name`, incl. `--name=v`), `scOptInt(name, dflt)`, `scPos(k)`, `scNPos()`, `scAllArgs()`, `scHasArg(i)` |
| Env | `scEnv(name)`, `scEnvOr(name, dflt)`, `scHasEnv(name)`, `scHome()`, `scTmpDir()` |
| Process | `scRun(cmd)` raw stdout, `scRunTrim`, `scRunOk` → `"1"/"0"`, `scRunLines`, `scRunResult(cmd)` → `{out, rc, ok}` in one execution (Python `subprocess.run` analogue), `scWhich`, `scHasCmd`, `scMustRun` (dies on non-zero, single execution), `scMustRunTrim` |
| Output | `scEprint(msg)` (stderr), `scWarn`, `scInfo`, `scDie(msg)`, `scDieCode(msg, code)` |
| Stdin | `scStdinLine()`, `scStdinAll()` (whole stdin via `cat`), `scInput(prompt)` (prompt + one line) |
| Files | `scReadText`, `scReadTextOr`, `scWriteText`, `scAppendText`, `scExists`, `scIsDir`, `scIsFile`, `scListDir`, `scGlob`, `scMkdirp`, `scTouch`, `scCopy`, `scMove`, `scRemove`, `scRemoveFile`, `scWalk(dir)` / `scWalkDirs(dir)` (newline-separated paths via `find`) |
| Paths/time | `scJoin`, `scBase`, `scDir`, `scExt`, `scCwd()`, `scNowEpoch()`, `scNowMs()`, `scNowIso()` (UTC `YYYY-MM-DDTHH:MM:SSZ`), `scSleepMs(ms)`, `scTmpFile(prefix)` |
| Misc | `scRandInt(n)`, `scRandRange(a, b)`, `scSha256Text(s)`, `scSha256File(path)`, `scTemplate(tpl, keysCsv, valuesCsv)` (`{key}` substitution) |
| JSON | `scJsonParse(text)` / `scJsonParseFile(path)` → map struct, `scJsonGet(map, path)`, `scJsonHas`, `scJsonType`, `scJsonArrLen`; emit: `scJsonStr/Num/Bool/Null`, `scJsonObj2/Obj3`, `scJsonArr(itemsCsv)` (all via `k:json_parse`/`k:json_emit`) |
| CSV | `scCsvRowsFile(path)`, `scCsvCellFile(path, row, col)` |

Limits: `exec` returns stdout only (status via `scRunOk` re-runs through a
shell test, or `scMustRun`'s marker echo); `scStdinLine` cannot distinguish
an empty line from EOF (use `scStdinAll`); empty-valued env vars read as
unset via `environ`. Shell quoting in `scRun*`/`scGlob` is double-quote
wrapping (`fsx._q`) — do not pass untrusted strings.

## Session Environment

Wayland clients need a live compositor socket and a valid runtime directory.
KryptOS v0 has no systemd-logind, so a plain tty login does not get them
automatically.

From a tty:

```sh
. /etc/profile.d/kryptos-session.sh
printf 'XDG_RUNTIME_DIR=%s\nWAYLAND_DISPLAY=%s\n' \
  "$XDG_RUNTIME_DIR" "$WAYLAND_DISPLAY"
```

The session file is published at
`$XDG_RUNTIME_DIR/kryptos-session.env` by `start-hypr`. It sets
`XDG_RUNTIME_DIR`, `WAYLAND_DISPLAY`, `XDG_SESSION_TYPE=wayland`,
`XDG_CURRENT_DESKTOP=KryptosDesktop`, and the Hyprland/D-Bus values when
available. Do not hardcode `wayland-1`; use the published value.

There is no X11 fallback. `DISPLAY`/XCB paths do not apply to Socam, KapsuleUI,
`k:choc_linux`, or `k:wayland`.

## Verification

Compile-only:

```sh
"$seed" --ir app.k > /tmp/app.kir
```

This proves syntax and import resolution, not linking or runtime.

Link and inspect:

```sh
"$host" /tmp/app.kir /tmp/app
file /tmp/app          # must be static ELF, correct architecture
```

Run Wayland apps only inside the session. For a detached bundle:

```sh
klaunch validate /kapsules/Hello.kapp
klaunch run --foreground /kapsules/Hello.kapp
```

Headless probes:

```sh
/usr/bin/socam-demo           # Socam core, no Wayland window
/usr/bin/kapsuleui-demo         # KapsuleUI frame path
/usr/bin/kapsuleui-test         # KapsuleUI window/event/render/KBI
bash /usr/local/krypton/examples/libobjk/tests/check-linux.sh /usr/local/krypton
```

Window probes:

```sh
/usr/bin/socam-kapp-demo --smoke   # registry close checks, still opens Wayland
/usr/bin/kapsuleui-linux             # 120-frame Wayland demo
```

A headless pass does not prove window mapping, focus, text input, IME, resize,
Dock identity, or `.kip` install. Test those on the target session.

## Diagnosing A Blank Or Dead App

1. `file <binary>`: static ELF for the image architecture?
2. `kcc --version` / `$seed --ir` / `$host`: which toolchain actually ran?
3. `printf '%s\n' "$XDG_RUNTIME_DIR" "$WAYLAND_DISPLAY"`: is the socket live?
4. Run with `klaunch run --foreground`; read stdio.
5. Check `/tmp/kryptos-kapp.log` for a detached launch.
6. For Socam: did you call `wlInvalidate` after adding views? Does the code use
   `wlRun` or a custom KApp loop that actually calls `wlRenderFrame`?
7. For KapsuleUI: did you blit BGRA to the RGBA surface with
   `blitBGRA`?
8. For libobjk: did `doKRegister` run before `okKNew`, and is the field policy
   consistent from the first write?

## Platform Boundaries

- **KryptOS Linux:** static ELF, Wayland only, Socam/KapsuleUI UI, libobjk
  models, `.kapp`/`.kip`.
- **macOS arm64:** Mach-O, AppKit/Objective-K via `k:okui`/`k:choc_macos`;
  different runtime and callbacks. Use the `krypton` skill.
- **Windows x86_64:** PE/COFF with the Windows runtime; not a libobjk or
  AppKit parity target.

Do not copy macOS `Frameworks/`, `.dylib`, `LD_LIBRARY_PATH`, `k:cocoa`, or
`k:objc` assumptions into KryptOS. Do not claim cross-platform parity from a
successful compile on one host.
