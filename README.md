# Klang skill

Agent guidance for **released macOS arm64 Krypton 2.4.9**, with a separate
**KryptOS Linux application** skill. This package does not install the compiler.

Portable skill package for coding agents. It teaches an agent how to write,
run, and debug Krypton (`.k` / `.ks`) programs without rediscovering the
language, CLI, and common failures every session.

macOS 2.4.9 ships the Objective-K/AppKit table, selection, keyboard, live-field,
column/action, image/menu/frame, lifecycle and text-snapshot APIs described here.
The macOS skill also covers native ABI boundaries, source/install-root selection,
process capture, K-owned models, bundles and release verification. The
`kryptos` companion covers the KryptOS Linux stack: Wayland-only static
ELF, Socam `wl*`/`kapp*`, KapsuleUI, libobjk, `.kapp`/`.kip`, the locked KASH/kst sealed shell entry
points, and seed→IR→
`elf_host` builds. Future checkout changes still need capability checks;
macOS/Linux/Windows parity is not implied.

## Contents

```text
klang-skill/
├── install.sh              # global/project installer (both skills)
├── README.md
├── krypton/
│   ├── SKILL.md            # macOS/language overview
│   ├── agents/
│   │   └── openai.yaml     # Codex metadata
│   └── references/
│       ├── macos.md
│       ├── macos-ffi.md
│       ├── macos-release.md
│       ├── language.md
│       ├── cli.md
│       ├── stdlib.md
│       ├── objective-k.md
│       ├── appkit-controls.md
│       ├── platforms.md
│       ├── troubleshooting.md
│       └── caveman-fallback.md
└── kryptos/
    ├── SKILL.md            # KryptOS app entry point
    ├── agents/
    │   └── openai.yaml
    ├── assets/
    │   ├── kapsuleui-window.k
    │   ├── socam-single-window.k
    │   └── socam-kapp.k
    └── references/
        ├── socam.md
        ├── kapsuleui.md
        ├── objective-k.md
        ├── packaging.md
        └── toolchain.md
```

`SKILL.md` is intentionally short. Detailed material lives in `references/`
and is loaded only when needed. `krypton/references/objective-k.md` is the deep
dive for macOS native apps, AppKit tables and events, the K-owned runtime, and
the Windows backend differences. `kryptos/references/` is the Linux app
runtime: Socam, KapsuleUI, libobjk, `.kapp` packaging, and the KryptOS toolchain.

`krypton/assets/macos/` holds data, model, Foundation, process and native-app
examples. From this repository, test against a chosen source or release root:

```sh
KRYPTON_ROOT=/absolute/path/to/krypton bash krypton/scripts/check-macos.sh
```

Add `--bundle` for an ad-hoc bundle check when the root contains the bundler
source. The default test compiles but does not launch the GUI; real interaction
is a separate check. The runner does not install/upgrade the compiler or publish
anything. See `krypton/references/macos.md` for pkg and Homebrew root selection.

## Install

The installer installs both `krypton` and `kryptos`.

```bash
# Global: OpenCode, Claude Code, Codex, Freebuff
./install.sh

# Project-local
./install.sh --project .

# Copy instead of symlink
./install.sh --copy

# Include caveman for every agent (auto-detect local caveman source)
./install.sh --with-caveman

# Remove both skills
./install.sh --uninstall
```

The installer symlinks by default, so editing this directory updates every
agent. Use `--copy` for a self-contained install.

## Agent discovery paths

| Agent | Global skills directory | Project skills directory |
|---|---|---|
| OpenCode | `~/.config/opencode/skills` | `.opencode/skills` |
| Claude Code | `~/.claude/skills` | `.claude/skills` |
| Codex | `~/.codex/skills` | `.codex/skills` |
| Freebuff / Codebuff | `~/.agents/skills` | `.agents/skills` |

Each contains `krypton/` and `kryptos/`. OpenCode and Freebuff also read
the compatibility paths, so a single `~/.agents/skills` tree can serve both
when configured that way.

## Caveman pairing

The Krypton skill is designed to run with the `caveman` skill. `SKILL.md`
instructs the agent to load `caveman` first and provides a fallback style
guide if it is unavailable.

Auto mode installs caveman only for OpenCode and Freebuff. Claude Code and
Codex normally already have caveman as a plugin. Use `--with-caveman` to add
a skill copy everywhere.

## Invoke

```text
use the krypton skill          # macOS / language / compiler
use the kryptos skill          # KryptOS Linux apps

@krypton
/skill:krypton
$krypton

@kryptos
/skill:kryptos
$kryptos
```

Exact syntax depends on the agent. Restart or reload after installing.

## Maintenance

- Keep each `SKILL.md` under a few hundred lines.
- Add macOS failure modes to `krypton/references/troubleshooting.md`.
- Add KryptOS failures to the matching `kryptos/references/` page.
- Add new stdlib modules to `krypton/references/stdlib.md` only after testing.
- Re-test capabilities against both the source checkout and an unpacked release
  with `KRYPTON_ROOT` pinned. Keep fixed 2.4.9 issues separate from older notes.
- Keep macOS AppKit and KryptOS Socam/KapsuleUI paths separate; do not copy
  `k:okui` callbacks into Linux docs or Linux `wl*` calls into macOS docs.
- Do not claim full platform/ABI/security coverage from compiling a window.
