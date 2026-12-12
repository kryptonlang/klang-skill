---
name: kryptos
description: >
  Build, package, and debug KryptOS Linux applications with Socam
  (wlWindow/wlAddBox/wlRun and KApp/KEvent), KapsuleUI, Objective-K, the
  libobjk runtime, and .kapp/.kip bundling. Covers the Wayland-only
  static-ELF stack, import layout, seed-to-elf_host builds, KApp event
  and responder semantics, RGBA vs BGRA surfaces, and v0 runtime
  pitfalls. Use for KryptOS/Linux app work, not macOS AppKit projects.
license: Apache-2.0
metadata:
  category: application-runtime
  platform: kryptos-linux
  ui: socam-kapsuleui
  companion-skill: caveman
  related-skill: krypton
  verified-date: "2026-12-09"
  observed-revision: "2.5.0-alpha"
  image-revision: "2026-12-08-aarch64"
---

# KryptOS

KryptOS applications are **Krypton static ELF programs on Wayland**. There is
no X11, no `.dylib`/`.so` framework loader, no Objective-C runtime, and no
AppKit. A `.kapp` bundle contains a static executable plus a flat `.kapsule`
manifest; the "framework" is Krypton source installed under
`/usr/local/krypton`.

This skill (`kryptos`) is the Linux/KryptOS companion to the macOS-focused
`krypton` skill. Load `krypton` for core language syntax, compiler CLI, and
macOS AppKit. Load `kryptos` for Socam, KapsuleUI, Objective-K / `libobjk`,
KApp/KEvent, and `.kapp`/`.kip`.

## Choose The Layer

| Need | Use | Status |
| --- | --- | --- |
| Scene graph, springs layout, dirty rects, scheduler | Socam core (`socam/{geometry,layout,dirtyrect,view,scheduler,commit}.k`) | Verified headless on macOS and Linux |
| Single-window Wayland app, text field, keyboard/pointer, IME | Socam `socam/wayland_adapter.k` (`wl*`, `wlRun`) | Verified live on AArch64 under weston (paint via `fb*` + `chocPresent`; initial configure acked in `wlWindow`) |
| Multi-window app identity, responder chain, KEvent | Socam `kapp*` API + `socam/kevent.k` | `kappPump` applies resize; `kappRun` renders each iteration. ObjK apps use the adapter loops below |
| Bind libobjk models to Socam views (text both ways, actions, teardown) | Socam `socam/objk_adapter.k` (`okSession*`, `okSessionRunWl/KApp`) | Headless test + live `--smoke` fixture pass on AArch64 |
| Direct pixel/framebuffer rendering on Wayland | KapsuleUI `kapsuleui/core/*` + `k:choc_linux` (`chocPresent`) | Verified headless and on Wayland (120-frame demo uploads real pixels) |
| K-owned classes, protocols, retained/weak fields, observers | Objective-K + `libobjk` (`k:objk_runtime`) | Verified: 17/17 on native AArch64; x86_64 QEMU 12/17 (shared/declaration cases hit a pre-existing x86_64 frontend limitation) |
| AppKit controls, tables, menus, `.app` bundles | macOS `krypton` skill | Different platform |

Do not import `k:okui`, `k:choc_macos`, `k:cocoa`, or `k:objc` on KryptOS.
Those are macOS/Windows paths. Do not port a macOS `Frameworks/` layout or use
`LD_LIBRARY_PATH`; Linux binaries are static.

## Stack

```text
app .k
  ├─ Socam scene/view/scheduler        socam/geometry.k, view.k, scheduler.k
  ├─ Socam Wayland adapter            socam/wayland_adapter.k
  │    ├─ k:choc_linux                one wl_surface, input, wl_shm present
  │    ├─ k:kapsuleui/compositor          RGBA KapsuleUI surface
  │    └─ k:wayland                   raw Wayland wire protocol
  ├─ libobjk (optional model state)   k:objk_runtime
  │    └─ Socam ObjK adapter           socam/objk_adapter.k (okSession*)
  └─ KapsuleUI (optional direct paint)  kapsuleui/core/{window,render,wayland}.k
```

Two Linux UI stacks coexist in the source trees. The installed KryptOS app
stack is the **Socam adapter** above. `krypton/stdlib/socam_linux/*` is an
older raw-Wayland app/window/event stack; do not mix it with `socam/*` unless
you have verified the target image actually installs it.

Likewise, `k:kapsuleui/compositor` stores **RGBA** pixels (`RR GG BB AA`) and takes
`"r,g,b,a"` comma-strings (`colorRGB(r, g, b)`). `kapsuleui/core` is **BGRA32**
and takes packed integers (`<= 0x7EFFFFFF`, e.g. `0x00RRGGBB`). Never pass one
module's pixels or color representations to the other without converting via
`blitBGRA` and `chocPresent(win)`.

## First Build

Use the native seed → IR → ELF host pipeline. The version string is not enough;
inspect the files and build for the actual machine.

```sh
export KRYPTON_ROOT=/usr/local/krypton
machine=$(uname -m)
case "$machine" in
  x86_64|amd64) arch=x86_64 ;;
  aarch64|arm64) arch=aarch64 ;;
  *) echo "unsupported: $machine" >&2; exit 2 ;;
esac

seed="$KRYPTON_ROOT/bootstrap/kcc_seed_linux_$arch"
host="$KRYPTON_ROOT/compiler/linux_$arch/elf_host"
[ -x "$seed" ] && [ -x "$host" ] || { echo "missing Krypton toolchain" >&2; exit 2; }

"$seed" --ir app.k > /tmp/app.kir
"$host" /tmp/app.kir /tmp/app
chmod 0755 /tmp/app
file /tmp/app          # must be static ELF for this architecture
```

`kcc app.k -o /tmp/app` is acceptable when the image's driver works. The
two-step path is the one KryptOS image scripts use (`build_krypton_native` in
`lib/build.sh`), so use it when `kcc` fails or produces a non-working binary.
Never invoke the macOS `bootstrap/kcc_driver_macos_aarch64` for KryptOS code.

## Imports

```krypton
import "socam/wayland_adapter.k"   // /usr/local/krypton/socam/wayland_adapter.k
import "socam/kevent.k"            // KEvent accessors
import "k:objk_runtime"            // libobjk, installed over stdlib
import "k:choc_linux"              // low-level window/present/input
import "k:kapsuleui/compositor"        // RGBA KapsuleUI surface
import "kapsuleui/core/window.k"     // only for the separate BGRA kit
```

Resolution rules:

- `k:name` and `core:name` → `<KRYPTON_ROOT>/stdlib/name.k`.
- `head:name` → `<KRYPTON_ROOT>/headers/name.krh`.
- An unprefixed path resolves relative to the importing file, then the current
  directory, then `<KRYPTON_ROOT>/<path>`. That last fallback is why
  `import "socam/wayland_adapter.k"` works after install.
- `import "k:socam/wayland_adapter"` does **not** exist. Use the unprefixed
  path.

Source imports are resolved at compile time. A `.kapp` executable does not
load `.k` files at runtime, so rebuilding is required after a framework change.

## Minimal App

Single-window Socam app with a glass banner and a text field:

```krypton
import "socam/geometry.k"
import "socam/wayland_adapter.k"

just run {
    let s = wlWindow("Hello KryptOS", 480, 260)
    s = wlAddGlassBox(s, 0, 24, 24, 320, 72, 0x2a3240, 0x2a3240, 210, 12, "banner")
    s = wlAddTextField(s, 0, 24, 120, 320, 36, "name")
    s = wlRun(s)
    print("window closed")
}
```

For a multi-window app use `kappNewApp` / `kappAddWindow` / `kappSetSession` /
`kappRun`; see [references/socam.md](references/socam.md). A KApp session is a
value: after `wlAddBox`, `wlTextFieldOnChange`, or `kappSetResponder`, store the
returned session back with `kappSetSession`.

## KApp Rules

```krypton
let app = kappNewApp("org.kryptos.hello", "Hello")
let r = kappAddWindow(app, "Hello", 480, 260)
app = getField(r, "app")
let idx = getField(r, "idx")
let s = getField(r, "session")

s = wlAddBox(s, 0, 24, 24, 200, 40, 0x32402a, 0, "banner")
s = wlInvalidate(s, 0, Rect(0, 0, 480, 260))
app = kappSetSession(app, idx, s)
app = kappRun(app, funcptr(onApp))
```

- `kappAddWindow` returns `{ app, session, idx }`; re-read `app`.
- `kappRun` blocks until `kappQuit`, every window closes, or Escape is pressed
  on a window. It closes the app after the loop.
- A responder returns `1` to quit the app or `2` to close the current window;
  `0` falls through to the app handler.
- `kappRun` pumps, renders each open window, dispatches text/input, and
  applies configure resizes (via `kappPump`). Custom `kappPump` loops must
  still call `wlRenderFrame` themselves. Objective-K apps use
  `okSessionRunKApp` instead — see below.
- KApp sets the Wayland `app_id` to the bundle id passed to `kappNewApp`, which
  is what the Dock and global menu match.

## Objective-K Model

libobjk is K-owned object state, not a UI toolkit. It supplies arena-backed
classes, objects, methods, protocols, retained/weak fields, text, cleanup, and
observers. Use it behind Socam callbacks; Socam remains the window/input layer.

```krypton
import "k:objk_runtime"

let runtime = okKRuntime(65536)
let klass = okKClass(runtime, "Model", 0)
okKMethod(runtime, klass, "setName", 1, funcptr(modelSetName))
doKRegister(runtime, klass)
let model = okKNew(runtime, klass)
doKText(runtime, model, "name", okKText(runtime, ""))

func modelSetName(runtime, self, value) {
    doKText(runtime, self, "name", value)
    emit 0
}
```

Handles are arena IDs, not pointers. Keep the arena alive for every handle,
never mix handles between arenas, and confine an arena to one thread or
serialize access. `funcptr` takes a named function; there are no capturing
closures. See [references/objective-k.md](references/objective-k.md).

## Objective-K + Socam Bindings

Import the adapter after the Wayland adapter and run its loops (not
`wlRun`/`kappRun`) so text handlers read the current session copy:

```krypton
import "socam/wayland_adapter.k"
import "socam/objk_adapter.k"
import "k:objk_runtime"

let sess = okSessionNew(runtime, registry)          // registry = okKAttachmentRegistry(16)
sess = okSessionAttachKApp(sess, app, winIdx, 3001) // window token, tag = winIdx
sess = okSessionAttachView(sess, 1, okKResourceControl(), 4001, 1) // owned view token
sess = okSessionOnTextChange(sess, model, "text", 2)   // view 2 edits -> model.text
sess = okSessionBindText(sess, model, "status", 3)     // model.status -> view 3
sess = okSessionConnect(sess, model, "increment", 0, 1) // header click -> increment()
sess = okSessionRunKApp(sess, funcptr(onAppEvent))
sess = okSessionClose(sess)                            // disconnect, cancel, dispose, close
```

Reference fixture: `socam/src/examples/objk_counter.k` (`--smoke` verifies
live under weston). Rules:

- Model text fields must be created with `doKText` before binding.
- Derived state (e.g. a status string) is recomputed by a model method or
  `doKObserve` on the source field; bind the derived field with
  `okSessionBindText`.
- Callbacks update the adapter's registered session copy (Krypton structs
  are values). Fetch it with `okSessionLatest(sess)` in handlers/loops
  that read view state outside the adapter loops.
- `okSessionClose` is ordered and idempotent: actions disconnected,
  subscriptions cancelled, window attachments disposed exactly once
  (borrowed ones never dispose), then the window closes.
- Thread confinement: one active adapter session per UI thread; libobjk
  arenas can be tagged with `okKBindThread(rt, tag)`.

## Package And Launch

```sh
# Scaffold a bundle; the binary must already be built.
klaunch new Hello org.kryptos.hello hello ./out --binary /tmp/app
klaunch validate ./out/Hello.kapp
klaunch run --foreground ./out/Hello.kapp      # debug: attached stdio
klaunch install ./out/Hello.kapp --system      # -> /kapsules/Hello.kapp
klaunch desktop ./out/Hello.kapp --system      # app-menu entry

# Single-file installer: tar.zst with kip.meta + kapsules/Hello.kapp
klaunch pack ./out/Hello.kapp ./Hello-1.0.kip
klaunch install ./Hello-1.0.kip --system
```

Manifest rules: `id` must start with `org.kryptos.`, `exec` is one file name
under `Exec/`, and `icon` is relative to the bundle root. System bundles live
in `/kapsules`; user bundles in `~/.kapsules`. `klaunch run` sets
`KAPSULE_ID` and `KAPP_BUNDLE`, detaches with `setsid`, and logs to
`/tmp/kryptos-kapp.log` unless `--foreground` is used. `.kip` is the
user-facing installer; `.kpkg` remains kppm-internal. See
[references/packaging.md](references/packaging.md).

## Runtime Checklist

- Wayland only. There is no X11 fallback; a missing `WAYLAND_DISPLAY` or
  `XDG_RUNTIME_DIR` means the app cannot connect.
- From a plain tty, adopt the running session with
  `. /etc/profile.d/kryptos-session.sh`, or set
  `XDG_RUNTIME_DIR=/run/user/0` and the live `WAYLAND_DISPLAY`.
- Socam returns new handles. Reassign every `wl*`/`kapp*` result; do not keep
  an old `session` or `app` after a call that returns one.
- `wlShow` is a no-op; the window is mapped when `wlWindow` creates it.
- Socam v0 has no button, checkbox, slider, or menu widget. Compose boxes,
  glass boxes, and text fields, and route pointer events through the responder
  chain or your own hit testing.
- Plain Socam apps use `wlRun`/`kappRun` (both render). Objective-K apps
  use `okSessionRunWl`/`okSessionRunKApp`. Do not nest loops.
- Paint path (fixed): `createView` damages new views and initializes glass
  lists; `_wlPaint` uses extracted pixel buffers + `fb*` helpers;
  `wlWindow` acks the initial xdg configure before any attach. Function
  pointers must be stored raw (`toInt(funcptr)` yields 0) and in top-level
  win fields (`o<idx>`/`r<idx>`), not nested rec structs. See
  [references/socam.md](references/socam.md).
- KapsuleUI BGRA is not `k:kapsuleui/compositor` RGBA. Blit BGRA into the choc
  surface buffer with `blitBGRA`, then upload/attach with
  `win = chocPresent(win)` (`chocPresentDamage` does not upload buffer pixels).
- Krypton integer literals top out at `0x7EFFFFFF`. Never write `0xFF000000` or
  `0xFF202020`; use `0x00RRGGBB` (or alpha `<= 0x7E`) for packed BGRA ints and
  `colorRGB(r, g, b)` comma-strings for `k:kapsuleui/compositor`.
- Objective-K fields remember their ownership policy. First write decides:
  `doKSet` (plain), `doKOwn` (retained), `doKWeak`, or `doKText` (retained
  text). A later different write is an error.
- `doKSet` accepts integers in the ±1e9 range, not arbitrary 64-bit values.
  Use `doKText` for text handles and `doKOwn` for object handles.
- `--kbi` is not part of the KryptOS app build. Do not add it to fix a Linux
  app; KapsuleUI's macOS `--kbi`+libobjc crash is a different platform issue.
- Native scripting: `kr script.ks` / `kr -c 'code'` / `kr -` compile to
  native ELF and exec (args forwarded, exit codes preserved, content-hash
  compile cache; `KR_NO_CACHE=1` disables). Top-level code auto-wraps in
  `just run { }`. Use `k:script` (`scFlag/scOpt/scRun/scMustRun/scDie/
  scReadText/scStdinAll/...`) for args/env/process/file/stdin scripting.
  See [toolchain.md](references/toolchain.md) "Native Scripting".

## References

| Task | Reference |
| --- | --- |
| Exact Socam call words, KApp/KEvent loop, resize/damage/IME limits | [socam.md](references/socam.md) |
| KapsuleUI BGRA API, `k:choc_linux` bridge, known gaps | [kapsuleui.md](references/kapsuleui.md) |
| libobjk classes, protocols, ownership, observers, tests | [objective-k.md](references/objective-k.md) |
| `.kapp`, `.kapsule`, `klaunch`, `.kip`, install roots | [packaging.md](references/packaging.md) |
| Toolchain layout, imports, arch builds, session env, verification | [toolchain.md](references/toolchain.md) |
| Canonical dark color palette (cipher navy/cyan/bronze), theme mapping | [palette.md](references/palette.md) |

## Verify

Compile checks prove syntax and import resolution, not runtime behavior.

```sh
kcc --version
file /usr/local/krypton/bootstrap/kcc_seed_linux_aarch64
file /usr/bin/kcc
klaunch validate /kapsules/SocamDemo.kapp
klaunch run --foreground /kapsules/SocamDemo.kapp

/usr/bin/socam-demo             # headless Socam core smoke
/usr/bin/socam-kapp-demo --smoke  # window registry, needs Wayland
/usr/bin/kapsuleui-demo           # headless frame/render smoke
/usr/bin/kapsuleui-test           # KapsuleUI window/event/render smoke
```

For libobjk, use the installed source tests:

```sh
bash /usr/local/krypton/examples/libobjk/tests/check-linux.sh /usr/local/krypton
```

Report compile, link, headless test, and on-screen Wayland checks separately.
A window that opens does not prove text input, IME, resize, responder routing,
Dock identity, or `.kip` installation.

## Communication

Use the `caveman` companion skill when requested or configured. If it is
unavailable, keep prose terse but never compress code, paths, exact errors,
security warnings, or required verification steps.

## KASH and kst (locked shell entry points)

**KASH** (Krypton Atomic Shell) is locked as the Kryptos system shell:
a sealed, install-first kapsule installed at `/kapsules/kash`; scripts
run under it with `#!/kapsules/kash`. Test/runner scripts use the **kst**
runner, `#!/kapsules/kst`. Naming: `KASH` all-caps in prose, lowercase
`kash`/`kst` only in paths; kapsules live under
`/kapsules/<lowercase-name>` and are sealed before first run.
Stewardship: Krypton Foundation. KASH is hidden and unlisted until
Brian approves release — do not deploy, link, or announce it before
then. Extension is never trusted: kind is decided by content/manifest,
not suffix (see `references/packaging.md`).
