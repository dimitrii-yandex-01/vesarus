import AppKit
import Foundation

/// Менеджер для создания новых тикетов поддержки
class TicketCreationManager {
  static let shared = TicketCreationManager()

  private init() {}

  /// Результат создания тикета
  enum CreationResult {
    case success(SupportTicket)
    case failure(Error)
  }

  /// Создать новый тикет
  func createTicket(
    subject: String,
    message: String,
    image: NSImage? = nil,
    documentURL: URL? = nil,
    completion: @escaping (CreationResult) -> Void
  ) {
    #if DEBUG
      print("DEBUG: TicketCreationManager - Starting ticket creation")
      print("DEBUG: Subject: '\(subject)'")
      print("DEBUG: Message length: \(message.count)")
      print("DEBUG: Has image: \(image != nil)")
      print("DEBUG: Has document: \(documentURL != nil)")
    #endif

    // Проверяем обязательные поля
    guard !subject.isEmpty && !message.isEmpty else {
      #if DEBUG
        print("DEBUG: TicketCreationManager - ERROR: Subject or message is empty")
      #endif
      completion(
        .failure(
          NSError(
            domain: "TicketCreation", code: -1,
            userInfo: [NSLocalizedDescriptionKey: "Subject and message are required"])))
      return
    }

    // Проверяем количество открытых тикетов
    #if DEBUG
      #if DEBUG
        print("DEBUG: TicketCreationManager - Calling getTickets to check ticket count...")
      #endif
    #endif

    SupportTicketService.shared.getTickets { result in
      #if DEBUG
        #if DEBUG
          print("DEBUG: TicketCreationManager - getTickets callback received")
        #endif
      #endif

      switch result {
      case .success(let tickets):
        #if DEBUG
          print("DEBUG: TicketCreationManager - Total tickets: \(tickets.count)")
        #endif

        let openTickets = tickets.filter { $0.status != .closed }
        #if DEBUG
          print("DEBUG: TicketCreationManager - Open tickets count: \(openTickets.count)")
        #endif

        if openTickets.count >= 3 {
          #if DEBUG
            print("DEBUG: TicketCreationManager - ERROR: Maximum open tickets limit reached (3)")
          #endif

          DispatchQueue.main.async {
            let errorMessage = "max_open_tickets_error".localizedDynamic
            completion(
              .failure(
                NSError(
                  domain: "TicketCreation", code: -6,
                  userInfo: [NSLocalizedDescriptionKey: errorMessage])))
          }
          return
        }

        #if DEBUG
          print("DEBUG: TicketCreationManager - Proceeding with ticket creation...")
        #endif

        // Продолжаем создание тикета
        self.proceedWithTicketCreation(
          subject: subject, message: message, image: image, documentURL: documentURL,
          completion: completion)

      case .failure(let error):
        #if DEBUG
          print("DEBUG: TicketCreationManager - ERROR: Failed to check tickets: \(error)")
        #endif
        // Если не удалось проверить тикеты, всё равно пытаемся создать
        self.proceedWithTicketCreation(
          subject: subject, message: message, image: image, documentURL: documentURL,
          completion: completion)
      }
    }
  }

  // MARK: - Private Methods

  private func proceedWithTicketCreation(
    subject: String,
    message: String,
    image: NSImage?,
    documentURL: URL?,
    completion: @escaping (CreationResult) -> Void
  ) {
    #if DEBUG
      print("DEBUG: TicketCreationManager - proceedWithTicketCreation called")
      print("DEBUG: Has image: \(image != nil)")
      print("DEBUG: Has document: \(documentURL != nil)")
    #endif

    // Проверяем, есть ли изображение
    if let image = image {
      #if DEBUG
        print("DEBUG: TicketCreationManager - Creating ticket with image")
      #endif
      createTicketWithImage(
        subject: subject, message: message, image: image, completion: completion)
    }
    // Проверяем, есть ли документ
    else if let documentURL = documentURL {
      #if DEBUG
        print("DEBUG: TicketCreationManager - Creating ticket with document")
      #endif
      createTicketWithDocument(
        subject: subject, message: message, documentURL: documentURL, completion: completion)
    }
    // Создаем тикет без вложений
    else {
      #if DEBUG
        print("DEBUG: TicketCreationManager - Creating ticket without attachments")
      #endif
      createTicketWithoutAttachments(subject: subject, message: message, completion: completion)
    }
  }

  private func createTicketWithImage(
    subject: String,
    message: String,
    image: NSImage,
    completion: @escaping (CreationResult) -> Void
  ) {
    #if DEBUG
      print("DEBUG: TicketCreationManager - NEW LOGIC: Creating ticket with text first, then image")
    #endif

    // Шаг 1: Создаем тикет с текстом (без файла)
    SupportTicketService.shared.createTicket(subject: subject, message: message) {
      [weak self] textResult in
      guard let self = self else { return }

      switch textResult {
      case .success(let response):
        #if DEBUG
          print("DEBUG: TicketCreationManager - Ticket created with text, ID: \(response.id)")
          print("DEBUG: TicketCreationManager - Now sending image as second message...")
        #endif

        let ticketId = response.id

        // Шаг 2: Подготавливаем изображение
        guard let imageData = image.tiffRepresentation,
          let bitmapRep = NSBitmapImageRep(data: imageData),
          let pngData = bitmapRep.representation(using: .png, properties: [:])
        else {
          #if DEBUG
            print("DEBUG: TicketCreationManager - ERROR: Failed to convert image to PNG")
          #endif

          // Тикет уже создан, возвращаем его даже если картинка не отправилась
          let ticket = SupportTicket(
            id: ticketId,
            subject: subject,
            status: .open,
            createdAt: ISO8601DateFormatter().string(from: Date()),
            updatedAt: ISO8601DateFormatter().string(from: Date()),
            messagesCount: 1,
            lastMessage: nil
          )
          DispatchQueue.main.async {
            completion(.success(ticket))
          }
          return
        }

        let fileSizeMB = Double(pngData.count) / (1024 * 1024)
        #if DEBUG
          print(
            "DEBUG: TicketCreationManager - Image size: \(String(format: "%.2f", fileSizeMB)) MB")
        #endif

        if fileSizeMB > 10 {
          #if DEBUG
            print("DEBUG: TicketCreationManager - WARNING: Image too large, skipping")
          #endif

          // Тикет уже создан, возвращаем его
          let ticket = SupportTicket(
            id: ticketId,
            subject: subject,
            status: .open,
            createdAt: ISO8601DateFormatter().string(from: Date()),
            updatedAt: ISO8601DateFormatter().string(from: Date()),
            messagesCount: 1,
            lastMessage: nil
          )
          DispatchQueue.main.async {
            completion(.success(ticket))
          }
          return
        }

        // Шаг 3: Отправляем изображение как второе сообщение
        SupportTicketService.shared.sendMessageWithFile(
          ticketId: ticketId,
          message: "",  // Пустой текст - только картинка
          fileData: pngData,
          fileName: "image.png",
          mimeType: "image/png"
        ) { imageResult in
          #if DEBUG
            switch imageResult {
            case .success:
              print("DEBUG: TicketCreationManager - Image sent successfully as second message")
            case .failure(let error):
              print("DEBUG: TicketCreationManager - WARNING: Failed to send image: \(error)")
            }
          #endif

          // Возвращаем созданный тикет в любом случае
          let ticket = SupportTicket(
            id: ticketId,
            subject: subject,
            status: .open,
            createdAt: ISO8601DateFormatter().string(from: Date()),
            updatedAt: ISO8601DateFormatter().string(from: Date()),
            messagesCount: 1,
            lastMessage: nil
          )
          DispatchQueue.main.async {
            completion(.success(ticket))
          }
        }

      case .failure(let error):
        #if DEBUG
          print("DEBUG: TicketCreationManager - ERROR: Failed to create ticket: \(error)")
        #endif
        DispatchQueue.main.async {
          completion(.failure(error))
        }
      }
    }
  }

  private func createTicketWithDocument(
    subject: String,
    message: String,
    documentURL: URL,
    completion: @escaping (CreationResult) -> Void
  ) {
    #if DEBUG
      print(
        "DEBUG: TicketCreationManager - NEW LOGIC: Creating ticket with text first, then document")
      print(
        "DEBUG: TicketCreationManager - Reading document from: \(documentURL.lastPathComponent)")
    #endif

    // Получаем доступ к файлу в sandbox
    let accessGranted = documentURL.startAccessingSecurityScopedResource()
    defer {
      if accessGranted {
        documentURL.stopAccessingSecurityScopedResource()
      }
    }

    do {
      let documentData = try Data(contentsOf: documentURL)
      let fileName = documentURL.lastPathComponent
      let mimeType = documentURL.fileMimeType()

      let fileSizeMB = Double(documentData.count) / (1024 * 1024)
      #if DEBUG
        print(
          "DEBUG: TicketCreationManager - Document size: \(String(format: "%.2f", fileSizeMB)) MB")
        print("DEBUG: TicketCreationManager - Document type: \(mimeType)")
      #endif

      if fileSizeMB > 10 {
        #if DEBUG
          print("DEBUG: TicketCreationManager - ERROR: Document too large")
        #endif
        completion(
          .failure(
            NSError(
              domain: "TicketCreation", code: -4,
              userInfo: [NSLocalizedDescriptionKey: "Document size exceeds 10MB"])))
        return
      }

      // Шаг 1: Создаем тикет с текстом (без файла)
      SupportTicketService.shared.createTicket(subject: subject, message: message) {
        [weak self] textResult in
        guard let self = self else { return }

        switch textResult {
        case .success(let response):
          #if DEBUG
            print("DEBUG: TicketCreationManager - Ticket created with text, ID: \(response.id)")
            print("DEBUG: TicketCreationManager - Now sending document as second message...")
          #endif

          let ticketId = response.id

          // Шаг 2: Отправляем документ как второе сообщение
          SupportTicketService.shared.sendMessageWithFile(
            ticketId: ticketId,
            message: "",  // Пустой текст - только документ
            fileData: documentData,
            fileName: fileName,
            mimeType: mimeType
          ) { documentResult in
            #if DEBUG
              switch documentResult {
              case .success:
                print("DEBUG: TicketCreationManager - Document sent successfully as second message")
              case .failure(let error):
                print("DEBUG: TicketCreationManager - WARNING: Failed to send document: \(error)")
              }
            #endif

            // Возвращаем созданный тикет в любом случае
            let ticket = SupportTicket(
              id: ticketId,
              subject: subject,
              status: .open,
              createdAt: ISO8601DateFormatter().string(from: Date()),
              updatedAt: ISO8601DateFormatter().string(from: Date()),
              messagesCount: 1,
              lastMessage: nil
            )
            DispatchQueue.main.async {
              completion(.success(ticket))
            }
          }

        case .failure(let error):
          #if DEBUG
            print("DEBUG: TicketCreationManager - ERROR: Failed to create ticket: \(error)")
          #endif
          DispatchQueue.main.async {
            completion(.failure(error))
          }
        }
      }
    } catch {
      #if DEBUG
        print("DEBUG: TicketCreationManager - ERROR: Failed to read document: \(error)")
      #endif
      completion(.failure(error))
    }
  }

  private func createTicketWithoutAttachments(
    subject: String,
    message: String,
    completion: @escaping (CreationResult) -> Void
  ) {
    #if DEBUG
      print("DEBUG: TicketCreationManager - Sending ticket without attachments to API")
    #endif

    SupportTicketService.shared.createTicket(
      subject: subject,
      message: message
    ) { result in
      #if DEBUG
        print("DEBUG: TicketCreationManager - createTicket callback received")
      #endif

      DispatchQueue.main.async {
        switch result {
        case .success(let response):
          #if DEBUG
            print("DEBUG: TicketCreationManager - SUCCESS: Ticket created with ID: \(response.id)")
          #endif

          // Convert CreateTicketResponse to SupportTicket
          let ticket = SupportTicket(
            id: response.id,
            subject: subject,
            status: .open,
            createdAt: ISO8601DateFormatter().string(from: Date()),
            updatedAt: ISO8601DateFormatter().string(from: Date()),
            messagesCount: 1,
            lastMessage: nil
          )
          completion(.success(ticket))

        case .failure(let error):
          #if DEBUG
            print("DEBUG: TicketCreationManager - ERROR: Failed to create ticket: \(error)")
          #endif
          completion(.failure(error))
        }
      }
    }
  }
}

// MARK: - URL Extensions
extension URL {
  func fileMimeType() -> String {
    let pathExtension = self.pathExtension.lowercased()
    switch pathExtension {
    case "pdf":
      return "application/pdf"
    case "doc":
      return "application/msword"
    case "docx":
      return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
    case "txt":
      return "text/plain"
    case "jpg", "jpeg":
      return "image/jpeg"
    case "png":
      return "image/png"
    case "gif":
      return "image/gif"
    case "zip":
      return "application/zip"
    default:
      return "application/octet-stream"
    }
  }
}
