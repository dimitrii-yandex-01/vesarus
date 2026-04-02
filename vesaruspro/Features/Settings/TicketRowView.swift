import SwiftUI

// MARK: - Ticket Row View
struct TicketRowView: View {
  let ticket: SupportTicket
  let refreshTrigger: Int  // Для принудительного обновления
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true
  @ObservedObject private var unreadManager = UnreadMessagesManager.shared

  var body: some View {
    HStack(spacing: 0) {
      // Левая часть - текстовый контент
      VStack(alignment: .leading, spacing: 6) {
        // Название тикета
        Text(ticket.subject)
          .font(.headline)
          .foregroundColor(.white)
          .lineLimit(1)

        // Дата создания
        Text(ticket.formattedCreatedDate)
          .font(.caption)
          .foregroundColor(.gray)

        // Показываем "новое сообщение от поддержки" если есть
        if ticket.hasNewSupportMessage {
          HStack {
            Image(systemName: "exclamationmark.bubble")
              .font(.caption)
              .foregroundColor(.orange)

            Text("support_new_message".localizedDynamic)
              .font(.caption)
              .foregroundColor(.orange)
              .fontWeight(.semibold)
          }
        }

        if let unreadCount = ticket.unreadCount, unreadCount > 0 {
          HStack(spacing: 4) {
            Image(systemName: "envelope.badge")
              .font(.caption)
            Text("\(unreadCount)")
              .font(.caption)
              .fontWeight(.semibold)
          }
          .foregroundColor(.blue)
        }
      }

      Spacer()

      // Правая часть - статус по центру справа
      statusBadge
        .padding(.leading, 8)
    }
    .padding(12)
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
          .shadow(color: Color.black.opacity(0.2), radius: 8, x: 0, y: 4)
        } else {
          RoundedRectangle(cornerRadius: 16)
            .fill(Color.white.opacity(0.08))
        }
      }
    )
  }

  private var statusBadge: some View {
    let isOpen = ticket.status != .closed
    let statusText = isOpen ? "opened_status".localizedDynamic : "closed_status".localizedDynamic
    let statusColor = isOpen ? Color.green : Color.gray

    return Text(statusText)
      .font(.caption)
      .fontWeight(.semibold)
      .foregroundColor(statusColor)
      .padding(.horizontal, 10)
      .padding(.vertical, 4)
      .overlay(
        RoundedRectangle(cornerRadius: 8)
          .stroke(statusColor, lineWidth: 1)
      )
  }

  private var statusColor: Color {
    ticket.status == .closed ? .gray : .green
  }
}
