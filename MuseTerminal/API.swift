import Foundation
import Security

enum APIError: LocalizedError {
    case notConfigured, http(Int, String), bad(String)
    var errorDescription: String? {
        switch self {
        case .notConfigured: return "尚未配置服务器地址"
        case .http(let c, let m): return m.isEmpty ? "请求失败(\(c))" : m
        case .bad(let m): return m
        }
    }
}

enum Keychain {
    static func set(_ key: String, _ value: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecAttrService as String: "com.museterminal.app"]
        SecItemDelete(q as CFDictionary)
        var a = q; a[kSecValueData as String] = Data(value.utf8)
        a[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(a as CFDictionary, nil)
    }
    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: key,
                                kSecAttrService as String: "com.museterminal.app",
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
}

/// 与「Muse 管理终端」后端通信。所有账号操作都带账号 ID 路径,服务端再做一次归属校验。
final class API {
    var baseURL: URL?
    private let session: URLSession
    private let decoder: JSONDecoder = { let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase; return d }()

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieStorage = HTTPCookieStorage()
        cfg.httpCookieAcceptPolicy = .always
        cfg.timeoutIntervalForRequest = 60
        session = URLSession(configuration: cfg)
    }

    func login(password: String) async throws {
        guard let base = baseURL else { throw APIError.notConfigured }
        var req = URLRequest(url: base.appendingPathComponent("login"))
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let enc = password.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        req.httpBody = Data("pw=\(enc)".utf8)
        _ = try await session.data(for: req)
        let _: AccountsReply = try await get("/api/accounts", retry: false)
    }

    func get<T: Decodable>(_ path: String, retry: Bool = true) async throws -> T {
        try await call("GET", path, nil, retry)
    }

    func post<T: Decodable>(_ path: String, _ body: [String: Any] = [:]) async throws -> T {
        try await call("POST", path, body, true)
    }

    private func call<T: Decodable>(_ method: String, _ path: String, _ body: [String: Any]?, _ retry: Bool) async throws -> T {
        guard let base = baseURL else { throw APIError.notConfigured }
        guard let url = URL(string: path, relativeTo: base) else { throw APIError.bad("地址错误") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("1", forHTTPHeaderField: "X-Console")
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 403, retry, let pw = Keychain.get("console_password") {
            try await login(password: pw)
            return try await call(method, path, body, false)
        }
        if code != 200 {
            let msg = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["error"] as? String ?? ""
            throw APIError.http(code, msg)
        }
        do { return try decoder.decode(T.self, from: data) }
        catch { throw APIError.bad("数据解析失败: \(error.localizedDescription)") }
    }
}
