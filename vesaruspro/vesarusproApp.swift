import FirebaseCore
import FirebaseMessaging
import SwiftUI
import UserNotifications

enum AppState {
  case splash
  case privacyPolicy
  case agentSetup
  case mainContent
  case paywall
}

@main
struct vesarusproApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
  @State private var appState: AppState = .splash
  @AppStorage("hasAcceptedPrivacyPolicy") private var hasAcceptedPrivacyPolicy: Bool = false
  @AppStorage("hasCompletedAgentSetup") private var hasCompletedAgentSetup: Bool = false
  @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding: Bool = false

  init() {
    // Конфигурируем Firebase максимально рано — до инициализации AppDelegate
    if FirebaseApp.app() == nil {
      FirebaseApp.configure()
    }
  }

  var body: some Scene {
    Window("VezarusPro", id: "main") {
      ZStack {
        switch appState {
        case .splash:
          SplashView(appState: $appState)
            .onAppear {
              // Определяем следующий экран после загрузки
              DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                determineNextScreen()
              }
            }
        case .privacyPolicy:
          FirstLaunchPrivacyView(
            showPrivacyPolicy: Binding(
              get: { true },
              set: { _ in
                hasAcceptedPrivacyPolicy = true
                moveToNextScreen()
              }
            ))
        case .agentSetup:
          AgentModeSetupView(onComplete: $hasCompletedAgentSetup)
            .onChange(of: hasCompletedAgentSetup) { oldValue, newValue in
              if newValue {
                hasCompletedOnboarding = true  // Пропускаем онбординг для Agent режима
                appState = .mainContent
              }
            }
        case .mainContent:
          ContentView()
        case .paywall:
          PaywallView()
        }
      }
      .onOpenURL { url in
        handleDeepLink(url)
      }
      .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("HandleDeepLink"))) {
        notification in
        if let url = notification.object as? URL {
          handleDeepLink(url)
        }
      }
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 450, height: 700)
    .commands {
      // Отключаем создание новых окон через меню
      CommandGroup(replacing: .newItem) {}
    }
  }

  private func handleDeepLink(_ url: URL) {
    #if DEBUG
      print("[DeepLink] Received URL: \(url.absoluteString)")
      print("[DeepLink] Scheme: \(url.scheme ?? "nil")")
    #endif

    // Показываем главное окно вместо создания нового
    DispatchQueue.main.async {
      self.appDelegate.showMainWindow()
    }

    // Проверяем схему veilnet:vezaruspro/...
    guard url.scheme == "veilnet" else {
      #if DEBUG
        print("[DeepLink] Unknown scheme, ignoring")
      #endif
      return
    }

    // Парсим всю строку URL
    let urlString = url.absoluteString.lowercased()
    #if DEBUG
      print("[DeepLink] URL string: \(urlString)")
    #endif

    // veilnet://agent — переключение в Agent Mode
    if urlString.contains("agent") {
      #if DEBUG
        print("[DeepLink] Switching to Agent Mode")
      #endif
      DispatchQueue.main.async {
        let manager = AppModeManager.shared
        UserDefaults.standard.set("agent", forKey: "appMode")
        UserDefaults.standard.synchronize()
        manager.currentMode = .agent
        self.hasAcceptedPrivacyPolicy = true
        self.hasCompletedAgentSetup = true
        self.hasCompletedOnboarding = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
          self.appState = .mainContent
        }
      }
      // Если ссылка содержит vezaruspro, переключаемся на стандартный режим
    } else if urlString.contains("vezaruspro") {
      #if DEBUG
        print("[DeepLink] Switching to Standard Mode")
      #endif
      DispatchQueue.main.async {
        let manager = AppModeManager.shared

        // Сначала устанавливаем режим в UserDefaults
        UserDefaults.standard.set("standard", forKey: "appMode")
        UserDefaults.standard.synchronize()

        // Затем обновляем менеджер
        manager.currentMode = .standard

        // Помечаем, что настройка завершена
        self.hasAcceptedPrivacyPolicy = true
        self.hasCompletedAgentSetup = true
        self.hasCompletedOnboarding = true

        // Переходим к основному экрану после небольшой задержки для обновления UI
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
          self.appState = .mainContent
        }
      }
    } else {
      // Неизвестный диплинк — игнорируем
    }
  }

  private func determineNextScreen() {
    if !hasAcceptedPrivacyPolicy {
      appState = .privacyPolicy
    } else if !hasCompletedAgentSetup {
      appState = .agentSetup
    } else if !hasCompletedOnboarding {
      appState = .mainContent  // Пропускаем онбординг если нет отдельного экрана
    } else {
      appState = .mainContent
    }
  }

  private func moveToNextScreen() {
    if !hasCompletedAgentSetup {
      appState = .agentSetup
    } else if !hasCompletedOnboarding {
      appState = .mainContent
    } else {
      appState = .mainContent
    }
  }
}

class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate,
  UNUserNotificationCenterDelegate, MessagingDelegate
{

  private var statusItem: NSStatusItem?
  private weak var mainWindow: NSWindow?

  // Called by macOS when app receives a URL (most reliable path on macOS)
  func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls {
      NotificationCenter.default.post(name: NSNotification.Name("HandleDeepLink"), object: url)
    }
  }

  // Keep app running when window is closed (Solution 2)
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  // Reopen window when user clicks on Dock icon
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showMainWindow()
    return true
  }

  @objc func showMainWindow() {
    let window = mainWindow ?? NSApplication.shared.windows.first(where: { !($0 is NSPanel) })
    window?.makeKeyAndOrderFront(nil)
    NSApplication.shared.activate(ignoringOtherApps: true)
  }

  private func setupStatusBarItem() {
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    guard let button = statusItem?.button else { return }

    // Use menu bar icon (icon only, no text)
    if let icon = NSImage(named: "MenuBarIcon") {
      let size = NSStatusBar.system.thickness - 4
      icon.size = NSSize(width: size, height: size)
      icon.isTemplate = true
      button.image = icon
      button.imageScaling = .scaleProportionallyUpOrDown
    } else {
      button.image = NSImage(
        systemSymbolName: "shield.fill", accessibilityDescription: "VezarusPro")
    }
    button.action = #selector(statusBarButtonClicked)
    button.target = self

    // Menu for tray icon
    let menu = NSMenu()
    menu.addItem(
      NSMenuItem(
        title: NSLocalizedString("tray_open", comment: ""), action: #selector(showMainWindow),
        keyEquivalent: ""))
    menu.addItem(NSMenuItem.separator())
    menu.addItem(
      NSMenuItem(
        title: NSLocalizedString("tray_quit", comment: ""), action: #selector(quitApp),
        keyEquivalent: "q"))
    statusItem?.menu = menu
  }

  @objc private func statusBarButtonClicked() {
    showMainWindow()
  }

  @objc private func quitApp() {
    NSApplication.shared.terminate(nil)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Configure Firebase FIRST — must be before any Firebase service usage
    if FirebaseApp.app() == nil {
      FirebaseApp.configure()
      #if DEBUG
        print("[Firebase] Configured successfully in applicationDidFinishLaunching")
      #endif
    }

    // Set NSApplicationCrashOnExceptions to true for better crash reporting
    UserDefaults.standard.register(defaults: ["NSApplicationCrashOnExceptions": true])

    // Setup tray icon
    setupStatusBarItem()

    // Save reference to main window and set delegate to intercept close
    DispatchQueue.main.async {
      if let window = NSApplication.shared.windows.first {
        self.mainWindow = window
        window.delegate = self
      }
    }

    // Setup Firebase Messaging
    Messaging.messaging().delegate = self
    UNUserNotificationCenter.current().delegate = self

    // Request notification permissions
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) {
      granted, error in
      if let error = error {
        #if DEBUG
          print("[Firebase] Notification permission error: \(error.localizedDescription)")
        #endif
        return
      }

      if granted {
        DispatchQueue.main.async {
          NSApplication.shared.registerForRemoteNotifications()
        }
      }
    }
  }

  // MARK: - MessagingDelegate
  func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
    #if DEBUG
      print("[Firebase] FCM Token: \(fcmToken ?? "N/A")")
    #endif

    // Store token for API calls if needed
    if let token = fcmToken {
      UserDefaults.standard.set(token, forKey: "fcm_token")
    }
  }

  // MARK: - UNUserNotificationCenterDelegate

  private func createMessageFromNotification(title: String, body: String) {
    guard !title.isEmpty && !body.isEmpty else { return }

    let message = Message(
      id: UUID().uuidString,
      title: title,
      body: body,
      timestamp: Date(),
      isRead: false
    )

    MessagesManager.shared.addMessage(message)
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    _ = notification.request.content.userInfo

    let title = notification.request.content.title
    let body = notification.request.content.body

    createMessageFromNotification(title: title, body: body)

    completionHandler([.banner, .sound, .badge])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    _ = response.notification.request.content.userInfo

    let title = response.notification.request.content.title
    let body = response.notification.request.content.body

    createMessageFromNotification(title: title, body: body)

    completionHandler()
  }

  // MARK: - NSWindowDelegate
  // Hide window instead of closing it so it can be reopened via tray/dock
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    sender.orderOut(nil)
    return false
  }
}
