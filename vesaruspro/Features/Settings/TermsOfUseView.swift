import AppKit
import SwiftUI
import WebKit

struct TermsOfUseView: View {
  @Environment(\.dismiss) private var dismiss
  @ObservedObject private var remoteConfigManager = RemoteConfigManager.shared

  var body: some View {
    ZStack {
      AppBackground()

      VStack(spacing: 20) {
        // Header
        HStack {
          Text("Terms of Use")
            .font(.system(size: 24, weight: .bold))
            .foregroundColor(.white)

          Spacer()

          Button(action: { dismiss() }) {
            Image(systemName: "xmark.circle.fill")
              .font(.system(size: 28))
              .foregroundColor(.white.opacity(0.7))
          }
          .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)

        // Content - Web View or Fallback
        if let termsURL = remoteConfigManager.globalSettings?.usageRulesURL,
          !termsURL.isEmpty,
          let url = URL(string: termsURL)
        {
          WebViewContainer(url: url)
            .onAppear {
              print("[TermsOfUse] Loading from Firebase: \(termsURL)")
            }
        } else {
          // Fallback content
          ScrollView {
            VStack(alignment: .leading, spacing: 16) {
              Text("Last updated: January 2025")
                .font(.caption)
                .foregroundColor(.white.opacity(0.6))

              Group {
                Text("1. Acceptance of Terms")
                  .font(.headline)
                  .foregroundColor(.white)

                Text(
                  "By using VezarusPro VPN service, you agree to be bound by these Terms of Use."
                )
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
              }

              Group {
                Text("2. Service Description")
                  .font(.headline)
                  .foregroundColor(.white)

                Text(
                  "VezarusPro provides VPN services to secure your internet connection and protect your privacy."
                )
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
              }

              Group {
                Text("3. User Responsibilities")
                  .font(.headline)
                  .foregroundColor(.white)

                Text(
                  "You are responsible for maintaining the confidentiality of your account and for all activities under your account."
                )
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
              }

              Group {
                Text("4. Prohibited Activities")
                  .font(.headline)
                  .foregroundColor(.white)

                Text(
                  "You agree not to use the service for any illegal activities or to violate any laws."
                )
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
              }

              Group {
                Text("5. Termination")
                  .font(.headline)
                  .foregroundColor(.white)

                Text(
                  "We reserve the right to terminate your access to the service at any time for violation of these terms."
                )
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
              }
            }
            .padding(.horizontal, 20)
          }
        }

        Spacer()
      }
    }
  }
}

#Preview("Terms of Use") {
  TermsOfUseView()
    .frame(width: 393, height: 852)
}

// MARK: - WebView Container (defined in PrivacyPolicyView.swift)
// Using the same WebViewContainer from PrivacyPolicyView
