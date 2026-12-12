// kapsuleui-window.k — smallest visible KryptOS app on the tested KapsuleUI path.
//
// Socam's paint path is not usable on the current AArch64 image (see
// references/socam.md). This starter uses the direct KapsuleUI framebuffer +
// k:choc_linux present path, which is verified under Wayland.
//
// Build on KryptOS:
//   KRYPTON_ROOT=/usr/local/krypton
//   "$KRYPTON_ROOT/bootstrap/kcc_seed_linux_aarch64" --ir kapsuleui-window.k > /tmp/app.kir
//   "$KRYPTON_ROOT/compiler/linux_aarch64/elf_host" /tmp/app.kir /tmp/app
//
// Run inside the Wayland session:
//   WAYLAND_DISPLAY=... /tmp/app
//
// The window draws one frame, stays up for about a second, then exits.

import "k:choc_linux"
import "k:kapsuleui/compositor"
import "k:kbi_runtime"
import "kapsuleui/core/window.k"
import "kapsuleui/core/render.k"
import "kapsuleui/core/wayland.k"

just run {
    let arena = kbiRuntime(65536)
    let win = chocWindow(chocSharedApp(), "KapsuleUI Starter", 480, 260)
    win = chocPumpEvents(win)

    let w = windowNew(0, 0, 480, 260)
    let surface = getField(win, "kapsule")
    let dst = surfaceBuffer(surface)

    frameBegin(arena)
    clearFrame(w, 0x00202020)
    fillRect(w, 24, 24, 320, 72, 0x0040322A)
    fillRect(w, 24, 120, 320, 36, 0x00252222)
    blitBGRA(windowFb(w), dst, windowFrameBytes(w))
    win = chocPresent(win)

    sleepUs(0, 1000000)
    sockClose(getField(win, "fd"))
    print("kapsuleui-window-ok")
}
