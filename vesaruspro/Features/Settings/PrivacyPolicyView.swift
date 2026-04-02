import AppKit
import SwiftUI
import WebKit

struct PrivacyPolicyView: View {
  @Environment(\.dismiss) private var dismiss
  @ObservedObject private var remoteConfigManager = RemoteConfigManager.shared
  @State private var isLoadingWebView = true

  var body: some View {
    ZStack {
      AppBackground()

      VStack(spacing: 20) {
        // Header
        HStack {
          Text("Privacy Policy")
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
        if let privacyURL = remoteConfigManager.globalSettings?.privacyPolicyURL,
          !privacyURL.isEmpty,
          let url = URL(string: privacyURL)
        {
          WebViewContainer(url: url)
            .onAppear {
              print("[PrivacyPolicy] Loading from Firebase: \(privacyURL)")
            }
        } else {
          // Fallback content
          ScrollView {
            VStack(alignment: .leading, spacing: 16) {
              Text("Last updated: January 2025")
                .font(.caption)
                .foregroundColor(.white.opacity(0.6))

              Group {
                Text("1. Information We Collect")
                  .font(.headline)
                  .foregroundColor(.white)

                Text(
                  "We collect information necessary to provide VPN services, including device identifiers and usage statistics."
                )
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
              }

              Group {
                Text("2. How We Use Your Information")
                  .font(.headline)
                  .foregroundColor(.white)

                Text(
                  "Your information is used solely to provide and improve our VPN services. We do not sell or share your personal data with third parties."
                )
                .font(.body)
                .foregroundColor(.white.opacity(0.8))
              }

              Group {
                Text("3. Data Security")
                  .font(.headline)
                  .foregroundColor(.white)

                Text("We implement industry-standard security measures to protect your data.")
                  .font(.body)
                  .foregroundColor(.white.opacity(0.8))
              }

              Group {
                Text("4. Contact Us")
                  .font(.headline)
                  .foregroundColor(.white)

                Text("If you have any questions about this Privacy Policy, please contact us.")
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

#Preview("Privacy Policy") {
  PrivacyPolicyView()
    .frame(width: 393, height: 852)
}

// MARK: - WebView Container

struct WebViewContainer: NSViewRepresentable {
  let url: URL

  func makeNSView(context: Context) -> WKWebView {
    let webView = WKWebView()
    let request = URLRequest(url: url)
    webView.load(request)
    return webView
  }

  func updateNSView(_ nsView: WKWebView, context: Context) {}
}
