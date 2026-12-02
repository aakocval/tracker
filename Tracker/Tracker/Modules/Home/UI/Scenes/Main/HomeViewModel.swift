//
//  HomeViewModel.swift
//  Tracker
//

import CoreLocation
import Foundation

@Observable
final class HomeViewModel: HomeViewModelProtocol {
    var isTracking = false
    var isOnBreak = false
    var isShowingLocationDenied = false
    var currentLocation: CLLocation?
    /// One per stretch of work, so the map doesn't draw a line across a break.
    var routeSegments: [[CLLocationCoordinate2D]] = []

    /// Kept so tests can wait for the updates they sent to be handled.
    private(set) var trackingTask: Task<Void, Never>?
    private(set) var speed: CLLocationSpeed?

    private var authorizationStatus: CLAuthorizationStatus
    private var accuracyAuthorization: CLAccuracyAuthorization
    private var distanceTracker: DistanceTracker?
    private var previousLocation: CLLocation?

    private let locationService: LocationServiceProtocol
    private let now: EmptyResult<Date>

    init(
        locationService: LocationServiceProtocol,
        now: @escaping EmptyResult<Date> = Date.init
    ) {
        self.locationService = locationService
        self.now = now
        self.authorizationStatus = locationService.authorizationStatus
        self.accuracyAuthorization = locationService.accuracyAuthorization
    }
}

// MARK: - Methods

extension HomeViewModel {
    func refreshAuthorizationStatus() {
        authorizationStatus = locationService.authorizationStatus
        accuracyAuthorization = locationService.accuracyAuthorization
    }

    func trackingButtonTapped() {
        if isTracking {
            stopTracking()
        } else {
            startTracking()
        }
    }

    func breakButtonTapped() {
        if isOnBreak {
            resumeFromBreak()
        } else {
            startBreak()
        }
    }

    func turnOnLocationTapped() {
        isShowingLocationDenied = true
    }

    func startTracking() {
        guard !isTracking else { return }

        guard locationIssue == nil else {
            isShowingLocationDenied = true
            return
        }

        currentLocation = nil
        previousLocation = nil
        speed = nil
        routeSegments = []
        isTracking = true
        isOnBreak = false
        distanceTracker = DistanceTracker(startDate: now())

        startLocationUpdates()
    }

    func stopTracking() {
        guard isTracking else { return }

        stopLocationUpdates()
        isTracking = false
        isOnBreak = false
        speed = nil
    }

    func startBreak() {
        guard isTracking, !isOnBreak else { return }

        stopLocationUpdates()
        isOnBreak = true
        speed = nil
        previousLocation = nil
    }

    func resumeFromBreak() {
        guard isTracking, isOnBreak else { return }

        guard locationIssue == nil else {
            isShowingLocationDenied = true
            return
        }

        isOnBreak = false

        distanceTracker?.resume(at: now())

        startLocationUpdates()
    }
}

// MARK: - Event Handling

private extension HomeViewModel {
    func handle(_ event: LocationEvent) {
        switch event {
            case let .location(location):
                handleLocation(location)

            case .authorizationDenied:
                authorizationStatus = .denied
                stopTracking()
                isShowingLocationDenied = true

            case .preciseLocationOff:
                // Also refreshed so a first-time "approximate only" grant isn't still seen as not determined.
                authorizationStatus = locationService.authorizationStatus
                accuracyAuthorization = .reducedAccuracy
                stopTracking()
                isShowingLocationDenied = true
        }
    }

    func handleLocation(_ location: CLLocation) {
        // An update already on its way when the break started.
        guard !isOnBreak else { return }

        let outcome = distanceTracker?.add(location)

        // Cached fixes aren't where the user is now, and rough ones would move the pin and fake a speed.
        switch outcome {
        case .ignored(.beforeSessionStart), .ignored(.lowAccuracy), .ignored(.invalidAccuracy):
            return
        default:
            break
        }

        currentLocation = location

        let isJump = outcome == .ignored(.tooFast) || outcome == .restarted
        speed = isJump ? reportedSpeed(of: location) ?? speed : speed(of: location)
        previousLocation = location

        // `.started` only happens at the start of a session or after a break, so it begins a new segment.
        switch outcome {
        case .started:
            routeSegments.append([location.coordinate])

        case .added:
            appendToLastSegment(location.coordinate)

        case .restarted:
            if routeSegments.last?.isEmpty == false {
                routeSegments[routeSegments.count - 1].removeLast()
            }
            appendToLastSegment(location.coordinate)

        case .ignored, nil:
            break
        }
    }

    func appendToLastSegment(_ coordinate: CLLocationCoordinate2D) {
        if routeSegments.isEmpty {
            routeSegments.append([])
        }
        routeSegments[routeSegments.count - 1].append(coordinate)
    }
}

// MARK: - Helpers

private extension HomeViewModel {
    func startLocationUpdates() {
        let events = locationService.locationEvents()
        trackingTask = Task { [weak self] in
            for await event in events {
                guard let self else { return }

                self.handle(event)
            }
        }
    }

    func stopLocationUpdates() {
        trackingTask?.cancel()
        trackingTask = nil
        locationService.stopUpdates()
    }

    func reportedSpeed(of location: CLLocation) -> CLLocationSpeed? {
        location.speed >= 0 ? location.speed : nil
    }

    /// Falls back to the distance from the previous update when the device reports no speed, e.g. in GPX simulation.
    func speed(of location: CLLocation) -> CLLocationSpeed? {
        guard location.speed < 0 else { return location.speed }
        guard let previousLocation else { return nil }

        let seconds = location.timestamp.timeIntervalSince(previousLocation.timestamp)
        guard seconds > 0 else { return speed }

        return location.distance(from: previousLocation) / seconds
    }
}

// MARK: - Computed Properties

extension HomeViewModel {
    static let drivingSpeedThreshold: CLLocationSpeed = 10 / 3.6

    var isDriving: Bool {
        guard let speed else { return false }
        return speed > Self.drivingSpeedThreshold
    }

    var speedText: String {
        guard let speed else { return "—" }
        return String(format: "%.1f km/h", speed * 3.6)
    }

    var speedThresholdText: String? {
        isDriving ? "Over 10 km/h" : nil
    }

    var activity: TrackingActivity {
        guard isTracking, speed != nil else { return .none }
        return isDriving ? .driving : .walking
    }

    var activityText: String {
        switch activity {
        case .none: isOnBreak ? "On break" : isTracking ? "—" : "Not tracking"
        case .walking: "Walking"
        case .driving: "Driving"
        }
    }

    var activitySymbolName: String? {
        switch activity {
        case .none: isOnBreak ? "cup.and.saucer.fill" : nil
        case .walking: "figure.walk"
        case .driving: "car.fill"
        }
    }

    var isLocationDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    var locationIssue: LocationIssue? {
        if isLocationDenied { return .denied }
        if authorizationStatus != .notDetermined, accuracyAuthorization == .reducedAccuracy {
            return .preciseLocationOff
        }
        return nil
    }

    var status: TrackingStatus {
        if locationIssue != nil { return .locationOff }
        if isOnBreak { return .onBreak }
        return isTracking ? .tracking : .idle
    }

    var statusText: String {
        switch status {
            case .idle: "Idle"
            case .tracking: "Tracking"
            case .onBreak: "On break"
            case .locationOff: locationIssue == .preciseLocationOff ? "Precise off" : "Location off"
        }
    }

    var latitudeText: String {
        guard let currentLocation else { return "—" }
        return String(format: "%.6f°", currentLocation.coordinate.latitude)
    }

    var longitudeText: String {
        guard let currentLocation else { return "—" }
        return String(format: "%.6f°", currentLocation.coordinate.longitude)
    }

    var trackingButtonTitle: String {
        isTracking ? "Stop Tracking" : "Start Tracking"
    }

    var breakButtonTitle: String {
        isOnBreak ? "Resume Work" : "Take a Break"
    }

    var route: [CLLocationCoordinate2D] {
        routeSegments.flatMap { $0 }
    }

    var distance: CLLocationDistance {
        distanceTracker?.totalDistance ?? 0
    }

    var distanceText: String {
        distance.rounded() < 1_000
          ? String(format: "%.0f m", distance)
          : String(format: "%.2f km", distance / 1_000)
    }
}
