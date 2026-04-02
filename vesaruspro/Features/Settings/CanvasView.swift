import AppKit
import SwiftUI

/// Canvas view for drawing
struct CanvasView: View {
  let onImageCreated: (NSImage) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var canvasView: NSView?

  var body: some View {
    NavigationStack {
      ZStack {
        AppBackground()

        VStack {
          Text("Рисование")
            .font(.title2)
            .foregroundColor(.white)
            .padding(.top)

          // Canvas area
          CanvasDrawView(onImageCreated: onImageCreated)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
            .cornerRadius(12)
            .padding()
        }
      }
      .navigationTitle("Рисование")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Отмена") {
            dismiss()
          }
          .foregroundColor(.white)
        }
      }
    }
  }
}

/// Canvas drawing view using AppKit
struct CanvasDrawView: NSViewRepresentable {
  let onImageCreated: (NSImage) -> Void

  func makeNSView(context: Context) -> NSView {
    let view = DrawingCanvasView()
    view.onImageCreated = onImageCreated
    return view
  }

  func updateNSView(_ nsView: NSView, context: Context) {
    // No updates needed
  }
}

/// Custom NSView for drawing
class DrawingCanvasView: NSView {
  var onImageCreated: ((NSImage) -> Void)?
  private var path = NSBezierPath()
  private var paths: [NSBezierPath] = []

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    setupView()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    setupView()
  }

  private func setupView() {
    wantsLayer = true
    layer?.backgroundColor = NSColor.white.cgColor

    // Add clear and save buttons
    let buttonStack = NSStackView()
    buttonStack.orientation = .horizontal
    buttonStack.distribution = .fillEqually
    buttonStack.spacing = 10

    let clearButton = NSButton(title: "Очистить", target: self, action: #selector(clearCanvas))
    let saveButton = NSButton(title: "Готово", target: self, action: #selector(saveImage))

    clearButton.bezelStyle = .rounded
    saveButton.bezelStyle = .rounded

    buttonStack.addArrangedSubview(clearButton)
    buttonStack.addArrangedSubview(saveButton)

    addSubview(buttonStack)
    buttonStack.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      buttonStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
      buttonStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      buttonStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      buttonStack.heightAnchor.constraint(equalToConstant: 30),
    ])
  }

  override func mouseDown(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    path = NSBezierPath()
    path.move(to: point)
    path.lineWidth = 3.0
  }

  override func mouseDragged(with event: NSEvent) {
    let point = convert(event.locationInWindow, from: nil)
    path.line(to: point)
    needsDisplay = true
  }

  override func mouseUp(with event: NSEvent) {
    paths.append(path)
  }

  override func draw(_ dirtyRect: NSRect) {
    super.draw(dirtyRect)

    NSColor.white.setFill()
    dirtyRect.fill()

    NSColor.black.setStroke()
    for savedPath in paths {
      savedPath.stroke()
    }

    path.stroke()
  }

  @objc private func clearCanvas() {
    paths.removeAll()
    path = NSBezierPath()
    needsDisplay = true
  }

  @objc private func saveImage() {
    guard let image = createImage() else { return }
    onImageCreated?(image)
  }

  private func createImage() -> NSImage? {
    guard let bitmapRep = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }

    cacheDisplay(in: bounds, to: bitmapRep)

    let image = NSImage(size: bounds.size)
    image.addRepresentation(bitmapRep)
    return image
  }
}

#Preview {
  CanvasView { image in
  }
}
