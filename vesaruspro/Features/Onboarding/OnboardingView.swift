import AppKit
import SwiftUI

// MARK: - Models
struct OnboardingPage: Identifiable {
  let id = UUID()
  let titleKey: String
  let descriptionKey: String
  let imageName: String

  var title: String { titleKey.localized }
  var description: String { descriptionKey.localized }
}

// MARK: - Constants
enum OnboardingConstants {
  static let progressBarHeight: CGFloat = 4
  static let progressBarSpacing: CGFloat = 8
  static let contentSpacing: CGFloat = 30
  static let textSpacing: CGFloat = 16
  static let buttonHeight: CGFloat = 56
  static let buttonWidth: CGFloat = 340
  static let imageMaxHeight: CGFloat = 350
  static let maxContentWidth: CGFloat = 400
  static let horizontalPadding: CGFloat = 20
  static let textHorizontalPadding: CGFloat = 30
  static let bottomPadding: CGFloat = 40
  static let topPadding: CGFloat = 20
  static let skipButtonPaddingH: CGFloat = 12
  static let skipButtonPaddingV: CGFloat = 6
}

struct OnboardingView: View {
  @Binding var showOnboarding: Bool
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true
  @State private var currentPage = 0

  let pages: [OnboardingPage] = [
    OnboardingPage(
      titleKey: "onboarding_security_title",
      descriptionKey: "onboarding_security_description",
      imageName: "Onboarding1"
    ),
    OnboardingPage(
      titleKey: "onboarding_access_title",
      descriptionKey: "onboarding_access_description",
      imageName: "Onboarding2"
    ),
    OnboardingPage(
      titleKey: "onboarding_simplicity_title",
      descriptionKey: "onboarding_simplicity_description",
      imageName: "Onboarding3"
    ),
  ]

  var body: some View {
    ZStack {
      // Background using AppColors
      AppColors.mainGradient
        .ignoresSafeArea()

      VStack(spacing: 0) {
        // Top Navigation Bar
        HStack(alignment: .top) {
          Spacer()

          Button(action: {
            completeOnboarding()
          }) {
            Text("skip".localized)
              .font(.montserratBody)
              .foregroundColor(.white)
              .padding(.horizontal, OnboardingConstants.skipButtonPaddingH)
              .padding(.vertical, OnboardingConstants.skipButtonPaddingV)
              .background(
                Group {
                  if isLiquidGlassMode {
                    ZStack {
                      RoundedRectangle(cornerRadius: 16)
                        .fill(Color.white.opacity(0.1))
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

                      RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(
                          LinearGradient(
                            stops: [
                              .init(color: .white.opacity(0.5), location: 0),
                              .init(color: .white.opacity(0.2), location: 0.4),
                              .init(color: .white.opacity(0.1), location: 0.6),
                              .init(color: .white.opacity(0.4), location: 1),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                          ),
                          lineWidth: 1
                        )
                    }
                  } else {
                    RoundedRectangle(cornerRadius: 16)
                      .fill(Color.white.opacity(0.1))
                  }
                }
              )
          }
          .buttonStyle(.plain)
          .fixedSize()
        }
        .padding(.horizontal, OnboardingConstants.horizontalPadding)
        .padding(.top, OnboardingConstants.topPadding)

        // Progress Bars - under Skip button
        HStack(spacing: OnboardingConstants.progressBarSpacing) {
          ForEach(0..<pages.count, id: \.self) { index in
            Capsule()
              .fill(index <= currentPage ? Color.white : Color.white.opacity(0.3))
              .frame(height: OnboardingConstants.progressBarHeight)
              .frame(maxWidth: .infinity)
              .animation(.easeInOut, value: currentPage)
          }
        }
        .padding(.horizontal, OnboardingConstants.horizontalPadding)
        .padding(.top, 14)

        Spacer()

        // Content Area
        ZStack {
          ForEach(0..<pages.count, id: \.self) { index in
            if index == currentPage {
              VStack(spacing: OnboardingConstants.contentSpacing) {
                if NSImage(named: pages[index].imageName) != nil {
                  Image(pages[index].imageName)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: OnboardingConstants.imageMaxHeight)
                    .transition(.scale.combined(with: .opacity))
                    .id("image-\(index)")
                } else {
                  Image(systemName: "shield.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: OnboardingConstants.imageMaxHeight)
                    .foregroundColor(.white.opacity(0.5))
                    .transition(.scale.combined(with: .opacity))
                    .id("image-\(index)")
                }

                VStack(spacing: OnboardingConstants.textSpacing) {
                  Text(pages[index].title)
                    .font(.montserratTitle)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)

                  Text(pages[index].description)
                    .font(.montserratBody)
                    .foregroundColor(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, OnboardingConstants.textHorizontalPadding)
                }
                .frame(maxWidth: OnboardingConstants.maxContentWidth)
              }
              .padding(.horizontal)
              .transition(
                .asymmetric(
                  insertion: .move(edge: .trailing).combined(with: .opacity),
                  removal: .move(edge: .leading).combined(with: .opacity)
                ))
            }
          }
        }
        .frame(maxWidth: .infinity)

        Spacer()

        Button(action: {
          if currentPage < pages.count - 1 {
            withAnimation {
              currentPage += 1
            }
          } else {
            completeOnboarding()
          }
        }) {
          Text(currentPage < pages.count - 1 ? "next".localized : "start".localized)
            .font(.montserratButton)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: OnboardingConstants.buttonHeight)
            .background(
              LinearGradient(
                gradient: Gradient(colors: [
                  Color(red: 0.36, green: 0.30, blue: 1.0),
                  Color(red: 0.49, green: 0.29, blue: 0.93),
                ]),
                startPoint: .leading,
                endPoint: .trailing
              )
            )
            .cornerRadius(16)
            .shadow(
              color: Color(red: 0.36, green: 0.30, blue: 1.0).opacity(0.4), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .frame(width: OnboardingConstants.buttonWidth)
        .padding(.bottom, OnboardingConstants.bottomPadding)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private func completeOnboarding() {
    UserDefaults.standard.set(true, forKey: "hasSeenOnboarding")
    showOnboarding = false
  }
}

#Preview("Onboarding") {
  OnboardingView(showOnboarding: .constant(true))
    .frame(width: 393, height: 852)
}
