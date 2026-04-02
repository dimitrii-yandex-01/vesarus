import AppKit
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

// MARK: - Create Ticket View
struct CreateTicketView: View {
  @Environment(\.dismiss) private var dismiss
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true

  let onTicketCreated: () -> Void
  let onBack: (() -> Void)?

  @State private var subject = ""
  @State private var message = ""
  @State private var selectedDocument: URL?
  @State private var showingFilePicker = false
  @State private var isCreating = false
  @State private var errorMessage: String?
  @State private var showingError = false
  @State private var errorScale: CGFloat = 0.8
  @State private var errorOpacity: Double = 0

  var body: some View {
    ZStack {
      AppBackground()

      VStack(spacing: 0) {
        headerView

        ScrollView {
          VStack(spacing: 24) {
            VStack(spacing: 12) {
              Text("support_greeting".localizedDynamic)
                .font(.system(size: 16))
                .foregroundColor(.white.opacity(0.9))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            }
            .padding(.top, 4)

            VStack(spacing: 24) {
              subjectFieldView
              attachmentsSectionView
              messageFieldView
            }

            Spacer(minLength: 32)
            sendButtonView
          }
          .padding(20)
        }
      }

      errorBannerView
    }
    .fileImporter(
      isPresented: $showingFilePicker,
      allowedContentTypes: [.item],
      allowsMultipleSelection: false
    ) { result in
      handleFileSelection(result)
    }
    .onChange(of: showingError) { oldValue, newValue in
      if newValue {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
          errorScale = 1.0
          errorOpacity = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
          if self.showingError {
            withAnimation(.spring(response: 0.3)) {
              self.showingError = false
              self.errorScale = 0.8
              self.errorOpacity = 0
            }
          }
        }
      } else {
        errorScale = 0.8
        errorOpacity = 0
      }
    }
  }

  @ViewBuilder
  private var subjectFieldView: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("subject_label".localizedDynamic)
        .font(.system(size: 16, weight: .medium))
        .foregroundColor(.white)

      TextField("enter_subject_placeholder".localizedDynamic, text: $subject)
        .textFieldStyle(.plain)
        .font(.system(size: 16))
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(height: 48)
        .background(InputFieldBackground())
    }
  }

  @ViewBuilder
  private var attachmentsSectionView: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("files_screenshots".localizedDynamic)
          .font(.system(size: 16, weight: .medium))
          .foregroundColor(.white)

        Spacer()

        Text("max_size_10mb".localizedDynamic)
          .font(.system(size: 13))
          .foregroundColor(.white.opacity(0.6))

        Button(action: { showingFilePicker = true }) {
          Image(systemName: "paperclip")
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
              RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.15))
            )
        }
        .buttonStyle(.plain)
      }

      if let doc = selectedDocument {
        filePreviewView(for: doc)
      }
    }
  }

  @ViewBuilder
  private func filePreviewView(for doc: URL) -> some View {
    HStack(spacing: 12) {
      fileIconView(for: doc)

      VStack(alignment: .leading, spacing: 4) {
        Text("selected_file".localizedDynamic)
          .foregroundColor(.white)
          .font(.system(size: 14, weight: .medium))
        Text(doc.lastPathComponent)
          .foregroundColor(.white.opacity(0.6))
          .font(.system(size: 12))
          .lineLimit(1)
      }

      Spacer()

      Button(action: {
        withAnimation(.spring(response: 0.3)) {
          self.selectedDocument = nil
        }
      }) {
        Image(systemName: "xmark.circle.fill")
          .font(.system(size: 20))
          .foregroundColor(.red.opacity(0.8))
      }
      .buttonStyle(.plain)
    }
    .padding(12)
    .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
    .transition(.scale.combined(with: .opacity))
  }

  @ViewBuilder
  private func fileIconView(for doc: URL) -> some View {
    let ext = doc.pathExtension.lowercased()
    let isImage = ext == "jpg" || ext == "jpeg" || ext == "png" || ext == "gif"

    if isImage, let image = NSImage(contentsOf: doc) {
      Image(nsImage: image)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(width: 60, height: 60)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    } else if isImage {
      Image(systemName: "photo.fill")
        .font(.system(size: 32))
        .foregroundColor(.blue.opacity(0.8))
        .frame(width: 60, height: 60)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.blue.opacity(0.1)))
    } else {
      Image(systemName: "doc.fill")
        .font(.system(size: 32))
        .foregroundColor(.blue.opacity(0.8))
        .frame(width: 60, height: 60)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.blue.opacity(0.1)))
    }
  }

  @ViewBuilder
  private var messageFieldView: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("message".localizedDynamic)
        .font(.system(size: 16, weight: .medium))
        .foregroundColor(.white)

      ZStack(alignment: .topLeading) {
        InputFieldBackground()
          .frame(minHeight: 140)

        if message.isEmpty {
          Text("problem_with_placeholder".localizedDynamic)
            .foregroundColor(.white.opacity(0.4))
            .font(.system(size: 16))
            .padding(.horizontal, 16.5)
            .padding(.top, 16)
            .allowsHitTesting(false)
        }

        TextEditor(text: $message)
          .scrollContentBackground(.hidden)
          .foregroundColor(.white)
          .colorScheme(.dark)
          .font(.system(size: 16))
          .frame(minHeight: 140)
          .padding(.horizontal, 12)
          .padding(.vertical, 16)
          .background(Color.clear)
      }
    }
  }

  @ViewBuilder
  private var sendButtonView: some View {
    Button(action: {
      #if DEBUG
        print("DEBUG: CreateTicketView - Send button clicked")
        print("DEBUG: Subject: '\(subject)', isEmpty: \(subject.isEmpty)")
        print("DEBUG: Message: '\(message)', isEmpty: \(message.isEmpty)")
        print("DEBUG: isCreating: \(isCreating)")
      #endif
      createTicket()
    }) {
      HStack(spacing: 8) {
        if isCreating {
          ProgressView()
            .tint(.white)
            .scaleEffect(0.8)
        }
        Text(isCreating ? "sending".localizedDynamic : "send".localizedDynamic)
      }
    }
    .buttonStyle(PrimaryButtonStyle())
    .disabled(subject.isEmpty || message.isEmpty || isCreating)
  }

  @ViewBuilder
  private var errorBannerView: some View {
    if showingError, let errorMessage = errorMessage {
      VStack {
        Spacer()

        HStack(spacing: 12) {
          Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 20))
            .foregroundColor(.red)

          Text(errorMessage)
            .font(.system(size: 14))
            .foregroundColor(.white)
            .lineLimit(2)

          Spacer()

          Button(action: {
            withAnimation(.spring(response: 0.3)) {
              showingError = false
            }
          }) {
            Image(systemName: "xmark")
              .font(.system(size: 14, weight: .semibold))
              .foregroundColor(.white.opacity(0.8))
          }
          .buttonStyle(.plain)
        }
        .padding(16)
        .background(
          RoundedRectangle(cornerRadius: 12)
            .fill(Color.red.opacity(0.9))
            .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
        .scaleEffect(errorScale)
        .opacity(errorOpacity)
      }
    }
  }

  // MARK: - Header

  @ViewBuilder
  private var headerView: some View {
    ZStack {
      HStack {
        Button(action: { onBack?() }) {
          Image(systemName: "chevron.left")
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(.white)
            .frame(width: 44, height: 44)
            .background(backButtonBackground)
        }
        .buttonStyle(.plain)
        Spacer()
      }

      Text("new_message".localizedDynamic)
        .font(.system(size: 20, weight: .semibold))
        .foregroundColor(.white)
    }
    .padding(.horizontal, 20)
    .padding(.top, 20)
    .padding(.bottom, 20)
  }

  @ViewBuilder
  private var backButtonBackground: some View {
    if isLiquidGlassMode {
      ZStack {
        Circle()
          .fill(Color.white.opacity(0.1))
          .background(.ultraThinMaterial, in: Circle())

        Circle()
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
      Circle()
        .fill(Color.white.opacity(0.08))
    }
  }

  private func createTicket() {
    #if DEBUG
      print("DEBUG: CreateTicketView - createTicket() called")
      print("DEBUG: Subject: '\(subject)'")
      print("DEBUG: Message: '\(message)'")
      print("DEBUG: Has document: \(selectedDocument != nil)")
    #endif

    guard !subject.isEmpty && !message.isEmpty else {
      #if DEBUG
        print("DEBUG: CreateTicketView - ERROR: Subject or message is empty")
      #endif
      return
    }

    guard !isCreating else {
      #if DEBUG
        print("DEBUG: CreateTicketView - Already creating ticket, ignoring")
      #endif
      return
    }

    #if DEBUG
      print("DEBUG: CreateTicketView - Starting ticket creation...")
    #endif
    isCreating = true

    // Таймаут защита от зависания
    DispatchQueue.main.asyncAfter(deadline: .now() + 30) {
      if self.isCreating {
        #if DEBUG
          print("DEBUG: CreateTicketView - Timeout reached, resetting isCreating")
        #endif
        self.isCreating = false
      }
    }

    TicketCreationManager.shared.createTicket(
      subject: subject,
      message: message,
      image: nil,
      documentURL: selectedDocument
    ) { result in
      DispatchQueue.main.async {
        self.isCreating = false

        switch result {
        case .success(let ticket):
          #if DEBUG
            print("DEBUG: CreateTicketView - Ticket created successfully: \(ticket.id)")
          #endif
          self.onTicketCreated()
          self.onBack?()

        case .failure(let error):
          #if DEBUG
            print(
              "DEBUG: CreateTicketView - Failed to create ticket: \(error.localizedDescription)")
          #endif
          self.errorMessage = error.localizedDescription
          self.showingError = true
        }
      }
    }
  }

  private func handleFileSelection(_ result: Result<[URL], Error>) {
    switch result {
    case .success(let urls):
      if let url = urls.first {
        selectedDocument = url
      }
    case .failure(let error):
      break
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

    UNUserNotificationCenter.current().add(request) { error in
      if let error = error {
      } else {
      }
    }
  }
}

#Preview("Create Ticket") {
  CreateTicketView(onTicketCreated: {}, onBack: {})
    .frame(width: 393, height: 852)
}
