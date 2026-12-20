import Foundation

enum RouteStatus: Equatable { case ok(uid: String), lost(uid: String) }

/// Never falls back to another device: a missing device means that audio path must be muted.
func routeStatus(chosenUID: String, available: [String]) -> RouteStatus {
    available.contains(chosenUID) ? .ok(uid: chosenUID) : .lost(uid: chosenUID)
}
