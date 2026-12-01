//
//  LocationServiceProtocol.swift
//  Tracker
//
//  Created by Val on 11/23/26.
//

import CoreLocation

/// The list of things the view model needs from a location source.
/// The view model only knows this list, not the real class, so we can give it
/// a fake GPS in tests, or a different provider later.
protocol LocationServiceProtocol: AnyObject {
    var authorizationStatus: CLAuthorizationStatus { get }

    func locationEvents() -> AsyncStream<LocationEvent>
    func stopUpdates()
}
