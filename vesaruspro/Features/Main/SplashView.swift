import AppKit
import Lottie
import SwiftUI

struct SplashView: View {
  @Binding var appState: AppState
  @StateObject private var handler = SplashHandler()

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        AppBackground()

        Image("loading")
          .resizable()
          .aspectRatio(contentMode: .fill)
          .frame(width: geometry.size.width, height: geometry.size.height)
          .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
          .shadow(color: Color.black.opacity(0.5), radius: 20, x: 0, y: 10)
          .opacity(0.5)

        AppColors.mainGradient
          .opacity(0.6)
          .ignoresSafeArea()

        if handler.showOnboarding {
          OnboardingView(showOnboarding: $handler.showOnboarding)
            .transition(.opacity)
        } else if handler.showAppOutdated {
          AppOutdatedPopup {
            if let url = URL(string: SplashConstants.appStoreURL) {
              NSWorkspace.shared.open(url)
            }
          }
          .transition(.opacity)
        } else {
          splashContent
        }
      }
    }
    .ignoresSafeArea()
    .onAppear {
      handler.checkOnboarding()
    }
    .onChange(of: handler.showOnboarding) { oldValue, newValue in
      if oldValue != newValue, !newValue {
        handler.startInitialization()
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .splashLoadingCompleted)) { notification in
      if let targetState = notification.object as? AppState {
        withAnimation {
          appState = targetState
        }
      }
    }
  }

  private var splashContent: some View {
    VStack(spacing: SplashConstants.spacing) {
      Spacer()

      LottieView(animation: .named("loading"))
        .playing(loopMode: .loop)
        .resizable()
        .frame(width: SplashConstants.animationSize, height: SplashConstants.animationSize)

      Spacer()

      VStack(spacing: SplashConstants.errorSpacing) {
        if handler.isError {
          Text(handler.statusMessage)
            .font(.montserrat(size: 14, weight: .medium))
            .foregroundColor(.red)
            .multilineTextAlignment(.center)
            .padding()

          Button("retry".localized) {
            handler.startInitialization()
          }
          .buttonStyle(.borderedProminent)
        } else {
          Text(handler.statusMessage)
            .font(.montserrat(size: 12, weight: .regular))
            .foregroundColor(.secondary)
        }
      }
      .padding(.bottom, SplashConstants.bottomPadding)
    }
    .padding()
  }
}

#Preview("Splash") {
  SplashView(appState: .constant(.splash))
    .frame(width: 393, height: 852)
}
