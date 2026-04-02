import AppKit
import Combine
import CoreImage
import Foundation
import SwiftUI

struct SubscriptionView: View {
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true
  @State private var deviceId: String = ""
  @State private var deviceModel: String = ""
  @ObservedObject private var remoteConfigManager = RemoteConfigManager.shared
  @StateObject private var optionsService = OptionsService.shared
  @State private var shouldHideButtons: Bool

  // Subscription sharing
  @StateObject private var invitationService = InvitationService()
  @State private var showQRSheet: Bool = false
  @State private var deviceToUnbind: SubscriptionDevice? = nil

  var onNavigate: (TabItem) -> Void

  init(onNavigate: @escaping (TabItem) -> Void) {
    self.onNavigate = onNavigate
    // Use pre-calculated version check result from app loading
    let shouldHide = UserDefaults.standard.bool(forKey: "should_hide_subscription_buttons")
    self._shouldHideButtons = State(initialValue: shouldHide)
  }

  var body: some View {
    ZStack {
      // Background Gradient
      AppBackground()

      VStack(spacing: 0) {
        // Header
        Text("subscription".localizedDynamic)
          .font(.system(size: 20, weight: .semibold))
          .foregroundColor(.white)
          .padding(.top, 20)
          .padding(.bottom, 30)

        ScrollView {
          VStack(spacing: 20) {
            // ID Card
            VStack(spacing: 0) {
              HStack {
                Spacer()
                Text("ID \(deviceId)")
                  .font(.system(size: 14))
                  .foregroundColor(.white)
                  .lineLimit(1)
                  .truncationMode(.middle)

                Button(action: {
                  // Copy Action
                  let pasteboard = NSPasteboard.general
                  pasteboard.clearContents()
                  pasteboard.setString(deviceId, forType: .string)
                }) {
                  Image(systemName: "doc.on.doc")
                    .foregroundColor(.white.opacity(0.7))
                    .font(.system(size: 14))
                }
                .buttonStyle(.plain)
                Spacer()
              }
              .padding(16)
              .glassCard(isLiquidGlass: isLiquidGlassMode)
            }

            // Subscription Status Card
            if !shouldHideButtons {
              HStack(spacing: 16) {
                let isActive = UserDefaults.standard.bool(forKey: "subscription_active")
                let expiryDate =
                  UserDefaults.standard.string(forKey: "subscription_expiry_date") ?? "unknown"
                let activeUntil =
                  UserDefaults.standard.string(forKey: "subscription_active_until") ?? "unknown"

                Image(
                  systemName: isActive ? "checkmark.shield.fill" : "exclamationmark.shield.fill"
                )
                .font(.system(size: 30))
                .foregroundColor(isActive ? Color(hex: "00FF94") : .orange)
                .frame(width: 40)

                VStack(alignment: .leading, spacing: 4) {
                  Text("subscription_status".localizedDynamic)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.6))

                  VStack(alignment: .leading, spacing: 2) {
                    Text(isActive ? "active".localizedDynamic : "expired".localizedDynamic)
                      .font(.system(size: 16, weight: .medium))
                      .foregroundColor(.white)

                    if let expiryDate = UserDefaults.standard.string(
                      forKey: "subscription_expiry_date"), !expiryDate.isEmpty
                    {
                      Text("until".localizedDynamic + ": \(expiryDate)")
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.7))
                    } else {
                      Text("subscription_managed_by_system".localizedDynamic)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.7))
                    }
                  }
                }

                Spacer()
              }
              .padding(16)
              .glassCard(isLiquidGlass: isLiquidGlassMode)
            }

            // MARK: - Connected Devices
            HStack {
              Text("devices_in_subscription".localizedDynamic)
                .font(.caption)
                .foregroundColor(.white.opacity(0.5))
                .textCase(.uppercase)
              Spacer()
              Button(action: { invitationService.loadDevices() }) {
                Image(
                  systemName: invitationService.isLoadingDevices
                    ? "arrow.clockwise" : "arrow.clockwise"
                )
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.5))
                .rotationEffect(invitationService.isLoadingDevices ? .degrees(360) : .degrees(0))
                .animation(
                  invitationService.isLoadingDevices
                    ? .linear(duration: 1).repeatForever(autoreverses: false) : .default,
                  value: invitationService.isLoadingDevices)
              }
              .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)

            // Current device — always shown regardless of server response
            HStack(spacing: 16) {
              Image(systemName: "laptopcomputer")
                .font(.system(size: 30))
                .foregroundColor(.white.opacity(0.6))
                .frame(width: 40)

              VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                  Circle()
                    .fill(Color(hex: "00FF94"))
                    .frame(width: 8, height: 8)
                  Text("your_device".localizedDynamic)
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.6))
                  Text("role_owner".localizedDynamic)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(hex: "FFB800"))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(hex: "FFB800").opacity(0.15)))
                }
                Text(deviceModel)
                  .font(.system(size: 16, weight: .medium))
                  .foregroundColor(.white)
              }
              Spacer()
            }
            .padding(16)
            .glassCard(isLiquidGlass: isLiquidGlassMode)

            // Other devices from server (current device filtered out for safety)
            if invitationService.isLoadingDevices {
              HStack {
                Spacer()
                ProgressView()
                  .progressViewStyle(CircularProgressViewStyle(tint: .white))
                  .padding()
                Spacer()
              }
            } else {
              ForEach(invitationService.devices.filter { $0.deviceId != deviceId }) { device in
                DeviceRowView(
                  device: device, currentDeviceId: deviceId, isLiquidGlassMode: isLiquidGlassMode
                ) {
                  deviceToUnbind = device
                  showUnbindAlert(device: device)
                }
              }
            }

            // MARK: - Linked Devices / Sharing
            VStack(alignment: .leading, spacing: 12) {
              Text("linked_devices".localizedDynamic)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)

              Text("connect_other_devices_description".localizedDynamic)
                .font(.caption)
                .foregroundColor(.white.opacity(0.6))

              HStack(spacing: 12) {
                // Show QR Code
                Button {
                  showQRSheet = true
                  invitationService.generateInvitationCode { _ in }
                } label: {
                  VStack(spacing: 8) {
                    Image(systemName: "qrcode")
                      .font(.system(size: 28))
                      .foregroundColor(.white)
                    Text("show_qr_code".localizedDynamic)
                      .font(.caption)
                      .foregroundColor(.white)
                      .multilineTextAlignment(.center)
                    Text("connect_this_to_other".localizedDynamic)
                      .font(.caption2)
                      .foregroundColor(.white.opacity(0.6))
                      .multilineTextAlignment(.center)
                  }
                  .padding(12)
                  .frame(maxWidth: .infinity)
                  .glassCard(isLiquidGlass: isLiquidGlassMode)
                }
                .buttonStyle(.plain)

                // Enter invitation code
                Button {
                  showEnterCodeAlert()
                } label: {
                  VStack(spacing: 8) {
                    Image(systemName: "qrcode.viewfinder")
                      .font(.system(size: 28))
                      .foregroundColor(.white)
                    Text("scan_qr_code".localizedDynamic)
                      .font(.caption)
                      .foregroundColor(.white)
                      .multilineTextAlignment(.center)
                    Text("connect_to_existing".localizedDynamic)
                      .font(.caption2)
                      .foregroundColor(.white.opacity(0.6))
                      .multilineTextAlignment(.center)
                  }
                  .padding(12)
                  .frame(maxWidth: .infinity)
                  .glassCard(isLiquidGlass: isLiquidGlassMode)
                }
                .buttonStyle(.plain)
              }
            }
            .padding(16)
            .glassCard(isLiquidGlass: isLiquidGlassMode)
          }
          .padding(.horizontal, 20)
        }

        Spacer()

        // Personal Account Button above navigation
        if !shouldHideButtons {
          PersonalAccountButton(isLiquidGlassMode: isLiquidGlassMode) {
            openPersonalAccount()
          }
          .padding(.horizontal, 20)
          .padding(.bottom, 10)
        }

        // Bottom Navigation Bar
        LiquidGlassTabBar(
          activeTab: .subscription,
          onNavigate: onNavigate
        )
      }
    }
    .onAppear {
      self.deviceModel = Host.current().localizedName ?? "Mac"
      self.deviceId = APIClient.getDeviceID()
      invitationService.loadDevices()

      // Log subscription status for debugging
      #if DEBUG
        let isActive = UserDefaults.standard.bool(forKey: "subscription_active")
        let expiryDate =
          UserDefaults.standard.string(forKey: "subscription_expiry_date") ?? "unknown"
        let activeUntil =
          UserDefaults.standard.string(forKey: "subscription_active_until") ?? "unknown"

        print("[SubscriptionView] Displaying subscription status:")
        print("[SubscriptionView] subscription_active = \(isActive)")
        print("[SubscriptionView] subscription_expiry_date = \(expiryDate)")
        print("[SubscriptionView] subscription_active_until = \(activeUntil)")
      #endif
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification))
    { _ in
      // Refresh devices when app comes back to foreground (e.g. after changes on another device)
      invitationService.loadDevices()
    }
    .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in
      // Periodic refresh every 30 seconds while view is visible
      invitationService.loadDevices()
    }
    .sheet(isPresented: $showQRSheet) {
      QRCodeSheetView(invitationService: invitationService)
    }
  }

  // MARK: - Sharing Helpers

  private func showEnterCodeAlert() {
    let alert = NSAlert()
    alert.messageText = "accept_invitation".localizedDynamic
    alert.informativeText = "enter_invitation_code".localizedDynamic
    alert.addButton(withTitle: "accept_invitation".localizedDynamic)
    alert.addButton(withTitle: "cancel".localizedDynamic)

    let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
    textField.placeholderString = "enter_code_placeholder".localizedDynamic
    alert.accessoryView = textField

    let response = alert.runModal()
    if response == .alertFirstButtonReturn {
      let code = textField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      guard !code.isEmpty else { return }
      acceptInvitationCode(code)
    }
  }

  private func acceptInvitationCode(_ code: String) {
    invitationService.acceptInvitation(code: code) { result in
      DispatchQueue.main.async {
        switch result {
        case .success:
          let alert = NSAlert()
          alert.messageText = "invitation_accepted".localizedDynamic
          alert.addButton(withTitle: "ok".localizedDynamic)
          alert.runModal()
        case .failure(let error):
          self.showError(error.localizedDescription)
        }
      }
    }
  }

  private func showUnbindAlert(device: SubscriptionDevice) {
    let currentDeviceId = APIClient.getDeviceID()
    let subscriptionRole = UserDefaults.standard.string(forKey: "subscription_role") ?? "owner"
    let isCurrent = device.deviceId == currentDeviceId
    let isCoOwner = subscriptionRole != "owner"
    let isLeave = isCurrent && isCoOwner

    let alert = NSAlert()
    alert.messageText =
      isLeave ? "leave_subscription".localizedDynamic : "unbind_device".localizedDynamic
    alert.informativeText =
      isLeave
      ? "leave_subscription_confirm".localizedDynamic : "unbind_device_confirm".localizedDynamic
    alert.addButton(
      withTitle: isLeave ? "leave_subscription".localizedDynamic : "unbind_device".localizedDynamic)
    alert.addButton(withTitle: "cancel".localizedDynamic)
    alert.alertStyle = .warning

    let response = alert.runModal()
    if response == .alertFirstButtonReturn {
      if isLeave {
        invitationService.leaveInvitation { result in
          DispatchQueue.main.async {
            if case .failure(let error) = result {
              self.showError(error.localizedDescription)
            }
          }
        }
      } else {
        invitationService.unbindDevice(targetDeviceId: device.id) { result in
          DispatchQueue.main.async {
            if case .failure(let error) = result {
              self.showError(error.localizedDescription)
            }
          }
        }
      }
    }
  }

  private func showError(_ message: String) {
    let alert = NSAlert()
    alert.messageText = "error".localizedDynamic
    alert.informativeText = message
    alert.addButton(withTitle: "ok".localizedDynamic)
    alert.runModal()
  }

  private func openPersonalAccount() {
    guard let accountURLString = remoteConfigManager.globalSettings?.accountURL,
      !accountURLString.isEmpty
    else {
      showAccountURLNotConfiguredAlert()
      return
    }

    // Get OTP code and construct URL with auth parameter
    APIClient.shared.getOTPCode { result in
      DispatchQueue.main.async {
        switch result {
        case .success(let otpResponse):
          // Construct URL with auth code, removing trailing slash if present
          let baseURL =
            accountURLString.hasSuffix("/") ? String(accountURLString.dropLast()) : accountURLString
          let urlWithAuth = "\(baseURL)/auth?authCode=\(otpResponse.authCode)"

          if let url = URL(string: urlWithAuth) {
            NSWorkspace.shared.open(url)
          } else {
            showAccountURLNotConfiguredAlert()
          }

        case .failure(_):
          // Fallback: open account URL without auth code
          if let url = URL(string: accountURLString) {
            NSWorkspace.shared.open(url)
          } else {
            showAccountURLNotConfiguredAlert()
          }
        }
      }
    }
  }

  private func showAccountURLNotConfiguredAlert() {
    let alert = NSAlert()
    alert.messageText = "personal_account".localizedDynamic
    alert.informativeText = "account_url_not_configured".localizedDynamic
    alert.addButton(withTitle: "ok".localizedDynamic)
    alert.runModal()
  }

}

// MARK: - Glass Card ViewModifier

private struct GlassCardModifier: ViewModifier {
  let isLiquidGlass: Bool

  func body(content: Content) -> some View {
    content.background(
      Group {
        if isLiquidGlass {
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
            .fill(Color.white.opacity(0.1))
        }
      }
    )
  }
}

extension View {
  func glassCard(isLiquidGlass: Bool) -> some View {
    modifier(GlassCardModifier(isLiquidGlass: isLiquidGlass))
  }
}

// MARK: - Device Row View

struct DeviceRowView: View {
  let device: SubscriptionDevice
  let currentDeviceId: String
  let isLiquidGlassMode: Bool
  let onUnbind: () -> Void

  @AppStorage("subscription_role") private var subscriptionRole: String = "owner"
  private var isCurrent: Bool { device.deviceId == currentDeviceId }
  private var isOwner: Bool { subscriptionRole == "owner" }
  // Device is owner if: I'm owner and it's mine, OR I'm co_owner and it's not mine
  private var deviceIsOwner: Bool { isOwner ? isCurrent : !isCurrent }
  // Can show unbind: owner removes non-current, co_owner removes only current (leave)
  private var canUnbind: Bool { (isCurrent && !isOwner) || (!isCurrent && isOwner) }

  var body: some View {
    HStack(spacing: 16) {
      Image(systemName: device.platformIcon)
        .font(.system(size: 30))
        .foregroundColor(.white.opacity(0.6))
        .frame(width: 40)

      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Circle()
            .fill(device.isActive ? Color(hex: "00FF94") : .orange)
            .frame(width: 8, height: 8)
          Text(
            device.isActive
              ? "status_working".localizedDynamic
              : "status_disconnected".localizedDynamic
          )
          .font(.caption)
          .foregroundColor(device.isActive ? Color(hex: "00FF94") : .orange)

          Text(deviceIsOwner ? "role_owner".localizedDynamic : "role_member".localizedDynamic)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(deviceIsOwner ? Color(hex: "FFB800") : Color(hex: "5B4DFF"))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
              Capsule()
                .fill(
                  deviceIsOwner
                    ? Color(hex: "FFB800").opacity(0.15) : Color(hex: "5B4DFF").opacity(0.15))
            )
        }

        Text(device.deviceName)
          .font(.system(size: 16, weight: .medium))
          .foregroundColor(.white)

        if !device.formattedExpiryDate.isEmpty {
          Text("subscription_active_until".localizedDynamic + " " + device.formattedExpiryDate)
            .font(.caption2)
            .foregroundColor(.white.opacity(0.7))
        }
      }

      Spacer()

      if canUnbind {
        Menu {
          Button(role: .destructive) {
            onUnbind()
          } label: {
            Label(
              isCurrent && !isOwner
                ? "leave_subscription".localizedDynamic : "unbind_device".localizedDynamic,
              systemImage: isCurrent && !isOwner ? "arrow.right.square" : "xmark.circle"
            )
          }
        } label: {
          Image(systemName: "ellipsis")
            .foregroundColor(.white.opacity(0.5))
            .frame(width: 28, height: 28)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
      }
    }
    .padding(16)
    .glassCard(isLiquidGlass: isLiquidGlassMode)
  }
}

// MARK: - QR Code Sheet (reliable macOS full modal)

struct QRCodeSheetView: View {
  @ObservedObject var invitationService: InvitationService
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 20) {
      HStack {
        Text("invitation_code".localizedDynamic)
          .font(.system(size: 18, weight: .semibold))
        Spacer()
        Button {
          dismiss()
        } label: {
          Image(systemName: "xmark.circle.fill")
            .font(.system(size: 22))
            .foregroundColor(.secondary)
        }
        .buttonStyle(.plain)
      }

      if invitationService.isGeneratingCode {
        VStack(spacing: 12) {
          ProgressView()
            .progressViewStyle(CircularProgressViewStyle())
            .scaleEffect(1.5)
            .frame(width: 180, height: 180)
          Text("generating_qr".localizedDynamic)
            .font(.caption)
            .foregroundColor(.secondary)
        }
      } else if invitationService.invitationCode.isEmpty {
        VStack(spacing: 12) {
          Image(systemName: "exclamationmark.triangle")
            .font(.system(size: 40))
            .foregroundColor(.orange)
          Text("qr_generation_failed".localizedDynamic)
            .font(.body)
            .foregroundColor(.secondary)
            .multilineTextAlignment(.center)
          if let errMsg = invitationService.errorMessage {
            Text(errMsg)
              .font(.caption)
              .foregroundColor(.red)
              .multilineTextAlignment(.center)
          }
          Button("retry".localizedDynamic) {
            invitationService.generateInvitationCode { _ in }
          }
          .buttonStyle(.borderedProminent)
        }
        .frame(width: 180, height: 180)
      } else {
        if let qrImage = makeQRCode(from: invitationService.invitationCode) {
          Image(nsImage: qrImage)
            .resizable()
            .interpolation(.none)
            .frame(width: 200, height: 200)
            .cornerRadius(12)
        }

        Text(invitationService.invitationCode)
          .font(.system(size: 18, weight: .bold, design: .monospaced))
          .padding(.horizontal, 16)
          .padding(.vertical, 8)
          .background(Color.secondary.opacity(0.12))
          .cornerRadius(8)

        Button {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(invitationService.invitationCode, forType: .string)
        } label: {
          Label("copy_code".localizedDynamic, systemImage: "doc.on.doc")
        }
        .buttonStyle(.borderedProminent)
      }

      Text("share_qr_description".localizedDynamic)
        .font(.caption)
        .foregroundColor(.secondary)
        .multilineTextAlignment(.center)
    }
    .padding(24)
    .frame(width: 300)
  }

  private func makeQRCode(from string: String) -> NSImage? {
    guard !string.isEmpty else { return nil }
    // CIQRCodeGenerator works best with ISO-Latin-1 data
    let data = string.data(using: .isoLatin1) ?? Data(string.utf8)
    guard let filter = CIFilter(name: "CIQRCodeGenerator") else {
      print("[QR] CIFilter unavailable")
      return nil
    }
    filter.setValue(data, forKey: "inputMessage")
    filter.setValue("M", forKey: "inputCorrectionLevel")
    guard let ciImage = filter.outputImage else {
      print("[QR] No output image from filter")
      return nil
    }
    let scale: CGFloat = 12
    let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    // Use NSCIImageRep — more reliable than CIContext on macOS
    let rep = NSCIImageRep(ciImage: scaled)
    let nsImage = NSImage(size: rep.size)
    nsImage.addRepresentation(rep)
    print("[QR] Generated image size: \(rep.size)")
    return nsImage
  }
}

// MARK: - Personal Account Button Component

struct PersonalAccountButton: View {
  let isLiquidGlassMode: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 16) {
        Image(systemName: "person.circle.fill")
          .font(.system(size: 30))
          .foregroundColor(Color(hex: "5B4DFF"))
          .frame(width: 40)

        VStack(alignment: .leading, spacing: 4) {
          Text("personal_account".localizedDynamic)
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(.white)

          Text("manage_subscription_settings".localizedDynamic)
            .font(.caption)
            .foregroundColor(.white.opacity(0.6))
        }

        Spacer()

        Image(systemName: "chevron.right")
          .font(.system(size: 14))
          .foregroundColor(.white.opacity(0.4))
      }
      .padding(16)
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
              .fill(Color.white.opacity(0.1))
          }
        }
      )
    }
    .buttonStyle(.plain)
  }
}

#Preview("Subscription") {
  SubscriptionView(onNavigate: { _ in })
    .frame(width: 393, height: 852)
}
