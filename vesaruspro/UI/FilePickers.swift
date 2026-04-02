import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Image picker wrapper for SwiftUI (macOS)
struct ImagePicker: View {
  @Binding var image: NSImage?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack {
      Text("Select an image")
        .font(.headline)
        .padding()

      Button("Choose Image") {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.image, .jpeg, .png]
        panel.message = "Select an image"

        panel.begin { response in
          if response == .OK, let url = panel.url {
            self.image = NSImage(contentsOf: url)
          }
          dismiss()
        }
      }
      .buttonStyle(.borderedProminent)
      .padding()

      Button("Cancel") {
        dismiss()
      }
      .buttonStyle(.bordered)
      .padding(.bottom)
    }
    .frame(width: 300, height: 200)
  }
}

/// Document picker wrapper for SwiftUI (macOS)
struct DocumentPicker: View {
  @Binding var documentURL: URL?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack {
      Text("Select a file")
        .font(.headline)
        .padding()

      Button("Choose File") {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [
          .pdf,
          .text,
          .plainText,
          .image,
          .jpeg,
          .png,
          .data,
        ]
        panel.message = "Select a file"

        panel.begin { response in
          if response == .OK {
            self.documentURL = panel.url
          }
          dismiss()
        }
      }
      .buttonStyle(.borderedProminent)
      .padding()

      Button("Cancel") {
        dismiss()
      }
      .buttonStyle(.bordered)
      .padding(.bottom)
    }
    .frame(width: 300, height: 200)
  }
}
