//
//  HomeViewModelProtocol.swift
//  Tracker
//

import CoreLocation
import Observation

/// `AnyObject` + `Observable` so `HomeView` can use `@Bindable`.
protocol HomeViewModelProtocol: AnyObject, Observable {
    var isShowingLocationDenied: Bool { get set }

    var isTracking: Bool { get }
    var isOnBreak: Bool { get }
    var isLocationDenied: Bool { get }
    var locationIssue: LocationIssue? { get }
    var status: TrackingStatus { get }
    var statusText: String { get }
    var latitudeText: String { get }
    var longitudeText: String { get }
    var trackingButtonTitle: String { get }
    var breakButtonTitle: String { get }
    var route: [CLLocationCoordinate2D] { get }
    var routeSegments: [[CLLocationCoordinate2D]] { get }
    var currentLocation: CLLocation? { get }
    var distanceText: String { get }
    var speedText: String { get }
    var speedThresholdText: String? { get }
    var activity: TrackingActivity { get }
    var activityText: String { get }
    var activitySymbolName: String? { get }

    func refreshAuthorizationStatus()
    func trackingButtonTapped()
    func breakButtonTapped()
    func turnOnLocationTapped()
}
