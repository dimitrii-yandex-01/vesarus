import Foundation

/// Service for managing support tickets
class SupportTicketService {
  static let shared = SupportTicketService()

  private let apiClient = EnhancedAPIClient.shared

  /// Cached tickets - сохраняются между открытиями экрана
  private(set) var cachedTickets: [SupportTicket] = []

  /// Cached messages per ticket - сохраняются между открытиями тикета
  private(set) var cachedMessages: [String: [TicketMessage]] = [:]

  private init() {}

  // MARK: - Ticket Management

  /// Get list of all tickets
  func getTickets(completion: @escaping (Result<[SupportTicket], Error>) -> Void) {
    #if DEBUG
      print("[SupportTicket] getTickets called")
      let fullUrl = (apiClient.primaryUrl ?? "<no baseUrl>") + "/app/support/tickets"
      print("[SupportTicket] GET \(fullUrl)")
    #endif

    apiClient.request(
      "/app/support/tickets",
      method: "GET",
      body: nil,
      headers: nil,
      responseType: [SupportTicket].self,
      completion: { [weak self] result in
        switch result {
        case .success(let tickets):
          self?.cachedTickets = tickets
          #if DEBUG
            print("[SupportTicket] getTickets SUCCESS: \(tickets.count) tickets loaded")
            for (i, t) in tickets.enumerated() {
              print("[SupportTicket] [\(i)] id=\(t.id) status=\(t.status) subject='\(t.subject)'")
            }
          #endif
        case .failure(let error):
          #if DEBUG
            print("[SupportTicket] getTickets FAILED: \(error)")
          #endif
        }
        completion(result)
      }
    )
  }

  /// Create a new ticket
  func createTicket(
    subject: String, message: String,
    completion: @escaping (Result<CreateTicketResponse, Error>) -> Void
  ) {
    print("[SupportTicket] createTicket called")
    print("[SupportTicket] subject='\(subject)'")
    print("[SupportTicket] message length=\(message.count)")
    let fullUrl = (apiClient.primaryUrl ?? "<unknown>") + "/app/support/tickets"
    print("[SupportTicket] POST \(fullUrl)")

    let request = CreateTicketRequest(subject: subject, message: message)

    guard let body = try? JSONEncoder().encode(request) else {
      print("[SupportTicket] createTicket: failed to encode request")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }

    apiClient.request(
      "/app/support/tickets",
      method: "POST",
      body: body,
      headers: nil,
      responseType: CreateTicketResponse.self,
      completion: { result in
        switch result {
        case .success(let response):
          print("[SupportTicket] createTicket SUCCESS: id=\(response.id)")
        case .failure(let error):
          print("[SupportTicket] createTicket FAILED: \(error)")
        }
        completion(result)
      }
    )
  }

  /// Create a new ticket with file attachment
  func createTicketWithFile(
    subject: String, message: String, fileData: Data, fileName: String, mimeType: String,
    completion: @escaping (Result<CreateTicketResponse, Error>) -> Void
  ) {
    print("[SupportTicket] createTicketWithFile called")
    print("[SupportTicket] subject='\(subject)'")
    print("[SupportTicket] message length=\(message.count)")
    print("[SupportTicket] file=\(fileName) size=\(fileData.count) bytes mimeType=\(mimeType)")

    guard let baseUrl = apiClient.primaryUrl else {
      print("[SupportTicket] createTicketWithFile: no baseUrl")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }

    guard let url = URL(string: baseUrl + "/app/support/tickets/upload") else {
      print(
        "[SupportTicket] createTicketWithFile: invalid URL \(baseUrl)/app/support/tickets/upload")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }

    print("[SupportTicket] POST \(url.absoluteString)")

    var request = URLRequest(url: url, timeoutInterval: 60)
    request.httpMethod = "POST"

    // Create multipart form data
    let boundary = UUID().uuidString
    request.setValue(
      "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

    // Add default headers
    for (key, value) in apiClient.defaultHeaders where key != "Content-Type" {
      request.setValue(value, forHTTPHeaderField: key)
    }

    var body = Data()

    // Add subject field
    body.append("--\(boundary)\r\n".data(using: .utf8)!)
    body.append("Content-Disposition: form-data; name=\"subject\"\r\n\r\n".data(using: .utf8)!)
    body.append("\(subject)\r\n".data(using: .utf8)!)

    // Add message field
    body.append("--\(boundary)\r\n".data(using: .utf8)!)
    body.append("Content-Disposition: form-data; name=\"message\"\r\n\r\n".data(using: .utf8)!)
    body.append("\(message)\r\n".data(using: .utf8)!)

    // Add file field
    body.append("--\(boundary)\r\n".data(using: .utf8)!)
    body.append(
      "Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n".data(
        using: .utf8)!)
    body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
    body.append(fileData)
    body.append("\r\n".data(using: .utf8)!)

    // End boundary
    body.append("--\(boundary)--\r\n".data(using: .utf8)!)

    request.httpBody = body

    print("[SupportTicket] createTicketWithFile multipart body size=\(body.count) bytes")

    let task = apiClient.session.dataTask(with: request) { data, response, error in
      if let error = error {
        print("[SupportTicket] createTicketWithFile network error: \(error)")
        completion(.failure(error))
        return
      }

      guard let httpResponse = response as? HTTPURLResponse else {
        print("[SupportTicket] createTicketWithFile: no HTTP response")
        completion(.failure(EnhancedAPIError.noData))
        return
      }

      print("[SupportTicket] createTicketWithFile response status=\(httpResponse.statusCode)")

      guard let data = data else {
        print("[SupportTicket] createTicketWithFile: no data in response")
        completion(.failure(EnhancedAPIError.noData))
        return
      }

      if let responseString = String(data: data, encoding: .utf8) {
        print("[SupportTicket] createTicketWithFile response body: \(responseString)")
      }

      if let httpResponse = response as? HTTPURLResponse {
        guard (200...299).contains(httpResponse.statusCode) else {
          let errorMessage = String(data: data, encoding: .utf8)
          print(
            "[SupportTicket] createTicketWithFile server error \(httpResponse.statusCode): \(errorMessage ?? "nil")"
          )

          completion(.failure(EnhancedAPIError.serverError(httpResponse.statusCode, errorMessage)))
          return
        }
      }

      do {
        let response = try JSONDecoder().decode(CreateTicketResponse.self, from: data)
        completion(.success(response))
      } catch {
        completion(.failure(EnhancedAPIError.decodingError(error.localizedDescription)))
      }
    }

    task.resume()
  }

  /// Close a ticket
  func closeTicket(
    ticketId: String, completion: @escaping (Result<CloseTicketResponse, Error>) -> Void
  ) {
    print("[SupportTicket] closeTicket ticketId=\(ticketId)")
    apiClient.request(
      "/app/support/tickets/\(ticketId)/close",
      method: "POST",
      body: nil,
      headers: nil,
      responseType: CloseTicketResponse.self,
      completion: { result in
        switch result {
        case .success: print("[SupportTicket] closeTicket SUCCESS ticketId=\(ticketId)")
        case .failure(let e): print("[SupportTicket] closeTicket FAILED ticketId=\(ticketId): \(e)")
        }
        completion(result)
      }
    )
  }

  /// Обновляет статус тикета в кеше без сетевого запроса
  func invalidateCachedTicket(id: String, newStatus: SupportTicket.TicketStatus) {
    print("[SupportTicket] invalidateCachedTicket id=\(id) newStatus=\(newStatus)")
    if let idx = cachedTickets.firstIndex(where: { $0.id == id }) {
      let old = cachedTickets[idx]
      let updated = SupportTicket(
        id: old.id,
        subject: old.subject,
        status: newStatus,
        createdAt: old.createdAt,
        updatedAt: ISO8601DateFormatter().string(from: Date()),
        messagesCount: old.messagesCount,
        lastMessage: old.lastMessage
      )
      cachedTickets[idx] = updated
    }
  }

  // MARK: - Message Management

  /// Get messages for a ticket
  func getTicketMessages(
    ticketId: String, completion: @escaping (Result<[TicketMessage], Error>) -> Void
  ) {
    print("[SupportTicket] getTicketMessages ticketId=\(ticketId)")
    let token = UserDefaults.standard.string(forKey: "vpn_api_token") ?? "<no token>"
    print("[SupportTicket] current token=\(token.prefix(20))...")
    let fullUrl =
      (apiClient.primaryUrl ?? "<no baseUrl>") + "/app/support/tickets/\(ticketId)/messages"
    print("[SupportTicket] GET \(fullUrl)")

    apiClient.request(
      "/app/support/tickets/\(ticketId)/messages",
      method: "GET",
      body: nil,
      headers: nil,
      responseType: TicketMessagesResponse.self,
      completion: { [weak self] result in
        switch result {
        case .success(let messages):
          print(
            "[SupportTicket] getTicketMessages SUCCESS: \(messages.count) messages for ticketId=\(ticketId)"
          )
          self?.cachedMessages[ticketId] = messages
        case .failure(let error):
          print("[SupportTicket] getTicketMessages FAILED ticketId=\(ticketId): \(error)")
        }
        completion(result)
      }
    )
  }

  /// Send a message to a ticket
  func sendMessage(
    ticketId: String, message: String,
    completion: @escaping (Result<SendMessageResponse, Error>) -> Void
  ) {
    print("[SupportTicket] sendMessage ticketId=\(ticketId) message length=\(message.count)")
    let fullUrl =
      (apiClient.primaryUrl ?? "<no baseUrl>") + "/app/support/tickets/\(ticketId)/messages"
    print("[SupportTicket] POST \(fullUrl)")

    let request = SendMessageRequest(content: message, messageType: "text")

    guard let body = try? JSONEncoder().encode(request) else {
      print("[SupportTicket] sendMessage: failed to encode request")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }

    apiClient.request(
      "/app/support/tickets/\(ticketId)/messages",
      method: "POST",
      body: body,
      headers: nil,
      responseType: SendMessageResponse.self,
      completion: { result in
        switch result {
        case .success(let r): print("[SupportTicket] sendMessage SUCCESS: id=\(r.id)")
        case .failure(let e): print("[SupportTicket] sendMessage FAILED: \(e)")
        }
        completion(result)
      }
    )
  }

  /// Send a message with file attachment
  func sendMessageWithFile(
    ticketId: String, message: String, fileData: Data, fileName: String, mimeType: String,
    completion: @escaping (Result<SendMessageResponse, Error>) -> Void
  ) {

    print("[SupportTicket] sendMessageWithFile ticketId=\(ticketId)")
    print("[SupportTicket] message='\(message)'")
    print("[SupportTicket] file=\(fileName) size=\(fileData.count) bytes")

    guard let baseUrl = apiClient.primaryUrl else {
      print("[SupportTicket] sendMessageWithFile: no baseUrl")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }

    guard let url = URL(string: baseUrl + "/app/support/tickets/\(ticketId)/messages/upload") else {
      print("[SupportTicket] sendMessageWithFile: invalid URL")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }
    print("[SupportTicket] POST \(url.absoluteString)")

    var request = URLRequest(url: url, timeoutInterval: 60)
    request.httpMethod = "POST"

    // Create multipart form data
    let boundary = UUID().uuidString
    request.setValue(
      "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

    // Add default headers
    for (key, value) in apiClient.defaultHeaders where key != "Content-Type" {
      request.setValue(value, forHTTPHeaderField: key)
    }

    var body = Data()

    // Add content field
    body.append("--\(boundary)\r\n".data(using: .utf8)!)
    body.append("Content-Disposition: form-data; name=\"content\"\r\n\r\n".data(using: .utf8)!)
    body.append("\(message)\r\n".data(using: .utf8)!)

    // Add message_type field
    body.append("--\(boundary)\r\n".data(using: .utf8)!)
    body.append("Content-Disposition: form-data; name=\"message_type\"\r\n\r\n".data(using: .utf8)!)
    body.append("media\r\n".data(using: .utf8)!)

    // Add file field
    body.append("--\(boundary)\r\n".data(using: .utf8)!)
    body.append(
      "Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n".data(
        using: .utf8)!)
    body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
    body.append(fileData)
    body.append("\r\n".data(using: .utf8)!)

    // End boundary
    body.append("--\(boundary)--\r\n".data(using: .utf8)!)

    request.httpBody = body

    print("[SupportTicket] sendMessageWithFile multipart body size=\(body.count) bytes")

    let task = apiClient.session.dataTask(with: request) { data, response, error in
      if let error = error {
        print("[SupportTicket] sendMessageWithFile network error: \(error)")
        completion(.failure(error))
        return
      }

      guard let httpResponse = response as? HTTPURLResponse else {
        print("[SupportTicket] sendMessageWithFile: no HTTP response")
        completion(.failure(EnhancedAPIError.noData))
        return
      }

      print("[SupportTicket] sendMessageWithFile response status=\(httpResponse.statusCode)")

      guard let data = data else {
        print("[SupportTicket] sendMessageWithFile: no data in response")
        completion(.failure(EnhancedAPIError.noData))
        return
      }

      if let responseString = String(data: data, encoding: .utf8) {
        print("[SupportTicket] sendMessageWithFile response body: \(responseString)")
      }

      if let httpResponse = response as? HTTPURLResponse {
        guard (200...299).contains(httpResponse.statusCode) else {
          let errorMessage = String(data: data, encoding: .utf8)
          print(
            "[SupportTicket] sendMessageWithFile server error \(httpResponse.statusCode): \(errorMessage ?? "nil")"
          )
          completion(.failure(EnhancedAPIError.serverError(httpResponse.statusCode, errorMessage)))
          return
        }
      }

      do {
        let response = try JSONDecoder().decode(SendMessageResponse.self, from: data)
        print(
          "[SupportTicket] sendMessageWithFile SUCCESS: id=\(response.id) messageType=\(response.messageType)"
        )
        completion(.success(response))
      } catch {
        print("[SupportTicket] sendMessageWithFile decode error: \(error)")
        completion(.failure(EnhancedAPIError.decodingError(error.localizedDescription)))
      }
    }

    task.resume()
  }

  // MARK: - Attachment Management

  /// Download attachment
  func downloadAttachment(attachmentId: String, completion: @escaping (Result<Data, Error>) -> Void)
  {
    print("[SupportTicket] downloadAttachment attachmentId=\(attachmentId)")
    guard let baseUrl = apiClient.primaryUrl else {
      print("[SupportTicket] downloadAttachment: no baseUrl")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }

    guard let url = URL(string: baseUrl + "/app/support/attachments/\(attachmentId)") else {
      print("[SupportTicket] downloadAttachment: invalid URL")
      completion(.failure(EnhancedAPIError.invalidURL))
      return
    }
    print("[SupportTicket] GET \(url.absoluteString)")

    var request = URLRequest(url: url, timeoutInterval: 60)
    request.httpMethod = "GET"

    // Add default headers
    for (key, value) in apiClient.defaultHeaders {
      request.setValue(value, forHTTPHeaderField: key)
    }

    let task = apiClient.session.dataTask(with: request) { data, response, error in
      if let error = error {
        completion(.failure(error))
        return
      }

      guard let data = data else {
        completion(.failure(EnhancedAPIError.noData))
        return
      }

      if let httpResponse = response as? HTTPURLResponse {
        guard (200...299).contains(httpResponse.statusCode) else {
          let errorMessage = String(data: data, encoding: .utf8)
          completion(.failure(EnhancedAPIError.serverError(httpResponse.statusCode, errorMessage)))
          return
        }
      }

      completion(.success(data))
    }

    task.resume()
  }
}
