import Combine
import Foundation
import NetworkExtension

/// Manager для работы с VLESS подключениями
class VLESSConnection: ObservableObject {
  static let shared = VLESSConnection()

  @Published var isConnected: Bool = false
  @Published var errorMessage: String?

  private var xrayProcess: Process?
  private var xrayConfigPath: String?

  private init() {}

  /// Подключение к VLESS серверу
  func connect(config: VLESSConfig, completion: @escaping (Bool, String?) -> Void) {
    #if DEBUG
      print("[VLESSConnection] Attempting to connect to VLESS server")
      print("[VLESSConnection] Server: \(config.serverAddress):\(config.port)")
      print("[VLESSConnection] Security: \(config.security)")
    #endif

    // Для VLESS нам нужен Xray-core или V2Ray-core
    // Поскольку iOS не поддерживает запуск внешних процессов в Network Extension,
    // мы используем гибридный подход:
    // 1. Создаем локальный SOCKS5 прокси через встроенный Xray
    // 2. Настраиваем NEProxyProvider для маршрутизации всего трафика через прокси

    do {
      let xrayConfig = try generateXrayConfig(from: config)
      try startXrayCore(with: xrayConfig)

      // Конфигурируем системный прокси
      try configureSystemProxy()

      isConnected = true
      completion(true, nil)

    } catch {
      let errorMsg = "Failed to start VLESS connection: \(error.localizedDescription)"
      #if DEBUG
        print("[VLESSConnection] ERROR: \(errorMsg)")
      #endif
      errorMessage = errorMsg
      completion(false, errorMsg)
    }
  }

  /// Отключение от VLESS сервера
  func disconnect() {
    #if DEBUG
      print("[VLESSConnection] Disconnecting from VLESS server")
    #endif

    stopXrayCore()
    isConnected = false
    errorMessage = nil
  }

  // MARK: - Xray Configuration

  private func generateXrayConfig(from config: VLESSConfig) throws -> [String: Any] {
    // Генерируем JSON конфигурацию для Xray-core
    // Документация: https://xtls.github.io/config/

    var outbound: [String: Any] = [
      "protocol": "vless",
      "settings": [
        "vnext": [
          [
            "address": config.serverAddress,
            "port": config.port,
            "users": [
              [
                "id": config.uuid,
                "encryption": "none",
                "flow": config.flow ?? "",
              ]
            ],
          ]
        ]
      ],
      "streamSettings": generateStreamSettings(from: config),
    ]

    let xrayConfig: [String: Any] = [
      "log": [
        "loglevel": "warning"
      ],
      "inbounds": [
        [
          "tag": "socks-in",
          "protocol": "socks",
          "listen": "127.0.0.1",
          "port": 10808,
          "settings": [
            "auth": "noauth",
            "udp": true,
          ],
        ],
        [
          "tag": "http-in",
          "protocol": "http",
          "listen": "127.0.0.1",
          "port": 10809,
        ],
      ],
      "outbounds": [outbound],
      "routing": [
        "rules": []
      ],
    ]

    return xrayConfig
  }

  private func generateStreamSettings(from config: VLESSConfig) -> [String: Any] {
    var streamSettings: [String: Any] = [
      "network": config.type
    ]

    // Настройки безопасности (TLS/Reality)
    if config.security == "reality" {
      streamSettings["security"] = "reality"
      var realitySettings: [String: Any] = [:]

      if let sni = config.sni {
        realitySettings["serverName"] = sni
      }
      if let pbk = config.pbk {
        realitySettings["publicKey"] = pbk
      }
      if let sid = config.sid {
        realitySettings["shortId"] = sid
      }
      if let fp = config.fp {
        realitySettings["fingerprint"] = fp
      }

      streamSettings["realitySettings"] = realitySettings

    } else if config.security == "tls" {
      streamSettings["security"] = "tls"
      var tlsSettings: [String: Any] = [:]

      if let sni = config.sni {
        tlsSettings["serverName"] = sni
      }
      if let fp = config.fp {
        tlsSettings["fingerprint"] = fp
      }

      streamSettings["tlsSettings"] = tlsSettings
    }

    // Настройки транспорта
    switch config.type {
    case "tcp":
      // TCP без дополнительных настроек
      break

    case "ws":
      streamSettings["wsSettings"] = [
        "path": config.path ?? "/"
      ]

    case "grpc":
      streamSettings["grpcSettings"] = [
        "serviceName": config.serviceName ?? ""
      ]

    default:
      break
    }

    return streamSettings
  }

  // MARK: - Xray Process Management

  private func startXrayCore(with config: [String: Any]) throws {
    // ВАЖНО: iOS Network Extension НЕ ПОДДЕРЖИВАЕТ запуск внешних процессов!
    // Это серьезное ограничение платформы.
    //
    // Решения:
    // 1. Использовать Go Mobile для компиляции Xray в статическую библиотеку
    // 2. Использовать готовую библиотеку типа libXray.framework
    // 3. Использовать V2RayKit (если доступен)
    //
    // Для прототипа мы создаем заглушку, которая показывает правильную архитектуру

    #if DEBUG
      print("[VLESSConnection] NOTICE: Xray-core integration required")
      print("[VLESSConnection] Config generated successfully:")
      if let jsonData = try? JSONSerialization.data(
        withJSONObject: config, options: .prettyPrinted),
        let jsonString = String(data: jsonData, encoding: .utf8)
      {
        print(jsonString)
      }
    #endif

    // TODO: Интегрировать реальный Xray-core
    // Варианты:
    // 1. https://github.com/Qv2ray/libXray - готовая библиотека
    // 2. Скомпилировать Xray через gomobile: gomobile bind -target=ios
    // 3. Использовать V2RayKit или аналог

    throw VLESSError.xrayCoreNotAvailable
  }

  private func stopXrayCore() {
    #if DEBUG
      print("[VLESSConnection] Stopping Xray-core")
    #endif

    xrayProcess?.terminate()
    xrayProcess = nil
  }

  private func configureSystemProxy() throws {
    // После запуска Xray на локальном порту (10808 SOCKS5),
    // нужно настроить Network Extension для маршрутизации трафика

    #if DEBUG
      print("[VLESSConnection] System proxy configuration needed")
      print("[VLESSConnection] SOCKS5: 127.0.0.1:10808")
      print("[VLESSConnection] HTTP: 127.0.0.1:10809")
    #endif

    // TODO: Реализовать через NEProxyProvider или NEAppProxyProvider
  }
}

// MARK: - Supporting Types

/// Конфигурация VLESS сервера
struct VLESSConfig {
  let uuid: String
  let serverAddress: String
  let port: Int
  let security: String  // tls, reality, none
  let type: String  // tcp, ws, grpc, h2, quic
  let sni: String?
  let fp: String?
  let pbk: String?
  let sid: String?
  let flow: String?
  let path: String?
  let serviceName: String?
  let name: String
}

/// Ошибки VLESS подключения
enum VLESSError: LocalizedError {
  case xrayCoreNotAvailable
  case invalidConfiguration
  case connectionFailed(String)
  case proxySetupFailed

  var errorDescription: String? {
    switch self {
    case .xrayCoreNotAvailable:
      return
        "Xray-core library not available. Please integrate libXray or compile Xray with gomobile."
    case .invalidConfiguration:
      return "Invalid VLESS configuration"
    case .connectionFailed(let reason):
      return "Connection failed: \(reason)"
    case .proxySetupFailed:
      return "Failed to setup system proxy"
    }
  }
}

// MARK: - Xray Integration Instructions

/*
 ============================================================================
 ИНСТРУКЦИЯ ПО ИНТЕГРАЦИИ XRAY-CORE
 ============================================================================

 Для полноценной работы VLESS необходимо интегрировать Xray-core.

 ВАРИАНТ 1: Использовать libXray (рекомендуется)
 -----------------------------------------------
 1. Скачать libXray.framework:
 https://github.com/Qv2ray/libXray

 2. Добавить в проект:
 - Xcode -> Targets -> General -> Frameworks, Libraries, and Embedded Content
 - Add libXray.framework

 3. Обновить код:
 import libXray

 // Запуск Xray
 let config = try JSONSerialization.data(withJSONObject: xrayConfig)
 let configString = String(data: config, encoding: .utf8)!
 libXray.start(configString)


 ВАРИАНТ 2: Компиляция через gomobile
 ------------------------------------
 1. Установить gomobile:
 go install golang.org/x/mobile/cmd/gomobile@latest
 gomobile init

 2. Создать Go wrapper для Xray:
 // xray_mobile.go
 package xray

 import "github.com/xtls/xray-core/main"

 func StartXray(config string) error {
 return main.Run(config)
 }

 3. Скомпилировать:
 gomobile bind -target=ios -o XrayCore.framework

 4. Добавить XrayCore.framework в проект


 ВАРИАНТ 3: Использовать V2RayKit
 ---------------------------------
 Если доступен готовый V2RayKit (поддерживает VLESS):

 1. Добавить через SPM или CocoaPods
 2. Использовать API V2RayKit для запуска


 ВАЖНО: Network Extension Ограничения
 ------------------------------------
 iOS Network Extension НЕ ПОЗВОЛЯЕТ:
 - Запускать внешние процессы (Process())
 - Читать файлы вне App Group контейнера
 - Использовать многие системные API

 Решение: Xray должен быть скомпилирован как статическая библиотека (framework)
 и вызываться напрямую через FFI/CGO или Swift bindings.

 ============================================================================
 */
