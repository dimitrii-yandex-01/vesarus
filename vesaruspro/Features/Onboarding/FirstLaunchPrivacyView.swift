import SwiftUI

/// Экран политики конфиденциальности при первом запуске приложения
struct FirstLaunchPrivacyView: View {
  @Binding var showPrivacyPolicy: Bool
  @AppStorage("hasAcceptedPrivacyPolicy") private var hasAcceptedPrivacyPolicy: Bool = false

  var body: some View {
    GeometryReader { geometry in
      ZStack {
        // Background (same as Splash screen)
        AppBackground()

        // Loading image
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

        VStack(spacing: 0) {
          // Header
          Text("Политика конфиденциальности".localized)
            .font(.system(size: 18, weight: .bold))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .padding(.top, 55)
            .padding(.horizontal, 30)

          // Scrollable Content
          ScrollView {
            VStack(alignment: .leading, spacing: 10) {
              // Intro
              Text(
                "Мы собираем только минимальные технические данные, необходимые для корректной работы приложения."
                  .localized
              )
              .font(.system(size: 12))
              .foregroundColor(.white)

              // Собираемые данные
              VStack(alignment: .leading, spacing: 6) {
                Text("Собираемые данные:".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text(
                  "- Техническая информация об устройстве (тип устройства, версия операционной системы)"
                    .localized
                )
                .font(.system(size: 12))
                .foregroundColor(.white)

                Text(
                  "- Агрегированные и анонимизированные данные об использовании (стабильность приложения и диагностика ошибок)"
                    .localized
                )
                .font(.system(size: 12))
                .foregroundColor(.white)
              }

              // Цели сбора
              VStack(alignment: .leading, spacing: 6) {
                Text("Цели сбора данных:".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text("- Обеспечение стабильной и безопасной работы сервиса".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text("- Идентификация устройства для корректной работы приложения".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text(
                  "- Устранение неисправностей и улучшение производительности приложения".localized
                )
                .font(.system(size: 12))
                .foregroundColor(.white)
              }

              // Не собираем
              VStack(alignment: .leading, spacing: 6) {
                Text("Не собираем:".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text("- Персональные данные".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text("- Данные о посещаемых сайтах и сетевом трафике".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text("- DNS-запросы и историю подключений".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)
              }

              // Передача данных
              VStack(alignment: .leading, spacing: 6) {
                Text("Передача данных:".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text("- Мы не передаём данные третьим лицам".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)
              }

              // Защита данных
              VStack(alignment: .leading, spacing: 6) {
                Text("Защита данных:".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text("- Все данные шифруются при передаче и хранении".localized)
                  .font(.system(size: 12))
                  .foregroundColor(.white)

                Text(
                  "- Доступ к данным строго ограничен и предоставляется только авторизованному персоналу"
                    .localized
                )
                .font(.system(size: 12))
                .foregroundColor(.white)

                Text(
                  "- Мы придерживаемся строгой политики отсутствия логирования и не отслеживаем активность пользователей."
                    .localized
                )
                .font(.system(size: 12))
                .foregroundColor(.white)
              }
            }
            .padding(.horizontal, 30)
            .padding(.top, 30)
            .padding(.bottom, 20)
          }

          // Footer
          VStack(spacing: 16) {
            // Agreement Text
            HStack(alignment: .top, spacing: 8) {
              Text("Нажимая \"Далее\", Вы принимаете".localized)
                .font(.caption)
                .foregroundColor(.white.opacity(0.8))
                + Text(" Политика конфиденциальности".localized)
                .font(.caption)
                .foregroundColor(.blue)
                .underline()
                + Text(" и ".localized)
                .font(.caption)
                .foregroundColor(.white.opacity(0.8))
                + Text("Правила пользования".localized)
                .font(.caption)
                .foregroundColor(.blue)
                .underline()
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 30)

            // Accept Button
            Button(action: acceptPolicy) {
              Text("Далее".localized)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(
                  RoundedRectangle(cornerRadius: 16)
                    .fill(
                      LinearGradient(
                        colors: [
                          Color(red: 0.5, green: 0.3, blue: 0.9),
                          Color(red: 0.4, green: 0.2, blue: 0.8),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                      )
                    )
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 30)
            .padding(.bottom, 30)
          }
        }
      }
    }
    .ignoresSafeArea()
  }

  private func acceptPolicy() {
    hasAcceptedPrivacyPolicy = true
    showPrivacyPolicy = false
  }
}

#Preview("First Launch Privacy Policy") {
  FirstLaunchPrivacyView(showPrivacyPolicy: .constant(true))
    .frame(width: 393, height: 852)
}
