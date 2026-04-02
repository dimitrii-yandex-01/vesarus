import Combine
import Foundation

/// Service that manages subscription sharing state (invitation codes, linked devices).
final class InvitationService: ObservableObject {

  // MARK: - Published state

  @Published var devices: [SubscriptionDevice] = []
  @Published var isLoadingDevices: Bool = false

  @Published var invitationCode: String = ""
  @Published var isGeneratingCode: Bool = false

  @Published var isAcceptingInvitation: Bool = false
  @Published var isLeavingSubscription: Bool = false
  @Published var isUnbindingDevice: Bool = false

  @Published var errorMessage: String? = nil

  // MARK: - Init

  init() {}

  // MARK: - Load Devices

  func loadDevices() {
    guard let token = UserDefaults.standard.string(forKey: "vpn_api_token") else {
      authenticateThenLoad()
      return
    }
    fetchDevices(token: token)
  }

  private func authenticateThenLoad() {
    APIClient.shared.authenticateDevice { [weak self] result in
      switch result {
      case .success(let token):
        self?.fetchDevices(token: token)
      case .failure(let error):
        DispatchQueue.main.async {
          self?.errorMessage = error.localizedDescription
        }
      }
    }
  }

  private func fetchDevices(token: String) {
    DispatchQueue.main.async { self.isLoadingDevices = true }
    APIClient.shared.getSubscriptionDevices(token: token) { [weak self] result in
      DispatchQueue.main.async {
        self?.isLoadingDevices = false
        switch result {
        case .success(let list):
          self?.devices = list
        case .failure(let error):
          self?.errorMessage = error.localizedDescription
        }
      }
    }
  }

  // MARK: - Generate Invitation Code

  func generateInvitationCode(completion: @escaping (Result<String, Error>) -> Void) {
    // Always set loading state FIRST so the sheet shows spinner immediately
    DispatchQueue.main.async {
      self.isGeneratingCode = true
      self.invitationCode = ""
    }

    guard let token = UserDefaults.standard.string(forKey: "vpn_api_token") else {
      // No token — authenticate first, then generate
      APIClient.shared.authenticateDevice { [weak self] authResult in
        switch authResult {
        case .success(let newToken):
          self?.callGenerateAPI(token: newToken, completion: completion)
        case .failure(let error):
          DispatchQueue.main.async {
            self?.isGeneratingCode = false
            self?.errorMessage = error.localizedDescription
            completion(.failure(error))
          }
        }
      }
      return
    }
    callGenerateAPI(token: token, completion: completion)
  }

  private func callGenerateAPI(token: String, completion: @escaping (Result<String, Error>) -> Void)
  {
    APIClient.shared.generateInvitationCode(token: token) { [weak self] result in
      DispatchQueue.main.async {
        self?.isGeneratingCode = false
        switch result {
        case .success(let response):
          self?.invitationCode = response.code
          print("[InvitationService] Got invitation code: \(response.code)")
          completion(.success(response.code))
        case .failure(let error):
          print("[InvitationService] Failed to generate code: \(error)")
          self?.errorMessage = error.localizedDescription
          completion(.failure(error))
        }
      }
    }
  }

  // MARK: - Accept Invitation

  func acceptInvitation(code: String, completion: @escaping (Result<Void, Error>) -> Void) {
    guard let token = UserDefaults.standard.string(forKey: "vpn_api_token") else {
      completion(.failure(APIClient.APIError.custom("Not authenticated")))
      return
    }
    isAcceptingInvitation = true
    APIClient.shared.acceptInvitation(token: token, code: code) { [weak self] result in
      DispatchQueue.main.async {
        self?.isAcceptingInvitation = false
        switch result {
        case .success:
          self?.loadDevices()
          completion(.success(()))
        case .failure(let error):
          self?.errorMessage = error.localizedDescription
          completion(.failure(error))
        }
      }
    }
  }

  // MARK: - Leave Subscription

  func leaveInvitation(completion: @escaping (Result<Void, Error>) -> Void) {
    guard let token = UserDefaults.standard.string(forKey: "vpn_api_token") else {
      print("[InvitationService.leave] No token — aborting")
      completion(.failure(APIClient.APIError.custom("Not authenticated")))
      return
    }
    print("[InvitationService.leave] Leaving subscription...")
    print("[InvitationService.leave] my deviceId = \(APIClient.getDeviceID())")
    print("[InvitationService.leave] token prefix = \(token.prefix(20))")
    isLeavingSubscription = true
    APIClient.shared.leaveInvitation(token: token) { [weak self] result in
      DispatchQueue.main.async {
        self?.isLeavingSubscription = false
        switch result {
        case .success:
          print("[InvitationService.leave] SUCCESS → reloading devices")
          self?.loadDevices()
          completion(.success(()))
        case .failure(let error):
          print("[InvitationService.leave] FAILED: \(error)")
          self?.errorMessage = error.localizedDescription
          completion(.failure(error))
        }
      }
    }
  }

  // MARK: - Unbind Device

  func unbindDevice(targetDeviceId: String, completion: @escaping (Result<Void, Error>) -> Void) {
    guard let token = UserDefaults.standard.string(forKey: "vpn_api_token") else {
      print("[InvitationService.unbind] No token — aborting")
      completion(.failure(APIClient.APIError.custom("Not authenticated")))
      return
    }
    print("[InvitationService.unbind] ")
    print("[InvitationService.unbind] Unbinding device...")
    print("[InvitationService.unbind] target record id = \(targetDeviceId)")
    print("[InvitationService.unbind] my deviceId = \(APIClient.getDeviceID())")
    print("[InvitationService.unbind] token prefix = \(token.prefix(20))")
    isUnbindingDevice = true
    APIClient.shared.unbindDevice(token: token, targetDeviceId: targetDeviceId) {
      [weak self] result in
      DispatchQueue.main.async {
        self?.isUnbindingDevice = false
        switch result {
        case .success:
          print("[InvitationService.unbind] SUCCESS for id=\(targetDeviceId) → reloading devices")
          self?.loadDevices()
          completion(.success(()))
        case .failure(let error):
          print("[InvitationService.unbind] FAILED for id=\(targetDeviceId): \(error)")
          self?.errorMessage = error.localizedDescription
          completion(.failure(error))
        }
      }
    }
  }
}
