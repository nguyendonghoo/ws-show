import Foundation

func deviceFallbackTests() {
    suite("route_ok") { check(routeStatus(chosenUID: "usb", available: ["builtin", "usb"]) == .ok(uid: "usb"), "present → ok") }
    suite("route_lost") { check(routeStatus(chosenUID: "usb", available: ["builtin", "hdmi"]) == .lost(uid: "usb"), "absent → lost, no fallback") }
    suite("transport_force_fire") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.go(now: 0)
        check(!t.fire(f.c7, now: 0.1, force: true).isEmpty, "emergency fire bypasses debounce")
    }
    suite("transport_music_stopped") {
        let f = makeFixture(); let t = Transport(show: f.show)
        _ = t.fire(f.c5, now: 0)
        t.musicStopped()
        check(t.musicSection == nil, "cleared")
        check(t.fire(f.c6, now: 1).contains(.startLaneMusic(section: f.S2)), "re-entering cue restarts lane")
    }
}
