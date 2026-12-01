//
//  LocationService.swift
//  Tracker
//
//  Created by Val on 11/23/26.
//

import CoreLocation
import Foundation

/// Passes locations from Apple's GPS to the view model. `NSObject` because Apple's delegate is Objective-C.
final class LocationService: NSObject, LocationServiceProtocol {
    var authorizationStatus: CLAuthorizationStatus { manager.authorizationStatus }

    // `continuation` = the stream's sending end (`nil` = not tracking). `manager` = real GPS, or a fake in tests.
    private var continuation: AsyncStream<LocationEvent>.Continuation?

    private let manager: LocationManagerProtocol

    init(manager: LocationManagerProtocol = CLLocationManager()) {
        self.manager = manager

        super.init()

        setupManager()
    }
}

// MARK: - Methods

extension LocationService {
    func locationEvents() -> AsyncStream<LocationEvent> {
        // End the old stream, make a new one, keep the sending end, give the reading end to the view model.
        continuation?.finish()

        let (stream, continuation) = AsyncStream.makeStream(of: LocationEvent.self)
        self.continuation = continuation

        startUpdatingLocation()

        return stream
    }

    func stopUpdates() {
        // GPS off, end the stream, back to "not tracking".
        manager.stopUpdatingLocation()

        continuation?.finish()
        continuation = nil
    }
}

// MARK: - Helpers

private extension LocationService {
    func setupManager() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .otherNavigation
    }

    func startUpdatingLocation() {
        // Not asked: popup. Allowed: GPS on. Denied: tell the view model.
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        case .denied, .restricted:
            continuation?.yield(.authorizationDenied)
        @unknown default:
            break
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationService: CLLocationManagerDelegate {
    /// The user answered the popup or changed Settings. Ignored when not tracking (also called at launch).
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }

        switch authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            self.manager.startUpdatingLocation()
        case .denied, .restricted:
            continuation?.yield(.authorizationDenied)
        default:
            break
        }
    }

    /// New locations from Apple: send each to the view model, in order, unfiltered.
    func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        locations.forEach { continuation?.yield(.location($0)) }
    }

    func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {
        // Usually temporary, so just log it and keep tracking.
        debugPrint("LocationService failed to update location: \(error)")
    }
}
