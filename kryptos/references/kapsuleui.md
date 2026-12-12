# KapsuleUI On KryptOS

KapsuleUI is a small framebuffer/window kit. It is **not** the installed
KryptOS app framework; Socam is. Use KapsuleUI when you want direct pixel work,
a headless render test, or the low-level `k:choc_linux` surface contract.

Source paths:

- `kapsuleui/core/window.k` — 64-byte window handle + BGRA32 framebuffer
- `kapsuleui/core/render.k` — clipped `putPixel`/`fillRect`/`clearFrame`
- `kapsuleui/core/event.k` — packed Key/Mouse/Draw event bundle
- `kapsuleui/core/wayland.k` — BGRA→RGBA blit
- `kapsuleui/bin/kapsuleui_linux.k` — live Wayland demo
- `kapsuleui/bin/kapsuleui_demo.k` — headless demo
- `kapsuleui/tests/test_kapsuleui.k` — core smoke test
- Installed: `/usr/local/krypton/kapsuleui/core/*.k`
- KryptOS binaries: `/usr/bin/kapsuleui-demo`, `/usr/bin/kapsuleui-test`,
  `/usr/bin/kapsuleui-linux`

## Two Surfaces, Two Pixel Formats

This is the most common KapsuleUI mistake.

| Module | Format | Used by |
| --- | --- | --- |
| `k:kapsuleui/compositor` (`stdlib/kapsuleui/compositor.k`) | RGBA bytes `RR GG BB AA` in memory; color values are `"r,g,b,a"` comma-strings from `color(r,g,b,a)` / `colorRGB(r,g,b)` | `k:choc_linux` surface storage, `kapsuleui_linux` destination |
| `kapsuleui/core/window.k` + `render.k` | BGRA32 little-endian bytes `BB GG RR AA`; packed `a << 24 \| r << 16 \| g << 8 \| b` ints (`<= 0x7EFFFFFF`) | Direct KapsuleUI drawing, `kapsuleui_demo`, `test_kapsuleui`, `kapsuleui_linux` source |
| `k:wayland` framebuffer helpers (`fbFillRect`, `fbBlendRoundRect`, `fbDrawText`) | BGRA/XRGB bytes `BB GG RR 00`; packed 24-bit `0xRRGGBB` (`chocColor(r,g,b)`) ints | Raw Wayland / glass / text helpers |

`surfaceBuffer(chocWin.kapsule)` is an RGBA buffer. `windowFb(w)` from
`kapsuleui/core/window.k` is a BGRA buffer. Do not pass one to the other's
drawing functions.

The demo bridges them explicitly:

```krypton
blitBGRA(windowFb(w), dst, windowFrameBytes(w))
```

`src` is BGRA, `dst` is the choc/KapsuleUI surface RGBA buffer, `bytes` is the full
framebuffer size.

## Window API

`windowNew(x, y, width, height)` returns a `buf` handle, not a struct. Modules
cannot return structs across import boundaries, so the layout is qwords:

| Slot | Accessor | Meaning |
| --- | --- | --- |
| +0 | `windowX(w)` | x |
| +8 | `windowY(w)` | y |
| +16 | `windowWidth(w)` | width |
| +24 | `windowHeight(w)` | height |
| +32 | `windowFb(w)` | BGRA framebuffer `buf` |
| +40 | `windowStride(w)` | width × 4 |
| +48 | `windowDepth(w)` | 4 (BGRA32) |
| +56 | `windowId(w)` | 0 until presented |

Also:

```krypton
let x, y, w, h = windowBounds(win)
let bytes = windowFrameBytes(win)   // stride * height
```

`windowNew` allocates `width * height * 4` bytes. It does not create a Wayland
surface and does not present anything.

## Drawing API

Colors are packed BGRA: `a << 24 | r << 16 | g << 8 | b`.

```krypton
putPixel(w, px, py, bgra)
fillRect(w, x, y, width, height, bgra)
clearFrame(w, bgra)
frameBegin(arena)
scratch(arena, bytes)
```

All drawing is clipped to the window bounds; out-of-bounds pixels are no-ops.
`frameBegin` resets the KBI arena to slot 0; `scratch` allocates a frame-scoped
offset valid until the next `frameBegin`. It is not zeroed.

Packed examples (must stay `<= 0x7EFFFFFF` because the Krypton compiler rejects
integer literals above `0x7EFFFFFF`):

```krypton
let black     = 0x00000000
let white     = 0x00FFFFFF
let red       = 0x00FF0000   // 16711680
let green     = 0x0000FF00   // 65280
let blue      = 0x000000FF   // 255
let darkGray  = 0x00202020
```

Do **not** write `0xFF000000` or `0xFF202020`: `kcc` aborts with
`integer literal ... exceeds the native runtime limit (max 0x7EFFFFFF)`. If a
non-zero alpha byte is needed, keep `a <= 126` (`0x7E`). On Wayland,
`k:choc_linux` creates `wl_shm` buffers with format `1` (`WL_SHM_FORMAT_XRGB8888`),
so the compositor ignores the top byte.

## Direct Wayland Demo Flow

This is the shape of `kapsuleui/bin/kapsuleui_linux.k`. It uses `k:choc_linux` for
the surface/input/present boundary and KapsuleUI only for the framebuffer.

```krypton
import "k:choc_linux"
import "k:kapsuleui/compositor"
import "k:kbi_runtime"
import "kapsuleui/core/window.k"
import "kapsuleui/core/render.k"
import "kapsuleui/core/wayland.k"

just run {
    let arena = kbiRuntime(65536)
    let win = chocWindow(chocSharedApp(), "KapsuleUI", 320, 240)
    let w = windowNew(0, 0, 320, 240)
    let surface = getField(win, "kapsule")
    let dst = surfaceBuffer(surface)

    // Ack the initial xdg configure before presenting our frames.
    win = chocPumpEvents(win)

    let frame = 0
    while frame < 120 {
        frameBegin(arena)
        clearFrame(w, 0x00202020)
        fillRect(w, 20, 30, 120, 80, 16711680)
        fillRect(w, 180, 140, 100, 60, 65280)
        blitBGRA(windowFb(w), dst, windowFrameBytes(w))
        win = chocPresent(win)
        sleepUs(0, 16666)
        frame += 1
    }
    sockClose(getField(win, "fd"))
    print("kapsuleui-linux-ok")
}
```

`getField(win, "kapsule")` is the RGBA KapsuleUI surface; `windowFb(w)` is the
BGRA KapsuleUI framebuffer.

**`chocPresent` vs `chocPresentDamage` gotcha:** in `stdlib/choc_linux.k`,
`chocPresent(win)` allocates a `memfd`, copies `surfaceBuffer(surf)` into
the shared mapping, attaches a fresh `wl_buffer`, damages, and commits.
`chocPresentDamage(win, damageText)` only sends `wl_surface.damage_buffer` and
`wl_surface.commit` without copying `dst` into a `memfd` or attaching a buffer.
Always call `win = chocPresent(win)` (or set `dirty = 1` before
`chocPumpEvents(win)`) when new pixels in `dst` must be uploaded to the
compositor.

`k:choc_linux` owns the window handle. Every `chocPumpEvents`,
`chocPresentDamage`, and `chocSet*` call returns a possibly updated handle;
reassign it.

## `k:choc_linux` Low-Level Contract

`k:choc_linux` is a single-window MVP:

- `chocWindow(app, title, w, h)` connects to Wayland, binds
  `wl_compositor`, `wl_shm`, `xdg_wm_base`, and `wl_seat`; creates the surface,
  xdg surface, and toplevel; maps on create.
- `chocSharedApp()` returns a constant; there is one window at a time.
- `chocRun(win)` pumps until `chocQuit(win)`.
- `chocPumpEvents(win)` pumps one event batch and presents if `dirty`.
- `chocPresent(win)` copies the RGBA KapsuleUI surface into a fresh `wl_shm` buffer
  (`memfd` + `wl_shm_pool` + `wl_buffer` format 1), attaches, damages, and
  commits it.
- `chocPresentDamage(win, damageText)` only emits `wl_surface.damage_buffer`
  and `wl_surface.commit` (no buffer upload or attach); `damageText == ""`
  means full-surface damage.
- `chocSetTitle`, `chocSetScale`, `chocTextInputEnable/Disable`,
  `chocOnKey`, `chocOnPointer`, `chocOnText`.
- `chocShow`, `chocTransparentTitlebar`, `chocSetWindowMinSize` are no-ops for
  API parity.
- `chocClear`, `chocFillRect`, and `chocStrokeRect` forward to
  `k:kapsuleui/compositor`, which expects `"r,g,b,a"` comma-strings from
  `color(r,g,b,a)` / `colorRGB(r,g,b)`. `chocDrawText` forwards to
  `fbDrawText` in `k:wayland`, which expects a 24-bit integer `0xRRGGBB`
  (`chocColor(r,g,b)`).
- There are no controls. Fill rectangles and draw text are the primitives.

For multi-window apps, use Socam KApp, not multiple `chocWindow` calls.

## Build And Test

Headless source build:

```sh
export KRYPTON_ROOT=/usr/local/krypton
machine=$(uname -m)
case "$machine" in x86_64|amd64) arch=x86_64 ;; aarch64|arm64) arch=aarch64 ;; esac

seed="$KRYPTON_ROOT/bootstrap/kcc_seed_linux_$arch"
host="$KRYPTON_ROOT/compiler/linux_$arch/elf_host"

"$seed" --ir tests/test_kapsuleui.k > /tmp/test_kapsuleui.kir
"$host" /tmp/test_kapsuleui.kir /tmp/test_kapsuleui
/tmp/test_kapsuleui
```

On KryptOS the installed smoke binaries are simpler:

```sh
/usr/bin/kapsuleui-demo      # prints kapsuleui-headless-ok
/usr/bin/kapsuleui-test      # prints [PASS] kapsuleui ...
```

Live demo (needs a Wayland session):

```sh
/usr/bin/kapsuleui-linux
# or from source:
"$seed" --ir bin/kapsuleui_linux.k > /tmp/kapsuleui_linux.kir
"$host" /tmp/kapsuleui_linux.kir /tmp/kapsuleui_linux
WAYLAND_DISPLAY=wayland-1 /tmp/kapsuleui_linux
```

`tests/test_kapsuleui.k` is built with `--kbi` in the KapsuleUI README to exercise
the arena. KryptOS's `ch36-kapsuleui.sh` builds the same test without `--kbi`;
`k:kbi_runtime` works in the default ABI. `--kbi` is not required for the
KryptOS app path.

## Known Gaps

From the KapsuleUI README and source:

- Linux demo is v0: full-frame BGRA→RGBA copy uploaded with `chocPresent`
  (verified 120 frames under weston), no damage tracking, no text input,
  no resize/recreate handling, no ongoing event pump. It auto-exits
  after 120 frames.
- Event bridge covers Key/Mouse/Draw only; no timers, focus, or resize.
- On macOS, `--kbi` plus libobjc FFI crashes at process entry. The default ABI
  is clean. This is a macOS backend issue; it does not describe KryptOS.
- BGRA→backing-store blit on macOS is not wired; v1 uses a background color.
- KapsuleUI is not a widget toolkit. It has no buttons, layout, or text input.

Use Socam for an application window with text fields, focus, resize, IME, and
KApp identity.
