import SwiftUI

struct LanguageSelectorView: View {
  @Environment(\.dismiss) var dismiss
  @StateObject private var languageManager = LanguageManager.shared

  var body: some View {
    ZStack {
      // Background
      AppBackground()

      VStack(spacing: 0) {
        // Header
        HStack {
          Button(action: {
            dismiss()
          }) {
            Image(systemName: "xmark")
              .font(.system(size: 18))
              .foregroundColor(.white)
              .frame(width: 40, height: 40)
          }

          Spacer()

          Text("language".localizedDynamic)
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white)

          Spacer()

          // Placeholder for symmetry
          Color.clear
            .frame(width: 40, height: 40)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 30)

        // Language List
        ScrollView {
          VStack(spacing: 12) {
            ForEach(languageManager.availableLanguages, id: \.code) { language in
              LanguageRow(
                flag: language.flag,
                name: language.name,
                code: language.code,
                isSelected: languageManager.currentLanguage == language.code
              ) {
                withAnimation {
                  languageManager.setLanguage(language.code)
                }

                // Close with small delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                  dismiss()
                }
              }
            }
          }
          .padding(.horizontal, 20)
        }

        Spacer()
      }
    }
  }
}

struct LanguageRow: View {
  let flag: String
  let name: String
  let code: String
  let isSelected: Bool
  let action: () -> Void

  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  var body: some View {
    Button(action: action) {
      HStack {
        Text(flag)
          .font(.system(size: 32))
          .frame(width: 50)

        Text(name)
          .font(.system(size: 16, weight: .medium))
          .foregroundColor(.white)

        Spacer()

        if isSelected {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 24))
            .foregroundColor(AppColors.primary)
        }
      }
      .padding(16)
      .background(
        Group {
          if isLiquidGlassMode {
            ZStack {
              RoundedRectangle(cornerRadius: 16)
                .fill(isSelected ? Color.white.opacity(0.15) : Color.white.opacity(0.1))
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
            .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
          } else {
            RoundedRectangle(cornerRadius: 16)
              .fill(isSelected ? Color.white.opacity(0.15) : Color.white.opacity(0.1))
          }
        }
      )
    }
    .buttonStyle(.plain)
  }
}

#Preview {
  LanguageSelectorView()
}
