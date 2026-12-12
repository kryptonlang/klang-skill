# Socam On KryptOS

Socam's Linux adapter is the app-facing UI layer used by KryptOS. It mirrors
the AppKit adapter's shape (`wlWindow`, `wlAddBox`, `wlRun`) but is built on
`k:wayland` + `k:choc_linux` + `k:kapsuleui/compositor`, not Cocoa.

Source paths:

- `socam/src/socam/wayland_adapter.k` — adapter, KApp/KEvent
- `socam/src/socam/kevent.k` — event accessors and modifier bits
- `socam/src/socam/view.k` — scene, damage, hit testing, responder chain
- `socam/src/socam/scheduler.k` — single-flight frame scheduler
- `socam/src/examples/kapp_two_windows.k` — two-window demo
- `socam/src/examples/objk_wayland_probe.k` — text field → libobjk model
- `socam/src/socam/objk_adapter.k` — `okSession*` libobjk bindings + adapter run loops
- `socam/src/examples/objk_counter.k` — full fixture (model/action/binding/close, `--smoke`)
- `socam/src/tests/test_objk_adapter.k` — headless adapter integration test
- Installed: `/usr/local/krypton/socam/*.k`

Do not use `socam/appkit_adapter.k`, `k:choc_macos`, or `k:cocoa` here.

## Single-Window API

Every mutating call returns a new session. Reassign it.

| Call | Returns / meaning |
| --- | --- |
| `wlWindow(title, w, h)` | Session with `win`, `rootIdx`; creates and maps the surface |
| `wlAddBox(s, parentIdx, x, y, w, h, color, mask, tag)` | Session; adds a filled box |
| `wlAddGlassBox(s, parentIdx, x, y, w, h, color, tint, alpha, radius, tag)` | Session; glass card. `color` is stored but the glass path paints `tint`; `alpha` 0–255, `radius` logical px |
| `wlAddTextField(s, parentIdx, x, y, w, h, tag)` | Session; editable text field |
| `wlSetFrame(s, idx, rect)` | Session; moves/resizes a view and enqueues damage, then renders |
| `wlInvalidate(s, idx, localRect)` | Session; adds damage and renders |
| `wlTextFieldOnChange(s, idx, funcptr)` | Session; callback receives the view index |
| `wlTextFieldValue(s, idx)` | Text currently in that field |
| `wlSetTextFieldValue(s, idx, value)` | Session; replaces the field text and renders |
| `wlSetScale(s, scale)` | Session; integer backing scale, default 1 |
| `wlShow(s)` | Session; no-op, the window is mapped on creation |
| `wlQuit(s)` | Session; marks closed and cancels the scheduler |
| `wlRun(s)` | Blocks until close/quit; pumps input, resize, text, and repaint |

Colors are Socam `0xRRGGBB` integers. Geometry is top-left origin, +y down.
`mask` uses the adapter's subset of autoresizing bits:

```krypton
let WL_MASK_FIXED    = 0
let WL_MASK_FLEX_W   = 2
let WL_MASK_FLEX_TOP = 8
let WL_MASK_FLEX_H   = 16
```

`wlAddTextField` uses `WL_MASK_FLEX_W + WL_MASK_FLEX_TOP` internally. The full
Socam layout module also has MinX/MaxX/MinY/MaxY bits, but this adapter exposes
only the four constants above.

### Paint and scene behavior (fixed in current source)

Earlier v0 revisions had four paint bugs; all are fixed in current
`socam/view.k` + `socam/wayland_adapter.k` (verified live on AArch64 under
weston, including multiple presents per window):

1. **Adding views enqueues damage.** `createView` now appends the new view's
   absolute rect to `scene.dmg`, so `wlRenderFrame` paints new views without
   an explicit invalidate. An explicit `wlInvalidate` after building the
   tree is still harmless.
2. **Glass comma-lists grow per view.** `createView` appends `0` to `glass`,
   `gtint`, `galpha`, and `gradius`, so `viewSetGlass(scene, idx, ...)` writes
   element `idx` correctly and `viewGlass(scene, idx)` reads back `1`.
3. **Paint uses `fb*` on the extracted pixel buffer.** `_wlPaint` extracts
   `px = surfaceBuffer(surf)` once and uses `fbClear` / clamped
   `fbFillRect` / `fbShadowRect` / `fbBlendRoundRect` with `0xRRGGBB` int
   colors. It does not call `k:kapsuleui/compositor` fill/clear with the nested
   `win.kapsule` struct (which faults on the ELF backends) and does not pass
   integer colors where `"r,g,b,a"` strings are expected.
4. **Present uploads pixels.** `wlRenderFrame` calls `chocPresent(win)`
   (memfd copy + `wl_shm` attach + commit), not `chocPresentDamage` (which
   only emits damage+commit and leaves the old buffer on screen).
   `wlWindow` pumps once at creation to ack the initial
   `xdg_surface.configure` — attaching a buffer before that ack is a fatal
   protocol error (`xdg_surface has never been configured`).

Function-pointer storage rule (also fixed): store raw `funcptr` values
(`toInt(funcptr)` yields 0) in top-level win fields — `o<idx>` for text
onchange, `r<idx>` for responders — never only in nested rec structs
(nested serialization corrupts them).

Building the tree and entering `wlRun` paints the first frame:

```krypton
let s = wlWindow("Hello", 480, 260)
s = wlAddGlassBox(s, 0, 24, 24, 320, 72, 0x2a3240, 0x2a3240, 210, 12, "card")
s = wlAddTextField(s, 0, 24, 120, 320, 36, "name")
s = wlInvalidate(s, 0, Rect(0, 0, 480, 260))
s = wlRun(s)
```

## Text Input

`k:choc_linux` deliberately does **not** create a `zwp_text_input_v3`
object: Hyprland silently refuses `get_text_input_v3` for raw-wire clients
(verified empirically — subsequent calls fail with invalid object), so
typing uses the `wl_keyboard` ASCII fallback as the primary (only) route:

- `wl_keyboard.key` wire layout is `(serial, time, key, state)`; keycodes
  are Linux evdev codes mapped by `_chocKeyChar` (letters/digits/punct,
  numpad). Shift comes from the tracked `wl_keyboard.modifiers` depressed
  mask bit 0, Caps Lock from the locked mask bit 1.
- Mapped characters (including `\n`-less single-line editing) accumulate in
  `win.lastText`. Backspace (evdev 14) yields the charCode-8 sentinel,
  which `_wlAppendText` interprets as delete-last-char. Return/Enter yields
  `""` (single-line fields).
- Pointer wire layout: `wl_pointer.motion` is opcode 2
  `(time, x, y wl_fixed)`, `wl_pointer.button` is opcode 3
  `(serial, time, button, state)`. Press+release in one pump batch keeps
  the pending press (press-priority single-slot delivery).
- No IME/preedit/composition: ASCII only. Apps needing real IME text must
  wait for a working text-input-v3 path.

Loop authors: `kappNextEvent` clears the consumed event fields in its own
app copy and returns them via `ev.session` — run loops must adopt it
(`kappSetSession(app, i, getField(ev, "session"))`, as `kappRun` and
`okSessionRunKApp` do) or the same event re-dispatches every iteration.

`wlRun` behavior:

1. Pump events.
2. Resize the root with `sceneResize` when the xdg configure changed `w/h`.
3. If text arrived, append it to the focused text-field record and call that
   field's `onchange` handler with the view index.
4. Hit-test the pointer to choose `focusIdx`.
5. Paint and commit if damage is pending.

The handler is a named function with this signature:

```krypton
func onName(idx) {
    print("field " + toStr(idx) + " changed")
    emit 0
}
```

There is no native control object. The session's `win` struct stores a
per-index record (`kind`, `text`, `color`, `textColor`, `onchange`) under
`v<idx>`. `wlTextFieldValue(session, idx)` reads it.

Typed ASCII text appends to the existing field value (backspace deletes
the last character). There is no selection, cursor editing, clipboard, or
undo in the v0 adapter.

## KApp: Multiple Windows

KApp is the app singleton shape: identity, window registry, active window,
event pump, responder chain, and KEvent.

```krypton
let app = kappNewApp("org.kryptos.demo", "Demo")
let r = kappAddWindow(app, "Demo One", 420, 240)
app = getField(r, "app")
let idx = getField(r, "idx")
let s = getField(r, "session")

s = wlAddGlassBox(s, 0, 16, 16, 200, 40, 0x2a3240, 0x2a3240, 180, 10, "title")
s = wlInvalidate(s, 0, Rect(0, 0, 420, 240))
app = kappSetSession(app, idx, s)
```

`kappAddWindow` returns `{ app, session, idx }`. It also sets the xdg
`app_id` to the id passed to `kappNewApp` and commits the surface. That id is
what the KryptOS Dock and global-menu integration match.

### Sessions are values

A session is a Krypton struct. `wlAddBox`, `wlTextFieldOnChange`,
`wlSetFrame`, `kappSetResponder`, and the other `wl*` calls return the updated
session; the app's copy is stale until you store it:

```krypton
s = wlAddBox(s, 0, 16, 16, 200, 40, 0x32402a, 0, "panel")
s = kappSetResponder(s, 1, funcptr(onView))
app = kappSetSession(app, idx, s)
```

Do not do `wlAddBox(s, ...)` and then pass the old `s` to `kappSetSession`.

### KApp API

| Call | Meaning |
| --- | --- |
| `kappNewApp(appID, appName)` | App handle |
| `kappAddWindow(app, title, w, h)` | `{ app, session, idx }` |
| `kappSetSession(app, idx, session)` | Store the latest session |
| `kappSession(app, idx)` | Current session |
| `kappCount(app)` / `kappClosed(app, idx)` / `kappAnyOpen(app)` | Registry queries |
| `kappSetResponder(session, idx, funcptr)` | Attach handler to a view; walks up parents |
| `kappResponderFor(session, idx)` | Nearest registered responder or 0 |
| `kappPump(app)` | Pump every open window once |
| `kappNextEvent(app, idx)` | Consume one event for one window, or 0 |
| `kappApplyText(app, ev)` | Append `ev.text` to the target field and render |
| `kappDispatch(app, ev, appHandler)` | Responder first, then app handler |
| `kappQuit(app)` / `kappCloseWindow(app, idx)` | Request quit / close one window |
| `kappRun(app, appHandler)` | Blocking loop; input only |
| `kappIdentity(app)` / `kappName(app)` | Bundle id / display name |

`kappDispatch` action codes returned by a handler:

| Return | Effect |
| --- | --- |
| `0` | Continue; app handler runs if the responder returned 0 |
| `1` | Quit the app |
| `2` | Close the window that produced the event |

The responder chain is view → parent → … → root. `kappDispatch` tries the
nearest registered responder for `ev.target`, then the app handler.

### KApp rendering

`kappPump` pumps Wayland events, updates focus, and applies configure
resizes (see below), but it does not paint. `kappRun` renders every open
window each iteration (via `wlRenderFrame`), applies text (firing the
field's onchange handler), dispatches input, and closes on Escape — plain
`wlAddBox` content is painted. Custom `kappPump` loops must call
`wlRenderFrame` themselves. Objective-K apps should use
`okSessionRunKApp` from `socam/objk_adapter.k`, which sources sessions from
the adapter registration each iteration (see the libobjk section below).

For a custom-loop KApp app, drive the loop yourself:

```krypton
func onApp(ev) {
    emit 0
}

just run {
    let app = kappNewApp("org.kryptos.demo", "Demo")
    let r = kappAddWindow(app, "Demo", 420, 240)
    app = getField(r, "app")
    let idx = getField(r, "idx")
    let s = getField(r, "session")
    s = wlAddBox(s, 0, 16, 16, 200, 40, 0x32402a, 0, "panel")
    s = wlInvalidate(s, 0, Rect(0, 0, 420, 240))
    app = kappSetSession(app, idx, s)

    while kappAnyOpen(app) == 1 && getField(app, "quit") != 1 {
        app = kappPump(app)
        let i = 0
        while i < kappCount(app) {
            if kappClosed(app, i) == 0 {
                let session = kappSession(app, i)
                session = wlRenderFrame(session)
                app = kappSetSession(app, i, session)

                let ev = kappNextEvent(app, i)
                if ev != 0 {
                    if getField(ev, "type") == "text" {
                        app = kappApplyText(app, ev)
                        ev = setField(ev, "session", kappSession(app, i))
                    }
                    app = kappDispatch(app, ev, funcptr(onApp))
                }
            }
            i += 1
        }
        if kappAnyOpen(app) == 1 { sleepUs(0, 8000) }
    }
}
```

This matches `kappRun`'s order (pump → render → dispatch). Prefer `kappRun`
unless you need the interception points.

### KApp resize

`kappPump` applies configure resizes: when `win.w`/`win.h` differ from the
root frame (compositor configure in `chocPumpEvents`), it calls
`sceneResize` so springs layout and damage follow — same as `wlRun`.
There is still no configure callback; polling in the pump is the mechanism.

## KEvent

`kappNextEvent` returns a struct with these fields:

| Field | Meaning |
| --- | --- |
| `type` | `"key"`, `"text"`, `"button"`, or `"touch"` |
| `session` | Session that produced it |
| `win` | Window index |
| `target` | Hit-tested view index |
| `key` | Wayland keycode (Escape = 1) |
| `mods` | Wayland modifier bitmask |
| `text` | Committed text for `"text"` |
| `x`, `y` | Pointer/touch position |
| `button` | Button code, or touch: `1` down, `2` up |
| `state` | Key/button state, or touch id |

`kevent.k` adds read-only helpers:

```krypton
keventType(e)      keventTarget(e)    keventKey(e)      keventMods(e)
keventText(e)      keventX(e)         keventY(e)        keventButton(e)
keventState(e)     keventSession(e)
keventIsKey(e)     keventIsText(e)    keventIsButton(e)
keventHasMod(e, KEV_SHIFT)
```

Modifier bits (Wayland `wl_keyboard.modifiers`):

```krypton
KEV_SHIFT = 1
KEV_CTRL  = 4
KEV_ALT   = 8
KEV_SUPER = 64
```

`kappRun` treats Escape (`key == 1`, `state == 1`) as a window-close request
after dispatching it. Closing the last window ends the run. `kappQuit` ends the
whole app.

Only one event per window is consumed per `kappNextEvent` call. The priority
is touch, then text, then key, then button. High-rate input can lag if the loop
sleeps or renders slowly; the v0 loop sleeps 8 ms per pass.

## Layout, Damage, And Commit

The scene is the source of truth; the Wayland surface is just the target.

- `sceneResize` resizes the root and lays out children with springs/struts.
- `viewSetFrame` writes a superview-relative frame and damages old + new.
- `wlInvalidate` damages a local rect and renders.
- `wlRenderFrame` folds `scene.dmg` into the scheduler, paints **every**
  registered view when a frame is due, uploads the full buffer with
  `chocPresent`, and commits synchronously. It is not incremental painting.
- `schedCancel` on close is terminal; late frame callbacks are no-ops.
- The v1 async frame-callback flow is not implemented. Do not assume a
  frame callback or vsync throttling; the loop sleeps explicitly.

Scale is an integer backing scale. `scale > 1` scales rects and damage, but
text drawing is still done with logical coordinates; treat scale 1 as the
tested path.

## Text Field + libobjk (manual pattern)

Prefer `socam/objk_adapter.k` (`okSessionOnTextChange` /
`okSessionBindText` / `okSessionConnect` / `okSessionRunKApp`) for new code.
The manual pattern below still works for single-window `wlRun` apps: the
action callback only receives the view index, so keep the session and model
in file-level bindings — but note `wlRun` threads its own session copy, so
read the field value via the *current* session your loop hands you, or use
the adapter loop which sources the registered copy each iteration:

```krypton
import "socam/geometry.k"
import "socam/wayland_adapter.k"
import "k:objk_runtime"

let gSession = ""
let gRuntime = ""
let gModel = 0

func onName(idx) {
    let value = wlTextFieldValue(gSession, idx)
    doKText(gRuntime, gModel, "name", okKText(gRuntime, value))
    doKSet(gRuntime, gModel, "edits", okKGet(gRuntime, gModel, "edits") + 1)
    emit 0
}

just run {
    gRuntime = okKRuntime(65536)
    let klass = okKClass(gRuntime, "Model", 0)
    doKRegister(gRuntime, klass)
    gModel = okKNew(gRuntime, klass)
    doKText(gRuntime, gModel, "name", okKText(gRuntime, ""))
    doKSet(gRuntime, gModel, "edits", 0)

    let s = wlWindow("Model", 420, 220)
    s = wlAddTextField(s, 0, 24, 80, 320, 36, "name")
    s = wlTextFieldOnChange(s, 1, funcptr(onName))
    s = wlInvalidate(s, 0, Rect(0, 0, 420, 220))
    gSession = s
    s = wlRun(s)

    doKRelease(gRuntime, gModel)
}
```

View indices: root is 0, the text field is 1. The callback receives `1`.
`doKText` retains the text; release any handle you created separately.

## Limits

Socam v0 is a small AppKit-shaped layer, not a complete widget toolkit:

- No buttons, checkboxes, sliders, tables, scroll views, or menus.
- No native view objects; the adapter keeps a per-window registry keyed by
  view index.
- No selection, cursor movement, clipboard, drag/drop, or undo in text fields.
- Text input is ASCII-only (`wl_keyboard` fallback); no IME composition/preedit.
- One scheduler per surface; synchronous commits only.
- Custom `kappPump` loops must render themselves (`kappRun` and the ObjK
  adapter loop already do); resize is polled in the pump, no configure callback.
- `wlShow` is a no-op; closing a window is not app quit unless KApp says so.
- No global menu implementation in the adapter. The separate `socam/kmenu.k`
  writes `$XDG_RUNTIME_DIR/kryptos-menu/<app-id>.json` for the Quickshell bar.
- No accessibility, sandbox, or multi-seat support claim.

Verify the installed revision before relying on any of this. The adapter and
KApp code are still moving.
