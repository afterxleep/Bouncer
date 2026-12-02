//
//  LatestOnly.swift
//  Bouncer
//

import Foundation

/// Lets only the newest of several overlapping lookups publish its answer.
///
/// Lookups start in one order and finish in another; a slow one that began
/// before a renewal must not land after a fresh one and undo it.
@MainActor
final class LatestOnly {
    private var issued = 0
    private var delivered = 0

    /// Call when a lookup starts.
    func ticket() -> Int {
        issued += 1
        return issued
    }

    /// Whether the lookup holding `ticket` may publish. True at most once per
    /// ticket, and never after a newer ticket has published.
    func mayDeliver(_ ticket: Int) -> Bool {
        guard ticket > delivered else { return false }
        delivered = ticket
        return true
    }
}
