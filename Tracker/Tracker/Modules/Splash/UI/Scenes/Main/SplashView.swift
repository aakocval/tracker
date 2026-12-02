//
//  SplashView.swift
//  Tracker
//

import SwiftUI

/// Matches the system launch screen so the hand-over is seamless.
struct SplashView: View {
    static let displayDuration: Duration = .seconds(1.2)

    let onFinish: VoidResult

    @State private var isShowingText = false

    var body: some View {
        ZStack {
            Color.surfacesBrandDefault
                .ignoresSafeArea()

            // The logo stays where the launch screen put it.
            Image(.logo)
                .overlay(alignment: .bottom) {
                    textView()
                        .fixedSize()
                        .alignmentGuide(.bottom) { $0[.top] - Spacing.xl }
                }
        }
        .task {
            withAnimation(.easeOut(duration: 0.4)) {
                isShowingText = true
            }

            try? await Task.sleep(for: Self.displayDuration)
            onFinish()
        }
    }
}

// MARK: - Sections

private extension SplashView {
    func textView() -> some View {
        VStack(spacing: Spacing.xs) {
            Text("Tracker")
                .textStyle(.title2)

            Text("Every delivery, every kilometre")
                .textStyle(.subheadlineRegular)
                .opacity(0.85)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .opacity(isShowingText ? 1 : 0)
        .offset(y: isShowingText ? 0 : Spacing.sm)
    }
}

#if DEBUG
#Preview {
    SplashView(onFinish: {})
}
#endif
