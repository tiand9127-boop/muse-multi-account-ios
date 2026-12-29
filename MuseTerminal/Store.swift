import Foundation
import SwiftUI
import UserNotifications

@MainActor
final class Store: ObservableObject {
    @Published var accounts: [AccountCard] = []
    @Published var tasks: [String: [MTask]] = [:]
    @Published var connected = false
    @Published var fromCache = false
    @Published var lastError: String?
    @Published var serverURL: String = UserDefaults.standard.string(forKey: "serverURL") ?? ""
    @Published var focusID: String? = UserDefaults.standard.string(forKey: "focusID")
    private let api = API()
    private var loop: Task<Void, Never>?

    init() {
        if let d = UserDefaults.standard.data(forKey: "cacheAccounts"),
           let a = try? JSONDecoder().decode([AccountCard].self, from: d) { accounts = a; fromCache = true }
        applyURL()
    }

    var needsSetup: Bool { serverURL.isEmpty || Keychain.get("console_password") == nil }

    private func applyURL() {
        var s = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.isEmpty && !s.hasPrefix("http") { s = "https://" + s }
        if !s.hasSuffix("/") && !s.isEmpty { s += "/" }
        api.baseURL = URL(string: s)
    }

    func connect(url: String, password: String) async -> Bool {
        serverURL = url; applyURL()
        UserDefaults.standard.set(url, forKey: "serverURL")
        Keychain.set("console_password", password)
        do { try await api.login(password: password); connected = true; lastError = nil; await refresh(); startLoop(); return true }
        catch { connected = false; lastError = error.localizedDescription; return false }
    }

    func startLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(nanoseconds: 6_000_000_000)
            }
        }
    }

    func stopLoop() { loop?.cancel() }

    func setFocus(_ id: String?) { focusID = id; UserDefaults.standard.set(id, forKey: "focusID") }

    func refresh() async {
        do {
            let r: AccountsReply = try await api.get("/api/accounts")
            accounts = r.accounts; connected = true; fromCache = false; lastError = nil
            if let d = try? JSONEncoder().encode(r.accounts) { UserDefaults.standard.set(d, forKey: "cacheAccounts") }
            if let f = focusID, !accounts.contains(where: { $0.id == f }) { setFocus(nil) }
        } catch { connected = false; lastError = error.localizedDescription }
    }

    func account(_ id: String) -> AccountCard? { accounts.first { $0.id == id } }

    // MARK: 账号
    func addAccount(name: String, note: String) async throws -> String {
        let r: IDReply = try await api.post("/api/accounts", ["name": name, "note": note]); await refresh(); return r.id
    }
    func update(_ id: String, name: String, note: String) async throws {
        let _: Empty = try await api.post("/api/accounts/\(id)/update", ["name": name, "note": note]); await refresh()
    }
    func delete(_ id: String, confirmName: String) async throws {
        let _: Empty = try await api.post("/api/accounts/\(id)/delete", ["confirm_name": confirmName]); tasks[id] = nil; await refresh()
    }
    func logout(_ id: String, confirmName: String) async throws {
        let _: Empty = try await api.post("/api/accounts/\(id)/logout", ["confirm_name": confirmName]); await refresh()
    }
    func loginStart(_ id: String) async throws -> LoginState { try await api.post("/api/accounts/\(id)/login/start") }
    func loginStatus(_ id: String) async throws -> LoginState { try await api.get("/api/accounts/\(id)/login/status") }
    func loginCancel(_ id: String) async { let _: Empty? = try? await api.post("/api/accounts/\(id)/login/cancel") }
    func setKey(_ id: String, key: String) async throws {
        let _: Empty = try await api.post("/api/accounts/\(id)/apikey", ["api_key": key]); await refresh()
    }
    func importAuth(_ id: String, json: String) async throws {
        let _: Empty = try await api.post("/api/accounts/\(id)/import_auth", ["auth_json": json]); await refresh()
    }
    func clearAlert(_ id: String) async throws {
        let _: Empty = try await api.post("/api/accounts/\(id)/clear_alert"); await refresh()
    }
    func refreshQuota(_ id: String) async throws -> RefreshReply {
        let r: RefreshReply = try await api.post("/api/accounts/\(id)/refresh"); await refresh(); return r
    }
    func snapshots(_ id: String) async throws -> [SnapItem] {
        let r: SnapReply = try await api.get("/api/accounts/\(id)/snapshots"); return r.snapshots
    }
    func audit(_ id: String?) async throws -> [AuditItem] {
        let r: AuditReply = try await api.get(id == nil ? "/api/audit" : "/api/accounts/\(id!)/audit"); return r.audit
    }

    // MARK: 任务(账号 ID 全程显式传递,不依赖"当前账号"全局状态)
    func loadTasks(_ id: String) async {
        do {
            let r: TasksReply = try await api.get("/api/accounts/\(id)/tasks")
            // 二次核对:返回的每个任务都必须属于该账号,否则整批丢弃并报警
            guard r.tasks.allSatisfy({ $0.accountId == id }) else {
                lastError = "身份校验失败:收到不属于该账号的任务,已丢弃"; return
            }
            tasks[id] = r.tasks
        } catch { lastError = error.localizedDescription }
    }

    func createTask(accountID id: String, prompt: String) async throws {
        // 执行前二次核对身份:重新向服务端取该账号,确认 ID 一致且无身份告警
        let card: AccountCard = try await api.get("/api/accounts/\(id)")
        guard card.id == id else { throw APIError.bad("身份校验失败:账号不一致,任务已终止") }
        guard card.alert == nil else { throw APIError.bad("账号存在身份异常,任务已禁止") }
        let _: IDReply = try await api.post("/api/accounts/\(id)/tasks",
                                            ["prompt": prompt, "confirm_account_id": id])
        await loadTasks(id); await refresh()
    }
    func taskDetail(_ id: String, _ tid: String) async throws -> MTask {
        let t: MTask = try await api.get("/api/accounts/\(id)/tasks/\(tid)")
        guard t.accountId == id else { throw APIError.bad("身份校验失败:任务不属于该账号") }
        return t
    }
    func taskAction(_ id: String, _ tid: String, _ act: String) async throws {
        let _: Empty = try await api.post("/api/accounts/\(id)/tasks/\(tid)/\(act)"); await loadTasks(id); await refresh()
    }
}

/// 免费 Apple ID 自签的 7 天有效期管理。
@MainActor
final class SignManager: ObservableObject {
    @Published var signDate: Date
    init() {
        if let t = UserDefaults.standard.object(forKey: "signDate") as? Date { signDate = t }
        else { signDate = Date(); UserDefaults.standard.set(signDate, forKey: "signDate") }
        schedule()
    }
    var expires: Date { signDate.addingTimeInterval(7 * 86400) }
    var remaining: TimeInterval { expires.timeIntervalSinceNow }
    var daysLeft: Double { remaining / 86400 }

    func markRenewed() {
        signDate = Date(); UserDefaults.standard.set(signDate, forKey: "signDate"); schedule()
    }

    func schedule() {
        let c = UNUserNotificationCenter.current()
        c.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        c.removePendingNotificationRequests(withIdentifiers: ["sign48", "sign24", "sign3"])
        for (id, hoursBefore, text) in [("sign48", 48.0, "还剩约 2 天"), ("sign24", 24.0, "还剩约 1 天"), ("sign3", 3.0, "还剩约 3 小时")] {
            let fire = expires.addingTimeInterval(-hoursBefore * 3600).timeIntervalSinceNow
            guard fire > 5 else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Muse 多账号终端签名即将过期"
            content.body = "\(text),请打开 AltStore/SideStore 点「刷新」续签,否则应用将无法打开。"
            content.sound = .default
            c.add(UNNotificationRequest(identifier: id, content: content,
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: fire, repeats: false)))
        }
    }
}
