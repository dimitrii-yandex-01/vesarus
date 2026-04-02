import AppKit
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - Simple Ticket Detail View
struct SimpleTicketDetailView: View {
  let ticket: SupportTicket
  let onTicketUpdated: (() -> Void)?
  let refreshParentList: (() -> Void)?
  let onBack: (() -> Void)?
  let onCreateNewTicket: (() -> Void)?

  @Environment(\.dismiss) private var dismiss
  @State private var newMessage = ""
  @State private var isSending = false
  @State private var messages: [TicketMessage] = []
  @State private var isLoading = false
  @State private var isClosing = false
  @State private var showingCloseConfirmation = false
  @State private var currentTicketStatus: SupportTicket.TicketStatus
  @State private var selectedImage: NSImage?
  @State private var showingImagePicker = false
  @State private var refreshTimer: Timer?
  @State private var lastMessageTimestamp: Date?
  @State private var notificationToken: NSObjectProtocol? = nil
  @ObservedObject var unreadManager = UnreadMessagesManager.shared

  init(
    ticket: SupportTicket, onTicketUpdated: (() -> Void)? = nil,
    refreshParentList: (() -> Void)? = nil, onBack: (() -> Void)? = nil,
    onCreateNewTicket: (() -> Void)? = nil
  ) {
    self.ticket = ticket
    self.onTicketUpdated = onTicketUpdated
    self.refreshParentList = refreshParentList
    self.onBack = onBack
    self.onCreateNewTicket = onCreateNewTicket
    self._currentTicketStatus = State(initialValue: ticket.status)
    // Инициализируем из кеша - сразу показываем сохранённые сообщения
    let cached = SupportTicketService.shared.cachedMessages[ticket.id] ?? []
    self._messages = State(initialValue: cached)
  }

  var body: some View {
    ZStack {
      AppBackground()

      VStack(spacing: 0) {
        // Custom header
        VStack(spacing: 8) {
          HStack(spacing: 12) {
            Button(action: {
              onBack?()
            }) {
              Image(systemName: "chevron.left")
                .foregroundColor(.white)
                .font(.system(size: 20, weight: .medium))
                .frame(width: 44, height: 44)
                .background(
                  Circle()
                    .fill(Color.white.opacity(0.1))
                    .background(.ultraThinMaterial, in: Circle())
                )
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
              Text(ticket.subject)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)

              let ticketInfo =
                "ticket_number_date".localizedDynamic + " \(ticket.id) " + "from".localizedDynamic
                + " " + ticket.formattedCreatedDate
              Text(ticketInfo)
                .font(.system(size: 14))
                .foregroundColor(.white.opacity(0.6))
            }

            Spacer()
          }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 16)

        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 16) {
              // Messages list
              if isLoading {
                ProgressView()
                  .tint(.white)
                  .padding(.top, 40)
              } else if messages.isEmpty {
                VStack(spacing: 8) {
                  Text("no_messages_yet".localizedDynamic)
                    .foregroundColor(.gray)
                    .font(.body)
                    .padding(.top, 40)
                }
              } else {
                LazyVStack(spacing: 12) {
                  ForEach(messages, id: \.id) { message in
                    MessageBubbleView(message: message)
                      .id(message.id)
                  }
                }
                .padding(.top, 8)
              }

              // Ticket closed status (if closed)
              if currentTicketStatus == .closed {
                VStack(spacing: 16) {
                  Spacer(minLength: 40)

                  VStack(spacing: 12) {
                    Text("ticket_closed".localizedDynamic)
                      .font(.system(size: 18, weight: .semibold))
                      .foregroundColor(.white)

                    Text("create_new_ticket_if_needed".localizedDynamic)
                      .font(.system(size: 16))
                      .foregroundColor(.white.opacity(0.7))
                      .multilineTextAlignment(.center)
                  }
                  .padding(.vertical, 24)
                  .padding(.horizontal, 20)
                  .background(
                    RoundedRectangle(cornerRadius: 16)
                      .fill(Color.white.opacity(0.1))
                      .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                  )

                  // New ticket button
                  Button(action: {
                    onCreateNewTicket?()
                  }) {
                    Text("new_ticket".localizedDynamic)
                      .font(.system(size: 18, weight: .semibold))
                      .foregroundColor(.white)
                      .frame(maxWidth: .infinity)
                      .frame(height: 56)
                      .background(
                        RoundedRectangle(cornerRadius: 16)
                          .fill(
                            LinearGradient(
                              gradient: Gradient(colors: [
                                Color(red: 0.4, green: 0.3, blue: 0.9),
                                Color(red: 0.3, green: 0.2, blue: 0.8),
                              ]),
                              startPoint: .topLeading,
                              endPoint: .bottomTrailing
                            )
                          )
                      )
                  }
                  .buttonStyle(.plain)

                  Spacer(minLength: 20)
                }
              }
            }
          }
          .padding(20)
          .onChange(of: messages.count) { oldValue, newValue in
            if let lastMessage = messages.last {
              withAnimation {
                proxy.scrollTo(lastMessage.id, anchor: .bottom)
              }
            }
          }
          .onAppear {
            if let lastMessage = messages.last {
              DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation {
                  proxy.scrollTo(lastMessage.id, anchor: .bottom)
                }
              }
            }
          }
        }

        // Reply field - показываем только для открытых тикетов
        if currentTicketStatus != .closed {
          VStack(spacing: 12) {
            // Превью выбранного изображения
            if let selectedImage = selectedImage {
              HStack {
                Image(nsImage: selectedImage)
                  .resizable()
                  .aspectRatio(contentMode: .fit)
                  .frame(height: 80)
                  .clipped()
                  .cornerRadius(8)

                VStack(alignment: .leading, spacing: 4) {
                  Text("selected_image".localizedDynamic)
                    .foregroundColor(.white)
                    .font(.system(size: 14))
                  Text("image.png")
                    .foregroundColor(.white.opacity(0.6))
                    .font(.system(size: 12))
                }

                Spacer()

                Button(action: { self.selectedImage = nil }) {
                  Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.red)
                    .font(.title2)
                }
                .buttonStyle(.plain)
              }
              .padding(12)
              .background(
                RoundedRectangle(cornerRadius: 8)
                  .fill(Color.white.opacity(0.1))
              )
            }

            HStack(spacing: 12) {
              TextField("type_message".localizedDynamic, text: $newMessage, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .foregroundColor(.white)
                .lineLimit(1...5)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 44)
                .background(
                  RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(0.15))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                )
                .disabled(isSending)

              Button(action: { showingImagePicker = true }) {
                Image(systemName: "paperclip")
                  .font(.system(size: 20))
                  .foregroundColor(isSending ? .gray : .white.opacity(0.8))
              }
              .buttonStyle(.plain)
              .disabled(isSending)

              Button(action: sendMessage) {
                Image(systemName: "arrow.up.circle.fill")
                  .font(.system(size: 32))
                  .foregroundColor(newMessage.isEmpty && selectedImage == nil ? .gray : .white)
              }
              .buttonStyle(.plain)
              .disabled((newMessage.isEmpty && selectedImage == nil) || isSending)
            }
          }
          .padding(20)
        }
      }
    }
    .onAppear {
      // Сразу помечаем тикет как прочитанный при открытии
      unreadManager.markTicketAsRead(ticketId: ticket.id)

      // Загружаем сообщения только если кеш пустой или это первое открытие
      if messages.isEmpty {
        loadMessages()
      } else {
        // Если есть кешированные данные, проверяем только обновления
        loadMessages(markAsReadAfterDelay: false)
      }
      startAutoRefresh()
    }
    .onDisappear {
      stopAutoRefresh()
    }
    .alert("close_ticket".localizedDynamic, isPresented: $showingCloseConfirmation) {
      Button("cancel".localizedDynamic, role: .cancel) {}
      Button("close_ticket".localizedDynamic, role: .destructive) {
        closeTicket()
      }
    } message: {
      Text("close_ticket_confirmation".localizedDynamic)
    }
    .fileImporter(
      isPresented: $showingImagePicker,
      allowedContentTypes: [.image],
      allowsMultipleSelection: false
    ) { result in
      handleImageSelection(result)
    }
  }

  // MARK: - Private Methods

  private func loadMessages(markAsReadAfterDelay: Bool = true) {
    #if DEBUG
      print(
        "LOAD_MESSAGES: called, markAsRead=\(markAsReadAfterDelay), isSending=\(isSending), messages.count=\(messages.count)"
      )
    #endif

    // Во время отправки не обновляем список — чтобы не перезаписать оптимистичное сообщение
    guard !isSending else {
      #if DEBUG
        print("LOAD_MESSAGES: skipped — isSending=true")
      #endif
      return
    }

    if markAsReadAfterDelay {
      // Показываем спиннер только если нет кешированных сообщений
      if messages.isEmpty {
        isLoading = true
      }

      // Таймаут для индикатора загрузки (защита от зависания)
      DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
        if self.isLoading {
          self.isLoading = false
        }
      }
    }

    SupportTicketService.shared.getTicketMessages(ticketId: ticket.id) { result in
      DispatchQueue.main.async {
        if markAsReadAfterDelay {
          self.isLoading = false
        }

        switch result {
        case .success(let loadedMessages):
          #if DEBUG
            print(
              "LOAD_MESSAGES: success, loaded=\(loadedMessages.count), current=\(self.messages.count), isSending=\(self.isSending)"
            )
          #endif

          if !markAsReadAfterDelay && !loadedMessages.isEmpty {
            if let lastMessage = loadedMessages.last, lastMessage.isFromSupport {
              if let lastTimestamp = self.lastMessageTimestamp {
                if lastMessage.timestamp > lastTimestamp {
                  self.showNotificationForNewMessage()
                }
              }
              self.lastMessageTimestamp = lastMessage.timestamp
            }
          }

          let oldCount = self.messages.count

          // Инкрементальное обновление - добавляем только новые сообщения
          if self.messages.isEmpty {
            // Если массив пустой - загружаем все
            self.messages = loadedMessages
            #if DEBUG
              print("LOAD_MESSAGES: Loaded all \(loadedMessages.count) messages (cache was empty)")
            #endif
          } else {
            // Находим новые сообщения и добавляем их
            let existingIds = Set(self.messages.map { $0.id })
            let newMessages = loadedMessages.filter { !existingIds.contains($0.id) }

            if !newMessages.isEmpty {
              #if DEBUG
                print("LOAD_MESSAGES: Adding \(newMessages.count) new messages")
              #endif
              self.messages.append(contentsOf: newMessages)
              // Сортируем по времени на всякий случай
              self.messages.sort { $0.timestamp < $1.timestamp }
            } else {
              #if DEBUG
                print("LOAD_MESSAGES: No new messages found")
              #endif
            }
          }

          if oldCount == 0 && !loadedMessages.isEmpty {
            if let lastMessage = loadedMessages.last {
              self.lastMessageTimestamp = lastMessage.timestamp
            }
          }

        case .failure(let error):
          #if DEBUG
            print("LOAD_MESSAGES: FAILED - \(error)")
          #endif
          if self.messages.isEmpty {
            self.messages = []
          }
        }
      }
    }
  }

  private func sendMessage() {
    guard !newMessage.isEmpty || selectedImage != nil else {
      #if DEBUG
        print("DEBUG: sendMessage blocked - both newMessage and selectedImage are empty")
      #endif
      return
    }

    #if DEBUG
      print(
        "DEBUG: sendMessage called - message: '\(newMessage)', hasImage: \(selectedImage != nil)")
    #endif

    isSending = true
    let messageText = newMessage
    let imageToSend = selectedImage
    newMessage = ""
    selectedImage = nil

    // НОВАЯ ЛОГИКА: если есть И текст И картинка - отправляем два отдельных сообщения
    let hasText = !messageText.isEmpty
    let hasImage = imageToSend != nil

    if hasText && hasImage {
      // Случай 1: Текст + Картинка -> отправляем сначала текст, потом картинку
      #if DEBUG
        print("DEBUG: Sending text + image as TWO separate messages")
      #endif

      // Создаем временное текстовое сообщение
      let tempTextMessage = TicketMessage(
        id: "temp_text_\(UUID().uuidString)",
        senderType: "user",
        senderId: APIClient.getDeviceID(),
        messageType: "text",
        content: messageText,
        metadata: nil,
        replyToMessageId: nil,
        mediaUrl: nil,
        createdAt: ISO8601DateFormatter().string(from: Date())
      )
      self.messages.append(tempTextMessage)

      // Создаем временное сообщение с картинкой
      let tempImageMessage = TicketMessage(
        id: "temp_image_\(UUID().uuidString)",
        senderType: "user",
        senderId: APIClient.getDeviceID(),
        messageType: "media",
        content: "",
        metadata: nil,
        replyToMessageId: nil,
        mediaUrl: nil,
        createdAt: ISO8601DateFormatter().string(from: Date())
      )
      self.messages.append(tempImageMessage)

      // Сначала отправляем текст
      SupportTicketService.shared.sendMessage(ticketId: ticket.id, message: messageText) {
        textResult in
        DispatchQueue.main.async {
          switch textResult {
          case .success:
            #if DEBUG
              print("DEBUG: Text message sent successfully, now sending image...")
            #endif

            // Текст отправлен, теперь отправляем картинку
            self.sendImageOnly(image: imageToSend!, tempImageMessage: tempImageMessage)

          case .failure(let error):
            #if DEBUG
              print("DEBUG: Failed to send text message: \(error)")
            #endif

            // Удаляем оба временных сообщения при ошибке
            self.messages.removeAll { $0.id == tempTextMessage.id || $0.id == tempImageMessage.id }
            self.newMessage = messageText
            self.selectedImage = imageToSend
            self.isSending = false
          }
        }
      }

    } else if hasImage {
      // Случай 2: Только картинка (без текста)
      #if DEBUG
        print("DEBUG: Sending image only")
      #endif

      let tempImageMessage = TicketMessage(
        id: "temp_image_\(UUID().uuidString)",
        senderType: "user",
        senderId: APIClient.getDeviceID(),
        messageType: "media",
        content: "",
        metadata: nil,
        replyToMessageId: nil,
        mediaUrl: nil,
        createdAt: ISO8601DateFormatter().string(from: Date())
      )
      self.messages.append(tempImageMessage)

      sendImageOnly(image: imageToSend!, tempImageMessage: tempImageMessage)

    } else {
      // Случай 3: Только текст (без картинки)
      #if DEBUG
        print("DEBUG: Sending text only")
      #endif

      let tempMessage = TicketMessage(
        id: "temp_\(UUID().uuidString)",
        senderType: "user",
        senderId: APIClient.getDeviceID(),
        messageType: "text",
        content: messageText,
        metadata: nil,
        replyToMessageId: nil,
        mediaUrl: nil,
        createdAt: ISO8601DateFormatter().string(from: Date())
      )
      self.messages.append(tempMessage)

      SupportTicketService.shared.sendMessage(ticketId: ticket.id, message: messageText) { result in
        DispatchQueue.main.async {
          self.isSending = false
          switch result {
          case .success(let response):
            #if DEBUG
              print("SEND_MESSAGE: text sent successfully, response: \(response)")
            #endif
            self.loadMessages(markAsReadAfterDelay: false)
          case .failure(let error):
            #if DEBUG
              print("DEBUG: Failed to send text message: \(error)")
            #endif
            self.messages.removeAll { $0.id == tempMessage.id }
            self.newMessage = messageText
          }
        }
      }
    }
  }

  // Вспомогательный метод для отправки только картинки
  private func sendImageOnly(image: NSImage, tempImageMessage: TicketMessage) {
    #if DEBUG
      print("DEBUG: sendImageOnly - Processing image")
      print("DEBUG: Original image size: \(image.size)")
    #endif

    // Сжимаем изображение если нужно
    let resizedImage: NSImage
    let maxDimension: CGFloat = 1024

    if image.size.width > maxDimension || image.size.height > maxDimension {
      let scale = min(maxDimension / image.size.width, maxDimension / image.size.height)
      let newSize = NSSize(width: image.size.width * scale, height: image.size.height * scale)

      resizedImage = NSImage(size: newSize)
      resizedImage.lockFocus()
      image.draw(in: NSRect(origin: .zero, size: newSize))
      resizedImage.unlockFocus()

      #if DEBUG
        print("DEBUG: Image resized to: \(newSize)")
      #endif
    } else {
      resizedImage = image
    }

    guard let imageData = resizedImage.tiffRepresentation else {
      #if DEBUG
        print("DEBUG: ERROR - Failed to get TIFF representation")
      #endif
      self.isSending = false
      self.messages.removeAll { $0.id == tempImageMessage.id }
      self.selectedImage = image
      return
    }

    guard let bitmapRep = NSBitmapImageRep(data: imageData) else {
      #if DEBUG
        print("DEBUG: ERROR - Failed to create bitmap representation")
      #endif
      self.isSending = false
      self.messages.removeAll { $0.id == tempImageMessage.id }
      self.selectedImage = image
      return
    }

    // Пробуем сжать с разным качеством, чтобы уложиться в лимит
    var compressionQuality: CGFloat = 0.7
    var jpegData: Data?

    while compressionQuality > 0.1 {
      if let data = bitmapRep.representation(
        using: .jpeg, properties: [.compressionFactor: compressionQuality])
      {
        #if DEBUG
          print("DEBUG: JPEG created with quality \(compressionQuality), size: \(data.count) bytes")
        #endif

        // Проверяем размер (макс 1 MB)
        if data.count <= 1_000_000 {
          jpegData = data
          break
        }
      }
      compressionQuality -= 0.1
    }

    guard let finalData = jpegData else {
      #if DEBUG
        print("DEBUG: ERROR - Failed to compress image to acceptable size")
      #endif
      self.isSending = false
      self.messages.removeAll { $0.id == tempImageMessage.id }
      self.selectedImage = image
      return
    }

    #if DEBUG
      print("DEBUG: Final image data size: \(finalData.count) bytes")
      print("DEBUG: Calling sendMessageWithFile with EMPTY text (image only)")
    #endif

    // Отправляем ТОЛЬКО картинку с пустым текстом
    SupportTicketService.shared.sendMessageWithFile(
      ticketId: ticket.id,
      message: "",  // Пустой текст - только картинка
      fileData: finalData,
      fileName: "image.jpg",
      mimeType: "image/jpeg"
    ) { result in
      DispatchQueue.main.async {
        self.isSending = false
        switch result {
        case .success:
          #if DEBUG
            print("DEBUG: Image sent successfully")
          #endif
          self.loadMessages(markAsReadAfterDelay: false)
        case .failure(let error):
          #if DEBUG
            print("DEBUG: Failed to send image: \(error)")
          #endif
          self.messages.removeAll { $0.id == tempImageMessage.id }
          self.selectedImage = image
        }
      }
    }
  }

  private func closeTicket() {
    isClosing = true

    SupportTicketService.shared.closeTicket(ticketId: ticket.id) { result in
      DispatchQueue.main.async {
        self.isClosing = false
        switch result {
        case .success(let updatedTicket):
          self.currentTicketStatus = updatedTicket.status
          // Инвалидируем кеш тикетов чтобы список обновился при возврате
          SupportTicketService.shared.invalidateCachedTicket(
            id: self.ticket.id, newStatus: updatedTicket.status)
          self.onTicketUpdated?()
        case .failure(let error):
          #if DEBUG
            print("SimpleTicketDetailView: Failed to close ticket: \(error)")
          #endif
        }
      }
    }
  }

  private func handleImageSelection(_ result: Result<[URL], Error>) {
    switch result {
    case .success(let urls):
      if let url = urls.first {
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer {
          if accessGranted {
            url.stopAccessingSecurityScopedResource()
          }
        }
        selectedImage = NSImage(contentsOf: url)
      }
    case .failure(let error):
      #if DEBUG
        print("SimpleTicketDetailView: Failed to select image: \(error)")
      #endif
    }
  }

  private func startAutoRefresh() {
    setupNotificationObserver()
    refreshTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [self] _ in
      // Не обновляем пока идёт отправка — чтобы не затереть оптимистичное сообщение
      guard !self.isSending else { return }
      self.loadMessages(markAsReadAfterDelay: false)
    }
  }

  private func stopAutoRefresh() {
    removeNotificationObserver()
    refreshTimer?.invalidate()
    refreshTimer = nil
  }

  private func showNotificationForNewMessage() {
    #if DEBUG
      print(
        "SimpleTicketDetailView: Showing local notification for new message in ticket: \(ticket.subject)"
      )
    #endif

    let content = UNMutableNotificationContent()
    content.title = "support_new_message".localizedDynamic
    content.body = ticket.subject
    content.sound = .default

    let request = UNNotificationRequest(
      identifier: UUID().uuidString,
      content: content,
      trigger: nil
    )

    UNUserNotificationCenter.current().add(request) { error in
      #if DEBUG
        if let error = error {
          print("SimpleTicketDetailView: ERROR showing notification: \(error)")
        } else {
          print("SimpleTicketDetailView: Notification shown successfully")
        }
      #endif
    }
  }

  private func showSuccessNotification() {
    let content = UNMutableNotificationContent()
    content.title = "message_sent".localizedDynamic
    content.body = "your_message_sent".localizedDynamic
    content.sound = .default

    let request = UNNotificationRequest(
      identifier: UUID().uuidString,
      content: content,
      trigger: nil
    )

    UNUserNotificationCenter.current().add(request) { _ in
    }
  }

  private func setupNotificationObserver() {
    notificationToken = NotificationCenter.default.addObserver(
      forName: NSNotification.Name("RefreshTickets"),
      object: nil,
      queue: .main
    ) { [self] _ in
      // RefreshTickets + 3s timer уже опрашивают сервер, пропускаем дублирование
      // Таймер сам вызывает loadMessages каждые 3 секунды, дублировать не нужно
    }
  }

  private func removeNotificationObserver() {
    if let token = notificationToken {
      NotificationCenter.default.removeObserver(token)
      notificationToken = nil
    }
  }
}

#Preview("Ticket Detail") {
  SimpleTicketDetailView(
    ticket: SupportTicket(
      id: "1",
      subject: "Test Ticket",
      status: .open,
      createdAt: ISO8601DateFormatter().string(from: Date()),
      updatedAt: ISO8601DateFormatter().string(from: Date()),
      messagesCount: 1,
      lastMessage: nil
    ),
    onTicketUpdated: nil,
    refreshParentList: nil
  )
  .frame(width: 393, height: 852)
}
