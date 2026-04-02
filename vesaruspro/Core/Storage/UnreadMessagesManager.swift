import AppKit
import Combine
import Foundation
import UserNotifications

/// Manager for tracking unread support messages
class UnreadMessagesManager: ObservableObject {
  static let shared = UnreadMessagesManager()

  @Published var unreadCount: Int = 0

  private let userDefaults = UserDefaults.standard
  private let unreadCountKey = "unreadSupportMessagesCount"
  private let lastReadTimestampsKey = "lastReadTimestamps"
  private let lastNotifiedMessageKey = "lastNotifiedMessageTimestamps"  // Track last notified message per ticket
  private let notificationCenter = UNUserNotificationCenter.current()
  private var lastReadTimestamps: [String: Date] = [:]  // ticketId -> last read date
  private var lastNotifiedMessageTimestamps: [String: Date] = [:]  // ticketId -> last notified message timestamp

  private init() {
    loadLastReadTimestamps()
    loadLastNotifiedMessageTimestamps()
    loadUnreadCount()
    requestNotificationPermission()
  }

  /// Load last notified message timestamps from UserDefaults
  private func loadLastNotifiedMessageTimestamps() {
    if let data = userDefaults.dictionary(forKey: lastNotifiedMessageKey) {
      lastNotifiedMessageTimestamps = data.compactMapValues { value in
        if let timestamp = value as? TimeInterval {
          return Date(timeIntervalSince1970: timestamp)
        }
        return nil
      }
    }
  }

  /// Save last notified message timestamps to UserDefaults
  private func saveLastNotifiedMessageTimestamps() {
    let timestamps = lastNotifiedMessageTimestamps.mapValues { $0.timeIntervalSince1970 }
    userDefaults.set(timestamps, forKey: lastNotifiedMessageKey)
  }

  /// Load last read timestamps from UserDefaults
  private func loadLastReadTimestamps() {
    if let data = userDefaults.dictionary(forKey: lastReadTimestampsKey) {
      lastReadTimestamps = data.compactMapValues { value in
        if let timestamp = value as? TimeInterval {
          return Date(timeIntervalSince1970: timestamp)
        }
        return nil
      }
    }
  }

  /// Save last read timestamps to UserDefaults
  private func saveLastReadTimestamps() {
    let timestamps = lastReadTimestamps.mapValues { $0.timeIntervalSince1970 }
    userDefaults.set(timestamps, forKey: lastReadTimestampsKey)
  }

  /// Request notification permission
  private func requestNotificationPermission() {
    notificationCenter.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
      #if DEBUG
        if let error = error {
          print("UnreadMessagesManager: ERROR requesting notification permission: \(error)")
        } else {
          print("UnreadMessagesManager: Notification permission granted: \(granted)")
        }
      #endif
    }
  }

  /// Load unread count from UserDefaults
  func loadUnreadCount() {
    // Load previously saved count to maintain state across app launches
    // This prevents losing badge count when app restarts
    let savedCount = userDefaults.integer(forKey: unreadCountKey)
    unreadCount = savedCount
    updateAppBadge()

    #if DEBUG
      print("UnreadMessagesManager: Loaded unread count: \(unreadCount)")
    #endif
  }

  /// Update unread count based on tickets
  func updateUnreadCount(from tickets: [SupportTicket]) {
    let previousUnreadCount = unreadCount
    var totalUnread = 0
    var newMessagesToNotify: [(subject: String, ticketId: String, timestamp: Date)] = []

    #if DEBUG
      print("UnreadMessagesManager: updateUnreadCount called with \(tickets.count) tickets")
    #endif

    for ticket in tickets {
      // Check if last message is from support
      guard let lastMessage = ticket.lastMessage,
        lastMessage.isFromSupport
      else {
        #if DEBUG
          if ticket.lastMessage == nil {
            print("UnreadMessagesManager: Ticket \(ticket.id) has no lastMessage")
          } else if let lastMessage = ticket.lastMessage, !lastMessage.isFromSupport {
            print(
              "UnreadMessagesManager: Ticket \(ticket.id) lastMessage is not from support (senderType: \(lastMessage.senderType))"
            )
          }
        #endif
        continue
      }

      // Skip closed tickets - don't show new messages in closed tickets
      guard ticket.status != .closed else {
        #if DEBUG
          print("UnreadMessagesManager: Ticket \(ticket.id) is closed, skipping")
        #endif
        continue
      }

      // Check if ticket was read after last support message
      let lastReadDate = lastReadTimestamps[ticket.id]
      let isUnread: Bool

      if let lastReadDate = lastReadDate {
        // Compare last read time with last message time
        // If last message is newer than last read - it's unread
        isUnread = lastMessage.timestamp > lastReadDate
        #if DEBUG
          print(
            "UnreadMessagesManager: Ticket \(ticket.id) - lastRead: \(lastReadDate), msgTime: \(lastMessage.timestamp), isUnread: \(isUnread)"
          )
        #endif
      } else {
        // Never opened this ticket - it's unread
        isUnread = true
        #if DEBUG
          print("UnreadMessagesManager: Ticket \(ticket.id) - never opened, marking as unread")
        #endif
      }

      if isUnread {
        totalUnread += 1

        // Check if we should notify about this message
        let lastNotifiedDate = lastNotifiedMessageTimestamps[ticket.id]
        let shouldNotify: Bool

        if let lastNotifiedDate = lastNotifiedDate {
          // Only notify if this message is newer than last notified message
          shouldNotify = lastMessage.timestamp > lastNotifiedDate
          #if DEBUG
            print(
              "UnreadMessagesManager: Ticket \(ticket.id) - lastNotified: \(lastNotifiedDate), msgTime: \(lastMessage.timestamp), shouldNotify: \(shouldNotify)"
            )
          #endif
        } else {
          // Never notified about this ticket - notify
          shouldNotify = true
          #if DEBUG
            print("UnreadMessagesManager: Ticket \(ticket.id) - never notified, will notify")
          #endif
        }

        if shouldNotify {
          #if DEBUG
            print(
              "UnreadMessagesManager: Adding notification for ticket \(ticket.id): \(ticket.subject)"
            )
          #endif
          newMessagesToNotify.append(
            (subject: ticket.subject, ticketId: ticket.id, timestamp: lastMessage.timestamp))
        }
      }
    }

    #if DEBUG
      print(
        "UnreadMessagesManager: Total unread: \(totalUnread), notifications to show: \(newMessagesToNotify.count)"
      )
    #endif

    DispatchQueue.main.async {
      self.unreadCount = totalUnread
      self.saveUnreadCount()
      self.updateAppBadge()

      #if DEBUG
        print("UnreadMessagesManager: Showing \(newMessagesToNotify.count) notifications")
      #endif

      // Show notifications for all new messages
      for message in newMessagesToNotify {
        self.showNotification(
          for: message.subject, ticketId: message.ticketId, messageTimestamp: message.timestamp)
      }
    }
  }

  /// Show system notification for new message
  private func showNotification(for ticketSubject: String, ticketId: String, messageTimestamp: Date)
  {
    #if DEBUG
      print("UnreadMessagesManager: Attempting to show notification for: \(ticketSubject)")
    #endif

    // Проверяем разрешения
    notificationCenter.getNotificationSettings { [weak self] settings in
      guard let self = self else { return }

      #if DEBUG
        print(
          "UnreadMessagesManager: Notification authorization status: \(settings.authorizationStatus.rawValue)"
        )
      #endif

      guard settings.authorizationStatus == .authorized else {
        #if DEBUG
          print(
            "UnreadMessagesManager: Notifications not authorized, status: \(settings.authorizationStatus.rawValue)"
          )
        #endif
        // Запрашиваем разрешения если еще не дали
        if settings.authorizationStatus == .notDetermined {
          self.requestNotificationPermission()
        }
        return
      }

      let content = UNMutableNotificationContent()
      content.title = "support_new_message".localizedDynamic
      content.body = ticketSubject
      content.sound = .default

      let request = UNNotificationRequest(
        identifier: UUID().uuidString,
        content: content,
        trigger: nil  // Show immediately
      )

      #if DEBUG
        print("UnreadMessagesManager: Adding notification request")
      #endif

      self.notificationCenter.add(request) { [weak self] error in
        guard let self = self else { return }

        if let error = error {
          #if DEBUG
            print("UnreadMessagesManager: ERROR adding notification: \(error)")
          #endif
        } else {
          #if DEBUG
            print("UnreadMessagesManager: Notification added successfully for ticket \(ticketId)")
          #endif
          // Сохраняем timestamp ТОЛЬКО после успешного показа уведомления
          DispatchQueue.main.async {
            self.lastNotifiedMessageTimestamps[ticketId] = messageTimestamp
            self.saveLastNotifiedMessageTimestamps()
            #if DEBUG
              print(
                "UnreadMessagesManager: Saved lastNotified timestamp for ticket \(ticketId): \(messageTimestamp)"
              )
            #endif
          }
        }
      }
    }
  }

  /// Mark ticket as read
  func markTicketAsRead(ticketId: String) {
    let now = Date()
    lastReadTimestamps[ticketId] = now
    saveLastReadTimestamps()

    #if DEBUG
      print("UnreadMessagesManager: Marked ticket \(ticketId) as read at \(now)")
    #endif

    // Пересчитываем unreadCount после пометки как прочитанное
    if unreadCount > 0 {
      unreadCount -= 1
      saveUnreadCount()
      updateAppBadge()
      #if DEBUG
        print("UnreadMessagesManager: Decreased unread count to \(unreadCount)")
      #endif
    }

    // Уведомляем об изменении состояния (чтобы UI обновилось)
    DispatchQueue.main.async {
      self.objectWillChange.send()
    }
  }

  /// Save unread count to UserDefaults
  private func saveUnreadCount() {
    userDefaults.set(unreadCount, forKey: unreadCountKey)
  }

  /// Update app icon badge
  private func updateAppBadge() {
    DispatchQueue.main.async {
      NSApp.dockTile.badgeLabel = self.unreadCount > 0 ? "\(self.unreadCount)" : nil
    }
  }

  /// Reset unread count
  func resetUnreadCount() {
    unreadCount = 0
    saveUnreadCount()
    updateAppBadge()
  }

  /// Get last read timestamp for a ticket
  func getLastReadTimestamp(for ticketId: String) -> Date {
    return lastReadTimestamps[ticketId] ?? Date.distantPast
  }

  /// Force refresh tickets and update unread count
  func forceRefreshTickets() {
    #if DEBUG
      print("UnreadMessagesManager: Force refreshing tickets")
    #endif

    // Обновляем тикеты с сервера для получения актуального состояния
    NotificationCenter.default.post(name: NSNotification.Name("RefreshTickets"), object: nil)
  }

  /// Reset notification timestamp for a ticket to allow re-notification
  func resetNotificationTimestamp(for ticketId: String) {
    lastNotifiedMessageTimestamps.removeValue(forKey: ticketId)
    saveLastNotifiedMessageTimestamps()
    #if DEBUG
      print("UnreadMessagesManager: Reset notification timestamp for ticket \(ticketId)")
    #endif
  }
}
