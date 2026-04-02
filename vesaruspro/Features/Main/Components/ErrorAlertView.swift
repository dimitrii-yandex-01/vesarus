import SwiftUI

struct ErrorAlertView: View {
  let errorMessage: String
  let onDismiss: () -> Void
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  var body: some View {
    VStack {
      Spacer()
      VStack(spacing: 16) {
        Image(systemName: "network.slash")
          .font(.system(size: UIConstants.Icon.largeIconSize))
          .foregroundColor(.orange)

        Text("setup_required".localizedDynamic)
          .font(.montserrat(size: 20, weight: .bold))
          .foregroundColor(.white)

        Text("vpn_setup_message".localizedDynamic)
          .font(.montserrat(size: 14))
          .foregroundColor(.white.opacity(UIConstants.Opacity.secondary))
          .multilineTextAlignment(.center)
          .padding(.horizontal, UIConstants.Spacing.topBarHorizontal)

        Button("got_it".localizedDynamic) {
          withAnimation {
            onDismiss()
          }
        }
        .primaryButtonStyle()
      }
      .padding(30)
      .liquidGlassCard(isEnabled: isLiquidGlassMode, cornerRadius: UIConstants.Card.cornerRadius)
      .shadow(color: Color.black.opacity(0.4), radius: 20, x: 0, y: 10)
      .padding(.horizontal, UIConstants.Spacing.sectionSpacing)
      Spacer()
    }
    .background(Color.black.opacity(0.5).ignoresSafeArea())
    .transition(.opacity)
  }
}

#Preview("Error Alert") {
  ErrorAlertView(
    errorMessage: "Connection failed. Please try again.",
    onDismiss: {}
  )
  .frame(width: 393, height: 852)
}
