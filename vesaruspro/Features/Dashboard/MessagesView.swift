import Combine
import SwiftUI

struct Message: Identifiable, Codable {
  let id: String
  let title: String
  let body: String
  let timestamp: Date
  let isRead: Bool

  enum CodingKeys: String, CodingKey {
    case id, title, body, timestamp, isRead
  }

  init(id: String, title: String, body: String, timestamp: Date, isRead: Bool) {
    self.id = id
    self.title = title
    self.body = body
    self.timestamp = timestamp
    self.isRead = isRead
  }

  init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    title = try container.decode(String.self, forKey: .title)
    body = try container.decode(String.self, forKey: .body)
    timestamp = try container.decode(Date.self, forKey: .timestamp)
    isRead = try container.decode(Bool.self, forKey: .isRead)
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(title, forKey: .title)
    try container.encode(body, forKey: .body)
    try container.encode(timestamp, forKey: .timestamp)
    try container.encode(isRead, forKey: .isRead)
  }
}

class MessagesManager: NSObject, ObservableObject {
  @Published var messages: [Message] = []
  @Published var unreadCount: Int = 0

  static let shared = MessagesManager()

  private let messagesKey = "savedMessages"

  override init() {
    super.init()
    loadMessages()
    // NOTE: Do NOT set Messaging.messaging().delegate here —
    // AppDelegate owns that delegate for FCM token registration.
  }

  func addMessage(_ message: Message) {
    DispatchQueue.main.async {
      // Primary dedup: same FCM message ID
      if self.messages.contains(where: { $0.id == message.id }) {
        #if DEBUG
          print("[Messages] Duplicate by ID, skipping: \(message.id)")
        #endif
        return
      }
      // Secondary dedup: same title+body within 5 seconds (UUID fallback)
      let fiveSecondsAgo = Date().addingTimeInterval(-5)
      if self.messages.contains(where: {
        $0.title == message.title && $0.body == message.body && $0.timestamp > fiveSecondsAgo
      }) {
        #if DEBUG
          print("[Messages] Duplicate by content+time, skipping")
        #endif
        return
      }
      self.messages.insert(message, at: 0)
      self.unreadCount += 1
      self.saveMessages()
    }
  }

  func markAsRead(_ message: Message) {
    if let index = messages.firstIndex(where: { $0.id == message.id }) {
      messages[index] = Message(
        id: message.id,
        title: message.title,
        body: message.body,
        timestamp: message.timestamp,
        isRead: true
      )
      unreadCount = max(0, unreadCount - 1)
      saveMessages()
    }
  }

  func deleteMessage(_ message: Message) {
    messages.removeAll { $0.id == message.id }
    saveMessages()
  }

  func clearAllMessages() {
    messages.removeAll()
    unreadCount = 0
    saveMessages()
  }

  private func saveMessages() {
    if let encoded = try? JSONEncoder().encode(messages) {
      UserDefaults.standard.set(encoded, forKey: messagesKey)
    }
  }

  private func loadMessages() {
    if let saved = UserDefaults.standard.data(forKey: messagesKey),
      let decoded = try? JSONDecoder().decode([Message].self, from: saved)
    {
      messages = decoded
      unreadCount = messages.filter { !$0.isRead }.count
    }
  }
}

struct MessagesView: View {
  @ObservedObject private var messagesManager = MessagesManager.shared
  var onBack: (() -> Void)? = nil

  var body: some View {
    ZStack {
      AppBackground()
        .ignoresSafeArea()

      VStack(spacing: 0) {
        // Header
        HStack {
          Button(action: { onBack?() }) {
            Image(systemName: "xmark")
              .font(.system(size: 16, weight: .medium))
              .foregroundColor(.white)
              .frame(width: 36, height: 36)
              .background(Circle().fill(Color.white.opacity(0.1)))
          }
          .buttonStyle(.plain)

          Spacer()

          Text("messages".localized)
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white)

          Spacer()

          if !messagesManager.messages.isEmpty {
            Button(action: { messagesManager.clearAllMessages() }) {
              Image(systemName: "trash")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white.opacity(0.1)))
            }
            .buttonStyle(.plain)
          } else {
            Color.clear.frame(width: 36, height: 36)
          }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 24)

        if messagesManager.messages.isEmpty {
          Spacer()
          VStack(spacing: 16) {
            Image(systemName: "bell.slash")
              .font(.system(size: 48))
              .foregroundColor(.white.opacity(0.4))

            Text("no_messages".localized)
              .font(.system(size: 18, weight: .medium))
              .foregroundColor(.white)
              .multilineTextAlignment(.center)
          }
          .padding(.horizontal, 32)
          Spacer()
        } else {
          ScrollView {
            LazyVStack(spacing: 10) {
              ForEach(messagesManager.messages) { message in
                MessageRowView(
                  message: message,
                  onRead: { messagesManager.markAsRead(message) },
                  onDelete: { messagesManager.deleteMessage(message) }
                )
              }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
          }
        }
      }
    }
  }
}

struct MessageRowView: View {
  let message: Message
  let onRead: () -> Void
  let onDelete: () -> Void

  @State private var showDetail: Bool = false

  var body: some View {
    Button(action: {
      showDetail = true
      if !message.isRead { onRead() }
    }) {
      HStack(spacing: 12) {
        Circle()
          .fill(message.isRead ? Color.clear : Color.blue)
          .frame(width: 8, height: 8)

        VStack(alignment: .leading, spacing: 6) {
          Text(message.title)
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .lineLimit(1)

          Text(message.body)
            .font(.system(size: 14))
            .foregroundColor(.white.opacity(0.8))
            .lineLimit(2)

          Text(formattedDate(message.timestamp))
            .font(.system(size: 12, weight: .light))
            .foregroundColor(.white.opacity(0.6))
        }

        Spacer()

        Image(systemName: "chevron.right")
          .font(.system(size: 13, weight: .medium))
          .foregroundColor(.white.opacity(0.3))
      }
      .padding(14)
      .background(Color.white.opacity(0.08))
      .cornerRadius(16)
    }
    .buttonStyle(.plain)
    .contextMenu {
      Button(role: .destructive) {
        onDelete()
      } label: {
        Label("delete".localized, systemImage: "trash")
      }
    }
    .sheet(isPresented: $showDetail) {
      MessageDetailView(message: message)
    }
  }

  private func formattedDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    let calendar = Calendar.current
    if calendar.isDateInToday(date) {
      formatter.timeStyle = .short
      formatter.dateStyle = .none
    } else if calendar.isDateInYesterday(date) {
      return "yesterday".localized
    } else {
      formatter.dateStyle = .short
      formatter.timeStyle = .none
    }
    return formatter.string(from: date)
  }
}

// MARK: - Message Detail View

struct MessageDetailView: View {
  let message: Message
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    ZStack {
      AppBackground()
        .ignoresSafeArea()

      VStack(spacing: 0) {
        HStack {
          Button(action: { dismiss() }) {
            Image(systemName: "xmark")
              .font(.system(size: 16, weight: .medium))
              .foregroundColor(.white)
              .frame(width: 36, height: 36)
              .background(Circle().fill(Color.white.opacity(0.1)))
          }
          .buttonStyle(.plain)

          Spacer()

          Text(formattedDate(message.timestamp))
            .font(.system(size: 14))
            .foregroundColor(.white.opacity(0.5))
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 20)

        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            Text(message.title)
              .font(.system(size: 20, weight: .semibold))
              .foregroundColor(.white)
              .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle()
              .fill(Color.white.opacity(0.1))
              .frame(height: 1)

            Text(message.body)
              .font(.system(size: 16))
              .foregroundColor(.white.opacity(0.85))
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .padding(20)
        }
      }
    }
    .preferredColorScheme(.dark)
    .frame(minWidth: 360, minHeight: 400)
  }

  private func formattedDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short
    return formatter.string(from: date)
  }
}

#Preview {
  MessagesView()
    .preferredColorScheme(.dark)
}
