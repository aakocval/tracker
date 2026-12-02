# Tracker

A SwiftUI app for delivery couriers. Start a tracking session to see your route on a map, your current coordinates, the distance travelled, your speed, and whether you're walking or driving. Take a break to pause the session without counting the distance covered during it. Stop the session to keep the final distance on screen.

## Screenshots

| Tracking | Location off | Turn on location | Splash |
|---|---|---|---|
| <img src="docs/screenshots/tracking.png" width="200" alt="Tracking a drive: route on the map, distance, speed over 10 km/h and the Driving badge"> | <img src="docs/screenshots/location-off.png" width="200" alt="Location access off: banner with a link to turn it on, final distance kept on screen"> | <img src="docs/screenshots/location-help.png" width="200" alt="Help sheet with steps to turn on location access and an Open Settings button"> | <img src="docs/screenshots/splash.png" width="200" alt="Splash screen with the Tracker logo and tagline on brand blue"> |

## Requirements

- Xcode 26 or later
- iOS 18.0+
- No external dependencies

## Running the app

1. Open `Tracker/Tracker.xcodeproj`.
2. Select the `Tracker` scheme and an iPhone simulator.
3. Run (⌘R), then tap **Start Tracking** and allow location access.

### Simulating movement

Run the app, tap **Start Tracking**, then start a route in the Simulator:

```bash
xcrun simctl location booted run "Freeway Drive"
```

Freeway Drive starts slowly, so it shows **Walking** first, then **Driving** and **Over 10 km/h** once the speed passes 10 km/h. `City Run` and `City Bicycle Ride` also work (`xcrun simctl location booted list` shows them all). To stop it:

```bash
xcrun simctl location booted clear
```

You can also use **Features → Location** in the Simulator. When the app is run from Xcode with **Allow Location Simulation** on in the scheme, Xcode takes over location and that menu can be disabled, so the `simctl` commands are the reliable option.

To try a break, start Freeway Drive, tap **Take a Break**, wait a bit, then tap **Resume Work**. The distance carries on from where it paused, and the map starts a new line.

## Running the tests

In Xcode, press ⌘U. Or from the terminal:

```bash
xcodebuild test -project Tracker/Tracker.xcodeproj -scheme Tracker -destination 'platform=iOS Simulator,name=iPhone 16 Pro'
```

There are 67 tests (78 cases with the parameterised ones), written with Swift Testing:

- `DistanceTrackerTests` (17): the distance rules. The first location, adding and summing distance, GPS drift while standing still, slow walking, GPS jumps, starting again when the first point was a stale fix, invalid and low accuracy, readings from before the session started (whatever their accuracy), readings that arrive out of order, and resuming after a break (keeping the distance, skipping what was covered during it).
- `LocationServiceTests` (13): how the location manager is set up, starting when access is allowed, asking for permission first, starting once allowed, ignoring permission changes when not tracking, passing on locations in order, reporting denied before and during tracking, reporting Precise Location off (already off, turned off while tracking, or only approximate allowed), stopping, and a new session ending the previous stream. They use `MockLocationManager`.
- `HomeViewModelTests` (37): the idle state, tracking, stopping, a new session resetting everything, both denied-permission paths, Precise Location off (while tracking, on a first-time grant, before starting, denied taking priority, turned back on), the banner, refreshing after Settings, kilometres from 1 km, drift readings, rough or invalid readings not moving the location or setting a speed, cached locations from a previous trip, recovering from a stale first point, speed (including none across a GPS jump), the "Over 10 km/h" text, Walking / Driving, working out speed when the device reports none, and breaks (taking one, resuming without counting the break, no speed across it, stopping during one, the button doing nothing when idle, staying on break while Precise Location is off). They use `MockLocationService` and a clock the tests control.

## Architecture

MVVM in SwiftUI, with dependencies passed in through protocols so they can be mocked in tests.

- **Model:** `LocationEvent` (a location, permission denied, or Precise Location off), `TrackingStatus` (idle, tracking, on break, location off), `LocationIssue` (denied, Precise Location off) and `TrackingActivity` (none, walking, driving).
- **Services:** `LocationService` wraps `CLLocationManager` and streams its updates as an `AsyncStream<LocationEvent>`. It sits behind `LocationServiceProtocol` and takes its manager through `LocationManagerProtocol`. `DistanceTracker` is a plain struct with the distance rules, including resuming after a break.
- **View model:** `HomeViewModel` reads the location events, passes them to `DistanceTracker`, works out speed and activity, handles breaks, and exposes everything the screen shows as `@Observable` state.
- **Views:** `HomeView` is generic over `HomeViewModelProtocol`. Components such as `StatusPillView` and `ActivityBadgeView` pick their colours with a `switch` on the state the view model works out. `SplashView` shows the logo and app name at launch, then fades into Home.

```
Tracker/
├── Tracker/
│   ├── App/                     @main entry point, splash then Home
│   ├── Helpers/                 VoidResult and other closure types
│   ├── Styles/                  spacing, radius, font size and text style tokens
│   ├── Resources/               colour catalog (light and dark), app icon, logo
│   └── Modules/
│       ├── Home/
│       │   ├── Models/          LocationEvent, LocationIssue, TrackingStatus, TrackingActivity
│       │   ├── Services/
│       │   │   ├── Location/    LocationService + protocol, LocationManagerProtocol
│       │   │   └── Distance/    DistanceTracker
│       │   └── UI/
│       │       ├── Components/  StatusPillView, ActivityBadgeView, TrackingBannerView, RouteMapView
│       │       └── Scenes/
│       │           ├── Main/    HomeView, HomeViewModel + protocol
│       │           └── Info/    LocationDeniedView
│       └── Splash/
│           └── UI/Scenes/Main/  SplashView
└── TrackerTests/
    ├── Mocks/                   MockLocationService, MockLocationManager, CLLocation test helpers
    └── Modules/                 mirrors Tracker/Modules
docs/screenshots/                README screenshots
```

**How a location update reaches the screen:**

```
HomeView       HomeViewModel                 LocationService            Apple GPS
   │              │                                 │                         │
tap Start ─────> startTracking()                    │                         │
   │              reset + new DistanceTracker       │                         │
   │              locationEvents() ────────────────>  check permission        │
   │              <──── return stream ──────────    │ ─── GPS on ──────────>  │
   │              Task { for await event in stream }│                         │
   │              │ <──── yield(.location) ─────────│ <──── new location ───  │
   │              handle → distanceTracker.add()    │                         │
   │              update location, speed, route     │                         │
redraw <───────── @Observable change                │                         │
   │              │           ...every ~1 s...      │                         │
tap Stop ──────> stopTracking()                     │                         │
   │              cancel Task ─────────────────────>  stopUpdates():          │
   │              │                                   GPS off + finish        │
```

1. `LocationService` receives updates from `CLLocationManager` through its delegate and sends each one out as a `LocationEvent` (`.location`, `.authorizationDenied` or `.preciseLocationOff`). It only turns the GPS on when access is allowed and Precise Location is on.
2. `HomeViewModel` reads the events with `for await` inside a `Task`. **Start Tracking** starts the task; **Stop Tracking** cancels it and stops the updates. **Take a Break** also stops the updates but keeps the session; **Resume Work** starts them again.
3. Each location goes through `DistanceTracker`, which decides whether it counts towards the distance. Counted locations are also added to the route on the map. A cached location from before the session started is ignored completely.
4. The view model updates the location, speed and activity. Its `@Observable` state changes, and `HomeView` redraws.

## Assumptions

- **Permission:** foreground only ("When In Use"), no background tracking.
- **Map:** Apple Maps, since the brief allows no external dependencies.
- **Distance** is measured with `CLLocation.distance(from:)` and shown in metres below 1 km and kilometres above.
- **A reading is ignored when:**
  - its accuracy is worse than 20 m (too rough to trust),
  - it's from before the session started (the first update is often a cached location),
  - it moved less than the GPS drift threshold (the larger of 5 m or the two readings' accuracies added together),
  - it implies more than about 200 km/h (a GPS jump). If the next reading agrees with the jumped-to one, the last counted point was the bad one, so measuring starts again from there.
- **Location and speed shown:** cached, rough and invalid readings are left out too, so a blurred fix can't move the pin or make standing still look like driving.
- **Walking / Driving:** a single 10 km/h threshold.
- **Sessions:** Start resets the distance to 0, Stop keeps the final distance on screen. Sessions aren't saved.
- **Breaks:** while tracking, **Take a Break** pauses the session. Location updates stop, and the distance so far is kept in memory. On **Resume Work**, `DistanceTracker` forgets its last location, so the first reading after the break starts a new stretch and nothing covered during the break is added. The map starts a new line instead of drawing one across the break. Resuming is blocked while location is denied or Precise Location is off.
- **Denied permission:** a banner and a help sheet that links to Settings. Permission is checked again when the app returns to the foreground.
- **Precise Location off:** approximate locations are kilometres out, which would freeze the distance and show a wrong position and speed. So tracking stops (keeping the distance so far), the status shows **Precise off**, and the same help sheet explains how to turn it back on. Tracking can't start again until it's on. Denied access takes priority when both apply.

## Time spent

About 3 hours.

## What I'd improve with more time

1. Use `CLLocationUpdate.liveUpdates()`, which natively returns an `AsyncSequence`.
2. A summary screen after Stop, with distance, duration and the route.
3. A GPS accuracy indicator and a weak-signal warning.
4. Background tracking, for when the courier locks the phone mid-delivery.
5. Testing on iOS 18 and iOS 26, smaller and larger iPhones, and a real device on an actual walk and drive.
6. A coordinator to own navigation (splash to Home, the location help sheet, and future screens such as the session summary), so views and view models don't decide where to go next.

## Tools used

| Tool | Used for |
|---|---|
| Xcode | Building, running and debugging with the iOS SDK (SwiftUI, Core Location, MapKit). |
| iOS Simulator | UI states, the permission, denied and Precise Location flows, breaks, light and dark mode, and simulated walks and drives (`xcrun simctl location`). |
| Swift Testing | Unit tests for the distance logic, the location service and the view model. |
| Claude Code | Scaffolding the baseplate (styles, colours, helpers). Writing the location service, distance logic, some components and tests, all reviewed and tested by me. The UI design, components and icons mockup ([view the mockup](https://claude.ai/artifact/UHYrpXoUvctq4wUQ5xgmej#page-dcb81aee8d83)). Generating the app icon and splash logo. README documentation. |
