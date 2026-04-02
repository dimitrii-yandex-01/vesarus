import Combine
import SwiftUI

// MARK: - Support Tickets List View
struct SupportTicketsListView: View {
  @AppStorage("isLiquidGlassMode") private var isLiquidGlassMode: Bool = true
  @ObservedObject private var unreadManager = UnreadMessagesManager.shared
  @State private var showingCreateTicket = false
  @State private var tickets: [SupportTicket] = []
  @State private var isLoading = false
  @State private var selectedTicket: SupportTicket?
  @State private var refreshTrigger = 0  // Для принудительного обновления UI
  @State private var lastLoadTime: Date? = nil  // Время последней загрузки
  @State private var notificationToken: NSObjectProtocol? = nil

  enum NavigationState: Equatable {
    case list
    case createTicket
    case ticketDetail(SupportTicket)

    static func == (lhs: NavigationState, rhs: NavigationState) -> Bool {
      switch (lhs, rhs) {
      case (.list, .list), (.createTicket, .createTicket):
        return true
      case (.ticketDetail(let lhsTicket), .ticketDetail(let rhsTicket)):
        return lhsTicket.id == rhsTicket.id
      default:
        return false
      }
    }
  }

  @State private var navigationState: NavigationState = .list

  var onBack: (() -> Void)?

  // Инициализируем из кеша чтобы сразу показать тикеты без мигания
  init(onBack: (() -> Void)? = nil) {
    self.onBack = onBack
    self._tickets = State(initialValue: SupportTicketService.shared.cachedTickets)
  }

  var body: some View {
    ZStack {
      // Background Gradient
      AppBackground()

      Group {
        switch navigationState {
        case .list:
          ticketListView
        case .createTicket:
          CreateTicketView(
            onTicketCreated: {
              loadTickets()
              navigationState = .list
            },
            onBack: {
              navigationState = .list
            })
        case .ticketDetail(let ticket):
          SimpleTicketDetailView(
            ticket: ticket,
            onTicketUpdated: { loadTickets(force: true) },
            refreshParentList: { loadTickets(force: true) },
            onBack: {
              navigationState = .list
            },
            onCreateNewTicket: {
              navigationState = .createTicket
            }
          )
          .id(ticket.id)  // Пересоздаем view для каждого тикета
        }
      }
    }
    .onAppear {
      loadTickets()
      setupNotificationObserver()
    }
    .onDisappear {
      removeNotificationObserver()
    }
    .onChange(of: navigationState) { oldValue, newValue in
      if case .list = newValue {
        // Обновляем список при возврате, но только если прошло больше 2 секунд
        if let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) > 2 {
          loadTickets()
        } else if lastLoadTime == nil {
          // Первая загрузка
          loadTickets()
        }
      } else {
        isLoading = false
      }
    }
    .onReceive(unreadManager.objectWillChange) { _ in
      // При изменении unreadManager обновляем UI
      refreshTrigger += 1
    }
  }

  private var ticketListView: some View {
    VStack(spacing: 0) {
      // Header with close and create buttons
      HStack {
        Button(action: {
          onBack?()
        }) {
          Image(systemName: "xmark")
            .font(.system(size: 16, weight: .medium))
            .foregroundColor(.white)
            .frame(width: 44, height: 44)
            .background(
              Group {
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
            )
        }
        .buttonStyle(.plain)

        Spacer()

        Text("support".localizedDynamic)
          .font(.system(size: 20, weight: .semibold))
          .foregroundColor(.white)

        Spacer()

        Button(action: {
          navigationState = .createTicket
        }) {
          HStack(spacing: 6) {
            Image(systemName: "plus")
              .font(.system(size: 16, weight: .medium))
            Text("create".localizedDynamic)
              .font(.system(size: 16, weight: .medium))
          }
          .foregroundColor(.white)
          .padding(.horizontal, 20)
          .padding(.vertical, 12)
          .background(
            Group {
              if isLiquidGlassMode {
                ZStack {
                  RoundedRectangle(cornerRadius: 22)
                    .fill(Color.white.opacity(0.1))
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))

                  RoundedRectangle(cornerRadius: 22)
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
                RoundedRectangle(cornerRadius: 22)
                  .fill(Color.white.opacity(0.08))
              }
            }
          )
        }
        .buttonStyle(.plain)
      }
      .padding(.horizontal, 20)
      .padding(.top, 20)
      .padding(.bottom, 30)

      if tickets.isEmpty && isLoading {
        // Первая загрузка - показываем спиннер
        Spacer()
        ProgressView()
          .tint(.white)
          .scaleEffect(1.5)
        Spacer()

        // Create ticket button at bottom
        SettingsSimpleButton(title: "create_ticket".localizedDynamic) {
          navigationState = .createTicket
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
      } else if tickets.isEmpty && !isLoading {
        // Empty State - matching the design
        Spacer()

        VStack(spacing: 16) {
          Text("no_tickets_yet".localizedDynamic)
            .font(.system(size: 22, weight: .medium))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .underline(true, color: .white)

          Text("tickets_description".localizedDynamic)
            .font(.system(size: 16))
            .foregroundColor(.white.opacity(0.6))
            .multilineTextAlignment(.center)
            .lineSpacing(4)
        }

        Spacer()

        // Create ticket button at bottom
        Button(action: {
          navigationState = .createTicket
        }) {
          Text("create_ticket".localizedDynamic)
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
        .padding(.horizontal, 20)
        .padding(.bottom, 40)
      } else {
        // Tickets List
        ScrollView {
          LazyVStack(spacing: 12) {
            ForEach(tickets, id: \.id) { ticket in
              Button(action: {
                navigationState = .ticketDetail(ticket)
              }) {
                TicketRowView(ticket: ticket, refreshTrigger: refreshTrigger)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, 20)
        }

        Spacer()

        // Create Ticket Button
        SettingsSimpleButton(title: "create_ticket".localizedDynamic) {
          navigationState = .createTicket
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
      }

      if isLoading && tickets.isEmpty {
        // уже показан выше
      } else if isLoading {
        // Обновление поверх существующего списка — ничего не показываем (список уже виден)
      }
    }
  }

  private func loadTickets(force: Bool = false) {
    // Если уже загружаем, не запускаем новый запрос
    guard !isLoading else {
      #if DEBUG
        print("SupportTicketsListView: Already loading, skipping")
      #endif
      return
    }

    // Защита от повторных запросов - если последний запрос был менее 2 секунд назад, пропускаем
    // НО: разрешаем первую загрузку (когда tickets пустой) и принудительные обновления (force=true)
    if !force, !tickets.isEmpty, let lastLoad = lastLoadTime, Date().timeIntervalSince(lastLoad) < 2
    {
      #if DEBUG
        print(
          "SupportTicketsListView: Skipping load - last load was \(Date().timeIntervalSince(lastLoad)) seconds ago"
        )
      #endif
      return
    }

    isLoading = true
    lastLoadTime = Date()

    #if DEBUG
      print("SupportTicketsListView: Starting to load tickets")
    #endif

    // Таймаут - просто сбрасываем isLoading через 10 секунд
    DispatchQueue.main.asyncAfter(deadline: .now() + 10) {
      if self.isLoading {
        #if DEBUG
          print("SupportTicketsListView: Load timeout reached, resetting isLoading")
        #endif
        self.isLoading = false
      }
    }

    SupportTicketService.shared.getTickets { result in
      DispatchQueue.main.async {
        isLoading = false
        switch result {
        case .success(let loadedTickets):
          tickets = loadedTickets
          unreadManager.updateUnreadCount(from: loadedTickets)
          #if DEBUG
            print("SupportTicketsListView: Successfully loaded \(loadedTickets.count) tickets")
          #endif
        case .failure(let error):
          // При ошибке НЕ очищаем тикеты - оставляем кешированные
          #if DEBUG
            print("SupportTicketsListView: Failed to load tickets: \(error)")
          #endif
        }
      }
    }
  }

  private func setupNotificationObserver() {
    notificationToken = NotificationCenter.default.addObserver(
      forName: NSNotification.Name("RefreshTickets"),
      object: nil,
      queue: .main
    ) { [self] _ in
      // RefreshTickets приходит каждые 3 секунды - обновляем список не чаще раза в 15 секунд
      if let lastLoad = self.lastLoadTime, Date().timeIntervalSince(lastLoad) < 15 {
        return
      }
      self.loadTickets()
    }
  }

  private func removeNotificationObserver() {
    if let token = notificationToken {
      NotificationCenter.default.removeObserver(token)
      notificationToken = nil
    }
  }
}

#Preview("Support Tickets List") {
  SupportTicketsListView()
    .frame(width: 393, height: 852)
}
