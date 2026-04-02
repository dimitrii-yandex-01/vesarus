import AppKit
import SwiftUI

struct AppOutdatedPopup: View {
  var action: () -> Void
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ZStack {
      AppBackground()

      VStack {
        HStack {
          Spacer()
          Button(action: {
            dismiss()
          }) {
            Image(systemName: "xmark")
              .font(.system(size: 16, weight: .medium))
              .foregroundColor(.white.opacity(0.7))
              .frame(width: 32, height: 32)
              .background(
                Circle()
                  .fill(Color.white.opacity(0.1))
              )
          }
          .buttonStyle(.plain)
          .padding(.top, 20)
          .padding(.trailing, 20)
        }
        Spacer()
      }

      VStack(spacing: 0) {
        Image("vezarus_pro_logo")
          .resizable()
          .frame(width: 200 * 0.8, height: 73 * 0.8)
          .aspectRatio(contentMode: .fit)
          .padding(.top, 50)

        Spacer()

        Image("app_outdated_icon")
          .resizable()
          .frame(width: 250, height: 250)
          .aspectRatio(contentMode: .fit)
          .padding(.bottom, 30)

        Text("app_outdated_title".localized)
          .font(.montserratTitle)
          .foregroundColor(.white)
          .padding(.bottom, 10)

        Text("app_outdated_desc".localized)
          .font(.montserratBody)
          .foregroundColor(.white.opacity(0.7))
          .multilineTextAlignment(.center)
          .padding(.horizontal, 20)
          .padding(.bottom, 20)
          .fixedSize(horizontal: false, vertical: true)

        Button(action: action) {
          Text("update_btn".localized)
            .font(.montserratButton)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(
              LinearGradient(
                gradient: Gradient(colors: [
                  Color(hex: "5B4DFF"),
                  Color(hex: "7C4AEE"),
                ]),
                startPoint: .leading,
                endPoint: .trailing
              )
            )
            .cornerRadius(16)
            .shadow(color: Color(hex: "5B4DFF").opacity(0.4), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)

        Spacer()
        Spacer()
      }
      .padding(.horizontal, 40)
    }
    .frame(width: 400, height: 600)
    .clipShape(RoundedRectangle(cornerRadius: 20))
  }
}

#Preview {
  AppOutdatedPopup {
    // Update action
  }
}
