import Foundation
import SwiftUI

struct Win: Codable, Identifiable, Hashable {
    var id: String { name }
    let name: String
    let used: Double?
    let limit: Double?
    let remaining: Double?
    let pct: Double?
    let reset: String?
    let derived: [String]

    enum CodingKeys: String, CodingKey { case name, used, limit, remaining, pct, reset, derived }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        used = try? c.decodeIfPresent(Double.self, forKey: .used)
        limit = try? c.decodeIfPresent(Double.self, forKey: .limit)
        remaining = try? c.decodeIfPresent(Double.self, forKey: .remaining)
        pct = try? c.decodeIfPresent(Double.self, forKey: .pct)
        if let s = try? c.decodeIfPresent(String.self, forKey: .reset) { reset = s }
        else if let n = try? c.decodeIfPresent(Double.self, forKey: .reset) { reset = String(n) }
        else { reset = nil }
        derived = (try? c.decodeIfPresent([String].self, forKey: .derived)) ?? []
    }
}

struct Today: Codable, Hashable { let value: Double; let unit: String }

struct AccountCard: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let note: String?
    let status: String
    let statusLabel: String
    let statusMsg: String?
    let auth: String
    let keyMasked: String?
    let windows: [Win]
    let quotaOk: Bool
    let quotaError: String?
    let quotaTime: Double?
    let quotaOkTime: Double?
    let today: [String: Today]
    let tasks: Int
    let running: Int
    let alert: String?
    let lastLogin: Double?
}

struct MTask: Codable, Identifiable, Hashable {
    let id: String
    let accountId: String
    let prompt: String?
    let status: String
    let created: Double?
    let error: String?
    let tokens: [String: Double]?
    let quotaDelta: [String: [String: Double]]?
    let exclusive: Int?
    let exitCode: Int?
    let result: String?
    let log: String?
}

struct AuditItem: Codable, Identifiable, Hashable {
    var id: String { "\(ts)-\(action)-\(detail ?? "")" }
    let ts: Double
    let actor: String?
    let action: String
    let detail: String?
    let accountId: String?
    let name: String?
}

struct LoginState: Codable { let state: String; let url: String?; let code: String?; let tail: String? }

struct Empty: Codable {}
struct IDReply: Codable { let id: String }
struct AccountsReply: Codable { let accounts: [AccountCard] }
struct TasksReply: Codable { let tasks: [MTask] }
struct AuditReply: Codable { let audit: [AuditItem] }
struct RefreshReply: Codable { let ok: Bool; let error: String? }
struct SnapItem: Codable, Identifiable { var id: Double { ts }; let ts: Double; let ok: Int; let error: String?; let windows: [Win]; let raw: String? }
struct SnapReply: Codable { let snapshots: [SnapItem] }

func accountColor(_ id: String) -> Color {
    var h = 0
    for u in id.unicodeScalars { h = (h * 31 + Int(u.value)) % 360 }
    return Color(hue: Double(h) / 360.0, saturation: 0.65, brightness: 0.95)
}

func statusColor(_ s: String) -> Color {
    switch s {
    case "online": return .green
    case "quota": return .red
    case "expired": return .orange
    case "error": return .red
    default: return .gray
    }
}

func fmt(_ v: Double?) -> String {
    guard let v = v else { return "—" }
    if abs(v) >= 1000 { return String(Int(v.rounded())) }
    return v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v)
}

func timeText(_ t: Double?) -> String {
    guard let t = t else { return "—" }
    let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "MM-dd HH:mm:ss"
    return f.string(from: Date(timeIntervalSince1970: t))
}

func taskStatusText(_ s: String) -> String {
    ["running": "运行中", "paused": "已暂停", "done": "已完成", "failed": "失败", "cancelled": "已取消"][s] ?? s
}
