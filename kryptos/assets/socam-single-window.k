// socam-single-window.k — smallest useful Socam app for KryptOS.
//
// Build (on KryptOS):
//   KRYPTON_ROOT=/usr/local/krypton
//   "$KRYPTON_ROOT/bootstrap/kcc_seed_linux_aarch64" --ir socam-single-window.k > /tmp/app.kir
//   "$KRYPTON_ROOT/compiler/linux_aarch64/elf_host" /tmp/app.kir /tmp/app
//
// Run inside the Wayland session:
//   WAYLAND_DISPLAY=... /tmp/app
//
// Press keys in the text field; closing the window ends the loop.

import "socam/geometry.k"
import "socam/wayland_adapter.k"

let gSession = ""

func onName(idx) {
    print("name[" + toStr(idx) + "]=" + wlTextFieldValue(gSession, idx))
    emit 0
}

just run {
    let s = wlWindow("Socam Starter", 480, 260)
    s = wlAddGlassBox(s, 0, 24, 24, 320, 72, 0x2a3240, 0x2a3240, 210, 12, "banner")
    s = wlAddTextField(s, 0, 24, 120, 320, 36, "name")
    s = wlTextFieldOnChange(s, 2, funcptr(onName))

    // Socam v0: adding views does not enqueue damage. Force the first frame.
    s = wlInvalidate(s, 0, Rect(0, 0, 480, 260))
    gSession = s
    s = wlRun(s)
    print("window closed")
}
