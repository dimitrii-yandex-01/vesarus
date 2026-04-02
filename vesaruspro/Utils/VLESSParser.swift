import Foundation

/// Парсер VLESS URL в конфигурацию
struct VLESSParser {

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
    let path: String?  // для ws
    let host: String?  // для ws/h2
    let serviceName: String?  // для grpc
    let name: String
  }

  /// Парсинг VLESS URL
  /// Формат: vless://uuid@server:port?security=tls&sni=example.com#name
  static func parseVLESSURL(_ vlessURL: String) -> VLESSConfig? {
    guard vlessURL.hasPrefix("vless://") else { return nil }

    // Убираем префикс vless://
    let urlString = String(vlessURL.dropFirst(8))

    // Разделяем на части по '#' для имени
    let parts = urlString.components(separatedBy: "#")
    let mainPart = parts[0]
    let name =
      parts.count > 1 ? String(parts[1].removingPercentEncoding ?? parts[1]) : "VLESS Server"

    // Разделяем основную часть на credentials и параметры
    let queryParts = mainPart.components(separatedBy: "?")
    guard queryParts.count >= 2 else { return nil }

    let credentials = queryParts[0]
    let queryString = queryParts[1]

    // Парсим credentials: uuid@server:port
    let credentialsParts = credentials.components(separatedBy: "@")
    guard credentialsParts.count == 2 else { return nil }

    let uuid = credentialsParts[0]
    let serverAndPort = credentialsParts[1]

    let serverParts = serverAndPort.components(separatedBy: ":")
    guard serverParts.count == 2,
      let port = Int(serverParts[1])
    else { return nil }

    let serverAddress = serverParts[0]

    // Парсим параметры запроса
    var params: [String: String] = [:]
    for param in queryString.components(separatedBy: "&") {
      let keyValue = param.components(separatedBy: "=")
      if keyValue.count == 2 {
        params[keyValue[0]] = keyValue[1].removingPercentEncoding ?? keyValue[1]
      }
    }

    return VLESSConfig(
      uuid: uuid,
      serverAddress: serverAddress,
      port: port,
      security: params["security"] ?? "none",
      type: params["type"] ?? "tcp",
      sni: params["sni"],
      fp: params["fp"],
      pbk: params["pbk"],
      sid: params["sid"],
      flow: params["flow"],
      path: params["path"],
      host: params["host"],
      serviceName: params["serviceName"],
      name: name
    )
  }

  /// Генерация JSON конфигурации Xray из VLESS URL
  static func generateXrayJSON(from vlessConfig: VLESSConfig) -> String? {
    var outbound: [String: Any] = [
      "protocol": "vless",
      "settings": [
        "vnext": [
          [
            "address": vlessConfig.serverAddress,
            "port": vlessConfig.port,
            "users": [
              [
                "id": vlessConfig.uuid,
                "encryption": "none",
                "flow": vlessConfig.flow ?? "",
              ]
            ],
          ]
        ]
      ],
      "streamSettings": generateStreamSettings(from: vlessConfig),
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
        ]
      ],
      "outbounds": [outbound],
      "routing": [
        "rules": []
      ],
    ]

    guard
      let jsonData = try? JSONSerialization.data(
        withJSONObject: xrayConfig, options: .prettyPrinted),
      let jsonString = String(data: jsonData, encoding: .utf8)
    else {
      return nil
    }

    return jsonString
  }

  private static func generateStreamSettings(from config: VLESSConfig) -> [String: Any] {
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
      tlsSettings["allowInsecure"] = false

      streamSettings["tlsSettings"] = tlsSettings
    }

    // Настройки транспорта
    switch config.type {
    case "tcp":
      streamSettings["tcpSettings"] = [:]

    case "ws":
      var wsSettings: [String: Any] = [
        "path": config.path ?? "/"
      ]
      if let host = config.host {
        wsSettings["headers"] = ["Host": host]
      }
      streamSettings["wsSettings"] = wsSettings

    case "grpc":
      streamSettings["grpcSettings"] = [
        "serviceName": config.serviceName ?? ""
      ]

    case "h2", "http":
      var h2Settings: [String: Any] = [
        "path": config.path ?? "/"
      ]
      if let host = config.host {
        h2Settings["host"] = [host]
      }
      streamSettings["httpSettings"] = h2Settings

    default:
      break
    }

    return streamSettings
  }
}
