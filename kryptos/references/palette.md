# KryptOS Color Palette (canonical, dark mode)

The official KryptOS Linux palette from the Cipher design specification
(`assets/palette-map.png`). Dark mode only. New UI work — Hyprland,
Quickshell bar/widgets, installer (KInstall), SDDM, terminal schemes,
KApp/Socam demos — must use these colors. Tints listed as *derived* are
the only sanctioned additions (for schema slots the core seven don’t cover).

## Core palette

| Role | Name | Hex | RGB | Use |
|---|---|---|---|---|
| Base | Core Deep Navy / Cyber Slate | `#0B141B` | (11, 20, 27) | Primary background, shadow base |
| Plate | Deep Teal / Oxidized Patina | `#19383E` | (25, 56, 62) | Cipher background plates, weathered shadow, inactive borders |
| Neon accent | Electric Cyan / Cyber Glow | `#00D4FF` | (0, 212, 255) | Active borders, focus, energy glow, laser highlights |
| Secondary glow | Cyan Blue / Light Glow | `#0096C7` | (0, 150, 199) | Secondary aura, gradients, links |
| Metallic | Antique Bronze / Oxidized Gold | `#B8904D` | (184, 144, 77) | Outer frames, cipher panel highlights, top border |
| Metal | Tarnished Copper / Cipher Brass | `#7A5F34` | (122, 95, 52) | Core metal texture, engraved lettering, midtones |
| Text | Luminescent White / Core Glow | `#FFFFFF` | (255, 255, 255) | Text face, high-intensity highlights |

Tags from the spec map: **METALLIC** (bronze family), **NEON ACCENT**
(electric cyan), **BASE** (deep navy), **GLOW** (cyan blue → electric cyan).

## Derived tints in use (theme schema slots)

The Quickshell theme schema (`config/kryptos/themes/schema.json`) needs
more slots than the core seven. The `kryptos` theme
(`config/kryptos/themes/kryptos.json`, the default) fills them with tints
derived from the core colors — keep new derivations in-family (navy/teal/
cyan/bronze mixes), never introduce foreign hues (no purple/pink/green
families):

- Backgrounds: `bgBase #0b141b` (core), `bgMantle #081018`, `bgCrust #050b10` (darkened navy steps)
- Surfaces: `surface0 #19383e` (core plate), `surface1 #22444b`, `surface2 #2a525b` (lightened plate steps)
- Borders: `border0 #19383e`, `border1 #7a5f34` (copper), `border2 #b8904d` (bronze)
- Foregrounds: `fgPrimary #ffffff`, `fgSecondary #a9c6cf` (cyan-gray tint), `fgTertiary #6e8b94` (dim teal-gray)
- Accents: cyan `#00d4ff`, sapphire/blue `#0096c7`, teal `#24707f`, green `#2e9e8f` (patina), lavender `#9fe8ff` (pale cyan), gold family `#e8c98a` / `#d9b36c` / `#d9a45b`, orange `#c77d3a`, semantic red `#b3543a` (red-bronze; errors only)
- Glass: `glassAccent #00d4ff59` (electric cyan at ~35% alpha)

## Where it’s applied

- **Default desktop theme**: `kryptos` theme (`config/kryptos/themes/kryptos.json`); `ThemeManager.qml` defaults to it (id, name, wallpaperDir, fallback palette).
- **Window borders**: Hyprland active = electric cyan `00d4ff`, inactive = deep teal `19383e` (`scripts/chroot/ch12-session.sh`).
- **GTK apps**: theme-engine maps `kryptos` → Catppuccin-Dark GTK package with cyan Papirus folders (`config/theme-engine/kryptos_theme/apply.py`, `colors.py`) until a dedicated KryptOS GTK theme ships.
- **Logo**: unknown/custom palettes fall back to the `krypton` K mark (`ThemeManager.logoStemForTheme`); the palette map itself is `assets/palette-map.png` in this skill.

Older third-party themes (catppuccin, dracula, solarized, …) remain
selectable, but new KryptOS-branded surfaces (installer, login, first-boot)
must use this palette.
