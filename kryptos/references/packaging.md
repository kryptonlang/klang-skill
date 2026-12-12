# Packaging KryptOS Apps

KryptOS uses `.kapp` directories and `.kip` installers. This is intentionally
not macOS `.app`/plist and not a shared-library bundle.

## `.kapp` Layout

```text
Hello.kapp/
  .kapsule                # flat key = value manifest
  Exec/hello              # static Krypton ELF named by exec
  Data/                   # icons and data
  Modules/                # Krypton source modules (not .so/.dylib)
  Extensions/             # optional .k plugin bundles
```

`.kapsule` is one `key = value` per line; `#` starts a comment.

```ini
name = Hello
id = org.kryptos.hello
exec = hello
version = 1.0
icon = Data/hello.png
comment = Demo bundle
terminal = 0
wmclass = org.kryptos.hello
```

Rules enforced by `kappValidate`:

- `id` must start with `org.kryptos.`.
- `name` and `id` are required.
- `exec` is required and must be a single file name under `Exec/`.
- `icon`, when present, is relative to the bundle root.
- `version`, `comment`, `terminal`, and `wmclass` are optional.

There are no dylibs. `Modules/` contains Krypton source for build-time use;
the executable is statically linked. Bundle "frameworks" are source imports
under `/usr/local/krypton`, not runtime-loaded libraries.

## `klaunch`

```sh
klaunch info PATH
klaunch validate PATH...
klaunch run [--foreground] PATH [args...]
klaunch list [ROOT]
klaunch find ID [ROOTS]
klaunch install SRC [--system]      # .kapp or .kip
klaunch desktop PATH [--system]
klaunch pack SRC [OUT.kip]
klaunch new NAME ID EXEC OUT [--binary PATH]
klaunch version
```

Create, validate, run:

```sh
klaunch new Hello org.kryptos.hello hello ./out --binary /tmp/hello
klaunch validate ./out/Hello.kapp
klaunch run --foreground ./out/Hello.kapp
```

`new` scaffolds `Exec/`, `Data/`, `Modules/`, and `Extensions/`, writes a
minimal `.kapsule`, and copies the binary when `--binary` is given.

`run` validates the bundle, sets `KAPSULE_ID` and `KAPP_BUNDLE`, and either:

- `--foreground`: runs attached and propagates the exit code, or
- default: runs `setsid ... >>/tmp/kryptos-kapp.log 2>&1 &`.

Use `--foreground` for debugging. A detached app's output is in
`/tmp/kryptos-kapp.log`. `klaunch run` does not set `KRYPTON_ROOT`; the
executable is already built and static.

## Install Roots

| Root | Scope |
| --- | --- |
| `/kapsules` | System bundles |
| `~/.kapsules` | User bundles |

`klaunch install ./Hello.kapp --system` copies the bundle to
`/kapsules/Hello.kapp`, then calls `klaunch desktop` for the system menu.
Without `--system`, it installs under `~/.kapsules` and writes the user desktop
entry. Existing destinations are removed before the copy.

The desktop entry is written to `/usr/share/applications` (system) or
`~/.local/share/applications` (user) as `<id>.desktop`:

```ini
[Desktop Entry]
Type=Application
Name=Hello
Comment=Demo bundle
Exec=klaunch run "/kapsules/Hello.kapp"
StartupWMClass=org.kryptos.hello
Icon=/kapsules/Hello.kapp/Data/hello.png
Terminal=false
Categories=Utility;
```

`StartupWMClass` uses `wmclass` when present, otherwise `id`. In this revision
`klaunch desktop` writes `Terminal=false` regardless of the manifest's
`terminal` key. Verify before relying on terminal-app behavior.

Cortex treats a `.kapp` as opaque and launches it through `klaunch run`.
`ayo install FILE.kip` installs transactionally and records the bundle for
`ayo list`, `ayo kapps`, and `ayo remove`.

## `.kip` Installer

A `.kip` is a single tar.zst:

```text
kip.meta
kapsules/Hello.kapp/...
```

`kip.meta`:

```ini
name = Hello
version = 1.0
type = kapp
id = org.kryptos.hello
exec = hello
```

Create and install:

```sh
klaunch pack ./out/Hello.kapp ./Hello-1.0.kip
klaunch install ./Hello-1.0.kip --system
# or, with the package manager:
ayo install ./Hello-1.0.kip
ayo install https://example.org/Hello-1.0.kip
```

`klaunch install` extracts the archive, validates `kip.meta` (`type` must be
`kapp`), finds the `.kapp` payload under `kapsules/`, and copies each bundle.
It is the kapp-only path and does not use the package database. `ayo` is the
transactional package path.

`.kip` is the user-facing download. `.kpkg` remains kppm-internal; do not
rename a `.kpkg` to `.kip` or treat them as interchangeable. There is no
signature verification in `klaunch pack`/`install`; validate the origin and
hash separately if that matters.

## Identity And Session

- Keep one bundle id (`org.kryptos.<name>`) across the manifest, desktop
  entry, and KApp `appID`.
- In Socam KApp, pass the same id to `kappNewApp`; KApp writes it as the
  Wayland `app_id`, which the Dock and global menu use.
- `wlWindow` alone derives an app id from the window title, not the bundle.
  Use KApp for correct desktop identity.
- `KAPSULE_ID` and `KAPP_BUNDLE` are available through `environ(...)` in the
  executable.
- The global menu integration reads
  `$XDG_RUNTIME_DIR/kryptos-menu/<app-id>.json` via `socam/kmenu.k`; it is
  separate from `.kapsule`.

## Packaging Checklist

1. Build a static ELF for the image architecture and verify with `file`.
2. Scaffold or write `.kapsule`; id starts with `org.kryptos.`.
3. Put the executable at `Exec/<exec>` and make it executable.
4. `klaunch validate` and `klaunch run --foreground`.
5. Install with `--system` or user scope; check the desktop entry.
6. Pack `.kip`, install into a clean root, validate, and run again.
7. Test the actual Wayland interaction separately: focus, text, IME, resize,
   close, and Dock identity.

## Failure Modes

| Symptom | Check |
| --- | --- |
| `not a directory` | Bundle path is wrong or not a `.kapp` directory |
| `manifest not found` | Missing `.kapsule` at bundle root |
| `id must start with org.kryptos.` | Fix manifest id |
| `exec ... not executable` | `Exec/<exec>` missing or not `0755` |
| App exits immediately | Run with `--foreground`; inspect stdio |
| Detached app seems silent | Read `/tmp/kryptos-kapp.log` |
| App has no window | Wayland env, compositor socket, `kappRun`/`wlRun` path |
| Dock shows wrong identity | Use KApp with the bundle id, not bare `wlWindow` |
| `.kip` rejected | `kip.meta` missing/type wrong, or no `kapsules/*.kapp` |
| Desktop entry launches nothing | `Exec=klaunch run ...`, path valid, klaunch on PATH |

## Naming rules and locked entry points

Required extensions: `.kapp` bundles, `.kip` installers, `.kapsule`
manifests, `.k` source, `.cfg` Kryptos config (standard). Config readers
dual-read `<name>.cfg` and the legacy name during transition.
**Extension is never trusted**: installers are detected by zstd magic
content, bundles by the presence of `.kapsule`, never by suffix — a
renamed `.kip` still installs and a text file named `.kip` is refused.

Locked sealed entry points (hidden/unlisted until Brian approves
release): **KASH** at `/kapsules/kash` (shebang `#!/kapsules/kash`,
becomes the Kryptos system shell very soon) and the **kst** runner at
`/kapsules/kst` (shebang `#!/kapsules/kst`). Naming: KASH all-caps in
prose, lowercase in paths, kapsules under `/kapsules/<lowercase-name>`,
sealed before first run. Stewardship: Krypton Foundation.
