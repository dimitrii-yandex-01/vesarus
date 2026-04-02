import Combine
import Foundation
import SwiftUI
import UniformTypeIdentifiers

// Type alias to resolve ambiguity
typealias SupportTicketMessage = TicketMessage

/// Chat view for a specific ticket
struct TicketChatView: View {
  let ticket: SupportTicket

  @StateObject private var viewModel: TicketChatViewModel
  @State private var messageText = ""
  @State private var showingImagePicker = false
  @State private var showingDocumentPicker = false
  @State private var selectedImage: NSImage?
  @State private var selectedDocument: URL?
  @State private var showingCloseConfirmation = false
  @State private var showingCanvas = false
  @Environment(\.dismiss) private var dismiss

  init(ticket: SupportTicket) {
    self.ticket = ticket
    _viewModel = StateObject(
      wrappedValue: TicketChatViewModel(ticketId: ticket.id, initialStatus: ticket.status))
  }

  var body: some View {
    ZStack {
      // Background using same as main app
      AppBackground()

      VStack(spacing: 0) {
        // Header with ticket info
        ticketHeader

        // Messages list
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 12) {
              ForEach(viewModel.messages) { message in
                MessageBubbleView(message: message)
                  .id(message.id)
              }
            }
            .padding()
          }
          .onChange(of: viewModel.messages.count) {
            if let lastMessage = viewModel.messages.last {
              withAnimation {
                proxy.scrollTo(lastMessage.id, anchor: .bottom)
              }
            }
          }
        }

        // Input area
        if viewModel.ticketStatus != .closed {
          messageInputArea
        }
      }
    }
    .navigationTitle(ticket.subject)
    .toolbar {
      if viewModel.ticketStatus != .closed {
        ToolbarItem(placement: .primaryAction) {
          Button(action: { showingCloseConfirmation = true }) {
            Text("close_ticket".localizedDynamic)
              .foregroundColor(.red)
          }
        }
      }
    }
    .onAppear {
      viewModel.loadMessages()
    }
    .alert("close_ticket_confirmation".localizedDynamic, isPresented: $showingCloseConfirmation) {
      Button("cancel".localizedDynamic, role: .cancel) {}
      Button("close".localizedDynamic, role: .destructive) {
        viewModel.closeTicket()
      }
    }
    .sheet(isPresented: $showingImagePicker) {
      ImagePicker(image: $selectedImage)
    }
    .sheet(isPresented: $showingDocumentPicker) {
      DocumentPicker(documentURL: $selectedDocument)
    }
    .sheet(isPresented: $showingCanvas) {
      CanvasView { image in
        selectedImage = image
        showingCanvas = false
      }
    }
  }

  private var ticketHeader: some View {
    VStack(spacing: 4) {
      HStack {
        Text(viewModel.ticketStatus.localizedName)
          .font(.caption)
          .fontWeight(.semibold)
          .foregroundColor(.white)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(statusColor)
          .cornerRadius(8)

        Spacer()

        Text(ticket.formattedCreatedDate)
          .font(.caption)
          .foregroundColor(.gray)
      }
      .padding(.horizontal)
      .padding(.top, 8)

      Divider()
        .background(Color.white.opacity(0.2))
    }
  }

  private var statusColor: Color {
    switch viewModel.ticketStatus {
    case .open:
      return Color.green
    case .inProgress:
      return Color.blue
    case .pending:
      return Color.orange
    case .closed:
      return Color.gray
    }
  }

  private var messageInputArea: some View {
    VStack(spacing: 8) {
      // Attachment preview
      if let image = selectedImage {
        HStack {
          Image(nsImage: image)
            .resizable()
            .scaledToFit()
            .frame(height: 60)
            .cornerRadius(8)

          Spacer()

          Button(action: { selectedImage = nil }) {
            Image(systemName: "xmark.circle.fill")
              .foregroundColor(.red)
          }
        }
        .padding(.horizontal)
      }

      if let document = selectedDocument {
        HStack {
          Image(systemName: "doc.fill")
            .foregroundColor(.blue)
          Text(document.lastPathComponent)
            .foregroundColor(.white)
            .lineLimit(1)

          Spacer()

          Button(action: { selectedDocument = nil }) {
            Image(systemName: "xmark.circle.fill")
              .foregroundColor(.red)
          }
        }
        .padding(.horizontal)
      }

      HStack(spacing: 12) {
        // Attachment buttons
        Menu {
          Button(action: { showingImagePicker = true }) {
            Label("add_image".localizedDynamic, systemImage: "photo")
          }

          Button(action: { showingDocumentPicker = true }) {
            Label("add_file".localizedDynamic, systemImage: "doc")
          }
          Button(action: { showingCanvas = true }) {
            Label("Нарисовать", systemImage: "pencil.tip")
          }
        } label: {
          Image(systemName: "plus.circle.fill")
            .font(.title2)
            .foregroundColor(.blue)
        }

        // Text input
        TextField("type_message".localizedDynamic, text: $messageText)
          .padding(10)
          .background(Color.white.opacity(0.1))
          .cornerRadius(20)
          .foregroundColor(.white)

        // Send button
        Button(action: sendMessage) {
          if viewModel.isSending {
            ProgressView()
              .tint(.white)
          } else {
            Image(systemName: "arrow.up.circle.fill")
              .font(.title2)
              .foregroundColor(
                messageText.isEmpty && selectedImage == nil && selectedDocument == nil
                  ? .gray : .blue)
          }
        }
        .disabled(
          messageText.isEmpty && selectedImage == nil && selectedDocument == nil
            || viewModel.isSending)
      }
      .padding()
      .background(AppColors.background)
    }
  }

  private func sendMessage() {
    guard
      !messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedImage != nil
        || selectedDocument != nil
    else {
      return
    }

    let text = messageText.trimmingCharacters(in: .whitespacesAndNewlines)

    if let image = selectedImage {
      if let imageData = image.tiffRepresentation,
        let bitmapImage = NSBitmapImageRep(data: imageData),
        let jpegData = bitmapImage.representation(
          using: .jpeg, properties: [.compressionFactor: 0.7])
      {
        viewModel.sendMessageWithFile(
          message: text, fileData: jpegData, fileName: "image.jpg", mimeType: "image/jpeg")
      }
      selectedImage = nil
    } else if let document = selectedDocument {
      if let documentData = try? Data(contentsOf: document) {
        let fileName = document.lastPathComponent
        let mimeType = document.mimeType() ?? "application/octet-stream"
        viewModel.sendMessageWithFile(
          message: text, fileData: documentData, fileName: fileName, mimeType: mimeType)
      }
      selectedDocument = nil
    } else {
      viewModel.sendMessage(text)
    }

    messageText = ""
  }
}

/// Message bubble view
struct MessageBubbleView: View {
  let message: TicketMessage

  var body: some View {
    HStack {
      if !message.isFromSupport {
        Spacer()
      }

      VStack(alignment: message.isFromSupport ? .leading : .trailing, spacing: 8) {
        // Текст сообщения
        if !message.content.isEmpty {
          Text(message.content)
            .padding(12)
            .background(
              message.isFromSupport ? Color.white.opacity(0.15) : Color.white.opacity(0.1)
            )
            .foregroundColor(.white)
            .clipShape(
              UnevenRoundedRectangle(
                topLeadingRadius: 16,
                bottomLeadingRadius: message.isFromSupport ? 4 : 16,
                bottomTrailingRadius: message.isFromSupport ? 16 : 4,
                topTrailingRadius: 16
              )
            )
        }

        // Изображение если есть mediaUrl
        if let mediaUrl = message.mediaUrl, !mediaUrl.isEmpty {
          AttachmentImageView(mediaUrl: mediaUrl)
        }

        // Время
        Text(message.formattedDate)
          .font(.caption2)
          .foregroundColor(.gray)
      }
      .frame(maxWidth: 280, alignment: message.isFromSupport ? .leading : .trailing)

      if message.isFromSupport {
        Spacer()
      }
    }
  }
}

/// Attachment image view
struct AttachmentImageView: View {
  let mediaUrl: String
  @State private var downloadedImage: NSImage?
  @State private var isLoadingImage = false

  var body: some View {
    if isLoadingImage {
      ProgressView()
        .tint(.white)
        .frame(width: 200, height: 150)
        .background(Color.white.opacity(0.1))
        .cornerRadius(12)
    } else if let image = downloadedImage {
      Image(nsImage: image)
        .resizable()
        .scaledToFit()
        .frame(maxWidth: 250)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.2), radius: 4)
    } else {
      VStack(spacing: 8) {
        Image(systemName: "photo")
          .font(.system(size: 40))
          .foregroundColor(.white.opacity(0.5))
        Text("loading_image".localizedDynamic)
          .font(.caption)
          .foregroundColor(.white.opacity(0.7))
      }
      .frame(width: 200, height: 150)
      .background(Color.white.opacity(0.1))
      .cornerRadius(12)
      .onAppear {
        loadImage()
      }
    }
  }

  private func loadImage() {
    isLoadingImage = true

    #if DEBUG
      print("DEBUG: AttachmentImageView - Loading image, mediaUrl: \(mediaUrl)")
    #endif

    // Проверяем, это полный URL или ID
    if mediaUrl.hasPrefix("http://") || mediaUrl.hasPrefix("https://") {
      // Это полный URL
      guard let url = URL(string: mediaUrl) else {
        #if DEBUG
          print("DEBUG: AttachmentImageView - Invalid URL: \(mediaUrl)")
        #endif
        isLoadingImage = false
        return
      }

      loadImageFromURL(url)
    } else {
      // Это ID вложения, строим правильный URL
      guard let baseUrl = EnhancedAPIClient.shared.primaryUrl else {
        #if DEBUG
          print("DEBUG: AttachmentImageView - No base URL")
        #endif
        isLoadingImage = false
        return
      }

      let attachmentUrl = "\(baseUrl)/app/support/attachments/\(mediaUrl)"
      #if DEBUG
        print("DEBUG: AttachmentImageView - Built URL: \(attachmentUrl)")
      #endif

      guard let url = URL(string: attachmentUrl) else {
        #if DEBUG
          print("DEBUG: AttachmentImageView - Invalid URL: \(attachmentUrl)")
        #endif
        isLoadingImage = false
        return
      }

      loadImageFromURL(url)
    }
  }

  private func loadImageFromURL(_ url: URL) {
    var request = URLRequest(url: url)

    // Добавляем заголовки авторизации
    for (key, value) in EnhancedAPIClient.shared.defaultHeaders {
      request.setValue(value, forHTTPHeaderField: key)
    }

    #if DEBUG
      print("DEBUG: AttachmentImageView - Sending request to: \(url.absoluteString)")
    #endif

    URLSession.shared.dataTask(with: request) { data, response, error in
      DispatchQueue.main.async {
        self.isLoadingImage = false

        if let error = error {
          #if DEBUG
            print("DEBUG: AttachmentImageView - Error loading image: \(error)")
          #endif
          return
        }

        if let httpResponse = response as? HTTPURLResponse {
          #if DEBUG
            print("DEBUG: AttachmentImageView - Response status: \(httpResponse.statusCode)")
          #endif

          guard (200...299).contains(httpResponse.statusCode) else {
            #if DEBUG
              print("DEBUG: AttachmentImageView - Bad status code: \(httpResponse.statusCode)")
            #endif
            return
          }
        }

        guard let data = data, let image = NSImage(data: data) else {
          #if DEBUG
            print("DEBUG: AttachmentImageView - Failed to create image from data")
            if let data = data {
              print("DEBUG: AttachmentImageView - Data size: \(data.count) bytes")
            }
          #endif
          return
        }

        #if DEBUG
          print("DEBUG: AttachmentImageView - Image loaded successfully, size: \(image.size)")
        #endif
        self.downloadedImage = image
      }
    }.resume()
  }
}

/// Attachment view
struct AttachmentView: View {
  let attachment: MessageAttachment
  @State private var downloadedImage: NSImage?

  var body: some View {
    if attachment.isImage {
      if let image = downloadedImage {
        Image(nsImage: image)
          .resizable()
          .scaledToFit()
          .frame(maxWidth: 200)
          .cornerRadius(8)
      } else {
        ProgressView()
          .onAppear {
            downloadImage()
          }
      }
    } else {
      HStack {
        Image(systemName: "doc.fill")
          .foregroundColor(.blue)
        Text(attachment.filename)
          .font(.caption)
          .foregroundColor(.white)
          .lineLimit(1)
      }
      .padding(8)
      .background(Color.white.opacity(0.1))
      .cornerRadius(8)
    }
  }

  private func downloadImage() {
    SupportTicketService.shared.downloadAttachment(attachmentId: attachment.id) { result in
      if case .success(let data) = result,
        let image = NSImage(data: data)
      {
        DispatchQueue.main.async {
          downloadedImage = image
        }
      }
    }
  }
}

/// ViewModel for ticket chat
@MainActor
class TicketChatViewModel: ObservableObject {
  @Published var messages: [SupportTicketMessage] = []
  @Published var isLoading = false
  @Published var isSending = false
  @Published var errorMessage: String?
  @Published var ticketStatus: SupportTicket.TicketStatus

  private let ticketId: String
  private let service = SupportTicketService.shared
  private var refreshTimer: Timer?

  init(ticketId: String, initialStatus: SupportTicket.TicketStatus = .open) {
    self.ticketId = ticketId
    self.ticketStatus = initialStatus
    startAutoRefresh()
  }

  deinit {
    refreshTimer?.invalidate()
    refreshTimer = nil
  }

  private func startAutoRefresh() {
    refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
      self?.loadMessages(silent: true)
    }
  }

  private func stopAutoRefresh() {
    refreshTimer?.invalidate()
    refreshTimer = nil
  }

  func loadMessages(silent: Bool = false) {
    if !silent {
      isLoading = true
    }
    errorMessage = nil

    service.getTicketMessages(ticketId: ticketId) { [weak self] result in
      DispatchQueue.main.async {
        if !silent {
          self?.isLoading = false
        }

        switch result {
        case .success(let messages):
          let sortedMessages = messages.sorted { $0.createdAt < $1.createdAt }
          // Обновляем только если есть изменения
          if sortedMessages.count != self?.messages.count
            || sortedMessages.last?.id != self?.messages.last?.id
          {
            self?.messages = sortedMessages
          }
        case .failure(let error):
          if !silent {
            self?.errorMessage = error.localizedDescription
          }
        }
      }
    }
  }

  func sendMessage(_ text: String) {
    isSending = true

    service.sendMessage(ticketId: ticketId, message: text) { [weak self] result in
      DispatchQueue.main.async {
        self?.isSending = false

        switch result {
        case .success:
          self?.loadMessages()
        case .failure(let error):
          self?.errorMessage = error.localizedDescription
        }
      }
    }
  }

  func sendMessageWithFile(message: String, fileData: Data, fileName: String, mimeType: String) {
    isSending = true

    service.sendMessageWithFile(
      ticketId: ticketId, message: message, fileData: fileData, fileName: fileName,
      mimeType: mimeType
    ) { [weak self] result in
      DispatchQueue.main.async {
        self?.isSending = false

        switch result {
        case .success:
          self?.loadMessages()
        case .failure(let error):
          self?.errorMessage = error.localizedDescription
        }
      }
    }
  }

  func closeTicket() {
    service.closeTicket(ticketId: ticketId) { [weak self] result in
      DispatchQueue.main.async {
        switch result {
        case .success(let updatedTicket):
          self?.ticketStatus = updatedTicket.status
        case .failure(let error):
          self?.errorMessage = error.localizedDescription
        }
      }
    }
  }
}

// MARK: - Helper Extensions

extension URL {
  func mimeType() -> String? {
    if let uti = UTType(filenameExtension: self.pathExtension) {
      return uti.preferredMIMEType
    }
    return nil
  }
}

#Preview {
  TicketChatView(
    ticket: SupportTicket(
      id: "1",
      subject: "Test Ticket",
      status: SupportTicket.TicketStatus.open,
      createdAt: ISO8601DateFormatter().string(from: Date()),
      updatedAt: ISO8601DateFormatter().string(from: Date()),
      messagesCount: 0,
      lastMessage: nil
    ))
}
