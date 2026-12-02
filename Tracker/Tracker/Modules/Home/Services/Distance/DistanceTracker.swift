//
//  DistanceTracker.swift
//  Tracker
//
//  Created by Val on 11/23/26.
//

import CoreLocation

struct DistanceTracker {
    static let maximumHorizontalAccuracy: CLLocationAccuracy = 20

    static let minimumDistance: CLLocationDistance = 5

    /// About 200 km/h. Anything faster is treated as a GPS jump.
    static let maximumSpeed: CLLocationSpeed = 55

    enum Outcome: Equatable {
        case started
        case added
        case restarted
        case ignored(Reason)
    }

    enum Reason: Equatable {
        case invalidAccuracy
        case lowAccuracy
        case beforeSessionStart
        case outOfOrder
        case tooSmall
        case tooFast
    }

    private(set) var startDate: Date

    private(set) var totalDistance: CLLocationDistance = 0

    /// Only moves when distance is added, so slow walking still adds up over a few updates.
    private(set) var lastLocation: CLLocation?

    private var jumpCandidate: CLLocation?

    init(startDate: Date = Date()) {
        self.startDate = startDate
    }
}

// MARK: - Methods

extension DistanceTracker {
    @discardableResult
    mutating func add(_ location: CLLocation) -> Outcome {
        // Checked first so a cached fix is always reported as one, whatever its accuracy.
        guard location.timestamp >= startDate else { return .ignored(.beforeSessionStart) }

        guard location.horizontalAccuracy >= 0 else { return .ignored(.invalidAccuracy) }

        guard location.horizontalAccuracy <= Self.maximumHorizontalAccuracy else {
            return .ignored(.lowAccuracy)
        }

        guard let lastLocation else {
            self.lastLocation = location
            return .started
        }

        guard location.timestamp > lastLocation.timestamp else { return .ignored(.outOfOrder) }

        let distance = location.distance(from: lastLocation)

        // Two readings each off by up to their accuracy can be this far apart while standing still.
        let driftThreshold = max(
            Self.minimumDistance,
            location.horizontalAccuracy + lastLocation.horizontalAccuracy
        )
        guard distance > driftThreshold else {
            jumpCandidate = nil
            return .ignored(.tooSmall)
        }

        guard isPlausibleMove(from: lastLocation, to: location) else {
            return handleJump(to: location)
        }

        totalDistance += distance
        self.lastLocation = location
        jumpCandidate = nil
        return .added
    }

    /// Keeps the distance but forgets the last location, so ground covered during a break is never added.
    mutating func resume(at date: Date) {
        startDate = date
        lastLocation = nil
        jumpCandidate = nil
    }
}

// MARK: - Helpers

private extension DistanceTracker {
    func isPlausibleMove(
        from start: CLLocation,
        to end: CLLocation
    ) -> Bool {
        let seconds = end.timestamp.timeIntervalSince(start.timestamp)
        guard seconds > 0 else { return false }
        return end.distance(from: start) / seconds <= Self.maximumSpeed
    }

    mutating func handleJump(to location: CLLocation) -> Outcome {
        if let jumpCandidate, isPlausibleMove(from: jumpCandidate, to: location) {
            lastLocation = location
            self.jumpCandidate = nil
            return .restarted
        }

        jumpCandidate = location
        return .ignored(.tooFast)
    }
}
