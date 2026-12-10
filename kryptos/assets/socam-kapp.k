// socam-kapp.k — multi-window KApp starter with an explicit render loop.
//
// KApp v0 does not call wlRenderFrame in kappRun, so this starter uses
// kappPump/kappNextEvent/kappDispatch and renders each open session first.
// Click the header to close that window; Escape closes the window too.
//
// Build like socam-single-window.k, then run inside the Wayland session.

import "socam/geometry.k"
import "socam/wayland_adapter.k"
import "socam/kevent.k"

func onView(ev) {
    if keventIsButton(ev) == 1 && keventState(ev) == 1 {
        emit 2
    }
    emit 0
}

func onApp(ev) {
    emit 0
}

just run {
    let app = kappNewApp("org.kryptos.starter", "KryptOS Starter")
    let r = kappAddWindow(app, "KryptOS Starter", 520, 300)
    app = getField(r, "app")
    let idx = getField(r, "idx")
    let s = getField(r, "session")

    s = wlAddBox(s, 0, 16, 16, 240, 48, 0x32402a, 0, "header")
    s = wlAddTextField(s, 0, 16, 96, 320, 36, "name")
    s = kappSetResponder(s, 1, funcptr(onView))
    s = wlInvalidate(s, 0, Rect(0, 0, 520, 300))
    app = kappSetSession(app, idx, s)

    print("starter: running")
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
        if kappAnyOpen(app) == 1 {
            sleepUs(0, 8000)
        }
    }
    print("starter: closed")
}
