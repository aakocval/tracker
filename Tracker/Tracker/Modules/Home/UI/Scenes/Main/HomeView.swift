//
//  HomeView.swift
//  Tracker
//

import SwiftUI

/// Generic because `@Bindable` needs a concrete type, not a protocol.
struct HomeView<ViewModel: HomeViewModelProtocol>: View {
    @Bindable var viewModel: ViewModel

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.md) {
                bannerView()
                mapCardView()
                distanceCardView()
                locationCardView()
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.xs)
        }
        .background(Color.surfacesBackground)
        .safeAreaInset(edge: .bottom) {
            trackingButtonView()
        }
        .navigationTitle("Tracker")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                StatusPillView(text: viewModel.statusText, status: viewModel.status)
                    .fixedSize()
            }
        }
        .sheet(isPresented: $viewModel.isShowingLocationDenied) {
            LocationDeniedView(
                issue: viewModel.locationIssue ?? .denied,
                onOpenSettings: openAppSettings,
                onDismiss: { viewModel.isShowingLocationDenied = false }
            )
            .presentationDetents([.fraction(0.75), .medium])
        }
        .onAppear {
            viewModel.refreshAuthorizationStatus()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            viewModel.refreshAuthorizationStatus()
        }
    }
}

// MARK: - Sections

private extension HomeView {
    @ViewBuilder
    func bannerView() -> some View {
        switch viewModel.locationIssue {
        case .denied:
            TrackingBannerView(
                systemImage: "location.slash.fill",
                title: "Location access is off",
                message: "Tracker can’t measure your delivery distance without it.",
                tint: .semanticsErrorDark,
                background: .semanticsErrorShade,
                actionTitle: "How to turn it on",
                actionColor: .semanticsErrorText,
                action: viewModel.turnOnLocationTapped
            )

        case .preciseLocationOff:
            TrackingBannerView(
                systemImage: "scope",
                title: "Precise Location is off",
                message: "Tracker can’t measure your delivery distance accurately without it.",
                tint: .semanticsErrorDark,
                background: .semanticsErrorShade,
                actionTitle: "How to turn it on",
                actionColor: .semanticsErrorText,
                action: viewModel.turnOnLocationTapped
            )

        case nil:
            if viewModel.isOnBreak {
                TrackingBannerView(
                    systemImage: "cup.and.saucer.fill",
                    title: "You’re on a break",
                    message: "Distance is paused. Nothing you cover until you resume is counted.",
                    tint: .semanticsWarningDefault,
                    background: .semanticsWarningShade,
                    actionTitle: "Resume work",
                    actionColor: .semanticsWarningDefault,
                    action: viewModel.breakButtonTapped
                )
            }
        }
    }

    func mapCardView() -> some View {
        RouteMapView(routeSegments: viewModel.routeSegments, currentLocation: viewModel.currentLocation)
            .frame(height: 260)
            .clipShape(RoundedRectangle(cornerRadius: Radius.lg))
            .overlay(alignment: .top) {
                if !viewModel.isTracking, viewModel.route.isEmpty {
                    Text("Your route will appear here once tracking starts.")
                        .textStyle(.footnoteRegular)
                        .foregroundStyle(Color.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Spacing.md)
                        .padding(.vertical, Spacing.sm)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.md))
                        .padding(Spacing.md)
                }
            }
    }

    func distanceCardView() -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Distance this session")
                .textStyle(.footnoteSemiboldUpper)
                .foregroundStyle(Color.textTertiary)

            Text(viewModel.distanceText)
                .textStyle(.display)
                .foregroundStyle(Color.textPrimary)
                .monospacedDigit()
                .animation(.default, value: viewModel.distanceText)

            Divider()
                .overlay(Color.bordersDefault)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Speed")
                        .textStyle(.footnoteRegular)
                        .foregroundStyle(Color.textTertiary)

                    Text(viewModel.speedText)
                        .textStyle(.title3)
                        .foregroundStyle(Color.textPrimary)
                        .monospacedDigit()

                    if let speedThresholdText = viewModel.speedThresholdText {
                        Text(speedThresholdText)
                            .textStyle(.captionSemibold)
                            .foregroundStyle(Color.semanticsWarningDefault)
                    }
                }

                Spacer()

                ActivityBadgeView(
                    text: viewModel.activityText,
                    symbolName: viewModel.activitySymbolName,
                    activity: viewModel.activity
                )
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surfacesBackground2, in: RoundedRectangle(cornerRadius: Radius.lg))
    }

    func locationCardView() -> some View {
        VStack(spacing: 0) {
            locationRowView("Latitude", value: viewModel.latitudeText)

            Divider()
                .overlay(Color.bordersDefault)

            locationRowView("Longitude", value: viewModel.longitudeText)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xs)
        .background(Color.surfacesBackground2, in: RoundedRectangle(cornerRadius: Radius.lg))
    }

    func trackingButtonView() -> some View {
        HStack(spacing: Spacing.sm) {
            if viewModel.isTracking {
                Button(action: viewModel.breakButtonTapped) {
                    Label(
                        viewModel.breakButtonTitle,
                        systemImage: viewModel.isOnBreak ? "play.fill" : "cup.and.saucer.fill"
                    )
                    .textStyle(.bodySemibold)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(viewModel.isOnBreak ? Color.surfacesBrandDefault : Color.semanticsWarningDefault)
            }

            Button(action: viewModel.trackingButtonTapped) {
                Label(
                    viewModel.trackingButtonTitle,
                    systemImage: viewModel.isTracking ? "stop.fill" : "location.fill"
                )
                .textStyle(.bodySemibold)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(viewModel.isTracking ? Color.semanticsErrorDefault : Color.surfacesBrandDefault)
        }
        .animation(.default, value: viewModel.isTracking)
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(.bar)
    }
}

// MARK: - Helpers

private extension HomeView {
    func openAppSettings() {
        viewModel.isShowingLocationDenied = false
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    func locationRowView(
        _ title: String,
        value: String
    ) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(Color.textSecondary)

            Spacer()

            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(Color.textPrimary)
                .monospacedDigit()
        }
        .textStyle(.subheadlineRegular)
        .padding(.vertical, Spacing.md)
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        HomeView(
            viewModel: HomeViewModel(locationService: MockLocationService())
        )
    }
}
#endif
