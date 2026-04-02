import SwiftUI

struct PaywallView: View {
  var body: some View {
    VStack(spacing: 20) {
      Image(systemName: "star.circle.fill")
        .resizable()
        .frame(width: 100, height: 100)
        .foregroundColor(.yellow)

      Text("Subscription Required")
        .font(.title)
        .bold()

      Text("Access to all servers and high speed.")
        .multilineTextAlignment(.center)

      Button("Subscribe Now") {
        // TODO: Implement In-App Purchase
      }
      .buttonStyle(.borderedProminent)
      .padding()
    }
    .padding()
  }
}

#Preview("Paywall") {
  PaywallView()
    .frame(width: 393, height: 852)
}
