import SwiftUI

// MARK: - 通用组件
struct QuotaBar: View {
    let pct: Double?
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule().fill((pct ?? 0) >= 100 ? Color.red : (pct ?? 0) >= 85 ? Color.orange : Color.green)
                    .frame(width: g.size.width * CGFloat(min(100, max(0, pct ?? 0)) / 100))
            }
        }.frame(height: 8)
    }
}

struct StatusBadge: View {
    let text: String; let status: String
    var body: some View {
        Text(text).font(.caption.bold()).padding(.horizontal, 9).padding(.vertical, 3)
            .foregroundColor(statusColor(status)).overlay(Capsule().stroke(statusColor(status), lineWidth: 1))
    }
}

struct WindowView: View {
    let w: Win
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text(w.name).bold(); Spacer()
                Text(w.pct == nil ? "官方未提供比例" : String(format: "%.1f%%", w.pct!)).font(.caption).foregroundColor(.secondary) }
            QuotaBar(pct: w.pct)
            HStack {
                stat("总额度", fmt(w.limit)); stat("剩余", fmt(w.remaining)); stat("已用", fmt(w.used))
            }
            if let r = w.reset { Text("重置: \(r)").font(.caption2).foregroundColor(.secondary) }
            if !w.derived.isEmpty { Text("标注项由官方其它字段换算").font(.caption2).foregroundColor(.secondary) }
        }
    }
    func stat(_ t: String, _ v: String) -> some View {
        VStack(alignment: .leading) { Text(t).font(.caption2).foregroundColor(.secondary); Text(v).font(.subheadline.bold()) }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

func todayText(_ a: AccountCard) -> String {
    if a.today.isEmpty { return "今日消耗: 暂无数据" }
    return "今日消耗: " + a.today.sorted { $0.key < $1.key }.map { "\($0.key) \(fmt($0.value.value))\($0.value.unit == "%" ? "%" : "")" }.joined(separator: " · ")
}

struct AccountBanner: View {
    let a: AccountCard
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(accountColor(a.id)).frame(width: 14, height: 14)
            VStack(alignment: .leading) { Text(a.name).font(.headline); Text("ID #\(a.id.prefix(6))").font(.caption2).foregroundColor(.secondary) }
            Spacer(); StatusBadge(text: a.statusLabel, status: a.status)
        }.padding(12).background(RoundedRectangle(cornerRadius: 14).stroke(accountColor(a.id), lineWidth: 2))
    }
}

struct AccountCardView: View {
    let a: AccountCard
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().fill(accountColor(a.id)).frame(width: 10, height: 10)
                Text(a.name).font(.headline); Text("#\(a.id.prefix(4))").font(.caption2).foregroundColor(.secondary)
                Spacer(); StatusBadge(text: a.statusLabel, status: a.status)
            }
            if let n = a.note, !n.isEmpty { Text(n).font(.caption).foregroundColor(.secondary) }
            if let al = a.alert { Text("⚠ \(al)").font(.caption).foregroundColor(.red) }
            if !a.quotaOk {
                Text("额度获取失败: \(a.quotaError ?? "尚未读取")").font(.caption).foregroundColor(.orange)
            }
            ForEach(a.windows) { WindowView(w: $0) }
            Text(todayText(a)).font(.caption)
            HStack { Text("任务 \(a.tasks)(运行中 \(a.running))"); Spacer(); Text("刷新 \(timeText(a.quotaTime))") }
                .font(.caption2).foregroundColor(.secondary)
        }
        .padding(14).background(RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.11)))
        .overlay(alignment: .leading) { Capsule().fill(accountColor(a.id)).frame(width: 4).padding(.vertical, 12) }
    }
}

// MARK: - 首页
struct HomeView: View {
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if !store.connected {
                        Text(store.fromCache ? "未连接服务器,显示的是上次缓存的数据" : "未连接服务器: \(store.lastError ?? "")")
                            .font(.footnote).padding(8).frame(maxWidth: .infinity).background(Color.orange.opacity(0.25)).cornerRadius(8)
                    }
                    if store.accounts.isEmpty { Text("还没有账号,请到「账号管理」添加").foregroundColor(.secondary).padding(.top, 40) }
                    ForEach(store.accounts) { a in
                        NavigationLink(value: a.id) { AccountCardView(a: a) }.buttonStyle(.plain)
                    }
                }.padding()
            }
            .refreshable { await store.refresh() }
            .navigationTitle("Muse 多账号终端")
            .navigationDestination(for: String.self) { id in AccountDetailView(accountID: id) }
        }
    }
}

struct AccountDetailView: View {
    @EnvironmentObject var store: Store
    let accountID: String   // 工作空间绑定的账号:整个页面不可变
    @State private var msg: String?
    var body: some View {
        ScrollView {
            if let a = store.account(accountID) {
                VStack(alignment: .leading, spacing: 14) {
                    AccountBanner(a: a)
                    Text("此页面所有操作仅作用于「\(a.name)」").font(.caption).foregroundColor(.secondary)
                    if let al = a.alert {
                        VStack(alignment: .leading) { Text("⚠ \(al)").foregroundColor(.red)
                            Button("我已重新登录并确认身份") { Task { try? await store.clearAlert(accountID) } } }
                    }
                    ForEach(a.windows) { WindowView(w: $0).padding().background(Color(white: 0.11)).cornerRadius(12) }
                    if !a.quotaOk { Text("额度获取失败: \(a.quotaError ?? "")").foregroundColor(.orange).font(.footnote) }
                    Text(todayText(a)).font(.footnote)
                    HStack {
                        Button("刷新额度") { Task { do { let r = try await store.refreshQuota(accountID); msg = r.ok ? "已刷新" : "获取失败: \(r.error ?? "")" } catch { msg = error.localizedDescription } } }
                            .buttonStyle(.borderedProminent)
                        NavigationLink("该账号任务") { AccountTasksView(accountID: accountID) }.buttonStyle(.bordered)
                    }
                    if let m = msg { Text(m).font(.footnote).foregroundColor(.secondary) }
                }.padding()
            } else { Text("账号不存在").padding() }
        }.navigationTitle(store.account(accountID)?.name ?? "账号")
    }
}

// MARK: - 账号管理
struct AccountsView: View {
    @EnvironmentObject var store: Store
    @State private var showAdd = false
    @State private var sheet: AccountSheet?
    @State private var err: String?
    var body: some View {
        NavigationStack {
            List {
                ForEach(store.accounts) { a in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Circle().fill(accountColor(a.id)).frame(width: 10, height: 10); Text(a.name).font(.headline)
                            Spacer(); StatusBadge(text: a.statusLabel, status: a.status) }
                        Text("\(a.auth == "account" ? "Meta 账号登录" : a.auth == "api_key" ? "API Key " + (a.keyMasked ?? "") : "未登录") · \(a.note ?? "")")
                            .font(.caption).foregroundColor(.secondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                chip("登录") { sheet = AccountSheet(kind: .login, id: a.id) }
                                chip("导入凭据") { sheet = AccountSheet(kind: .importAuth, id: a.id) }
                                chip("API Key") { sheet = AccountSheet(kind: .key, id: a.id) }
                                chip("重命名") { sheet = AccountSheet(kind: .rename, id: a.id) }
                                chip("退出") { sheet = AccountSheet(kind: .logout, id: a.id) }
                                chip("删除", red: true) { sheet = AccountSheet(kind: .delete, id: a.id) }
                            }
                        }
                    }.padding(.vertical, 4)
                }
            }
            .navigationTitle("账号管理")
            .toolbar { Button { showAdd = true } label: { Image(systemName: "plus") } }
            .sheet(isPresented: $showAdd) { AddAccountSheet() }
            .sheet(item: $sheet) { s in AccountSheetView(sheet: s) }
        }
    }
    func chip(_ t: String, red: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button(t, action: f).font(.footnote).padding(.horizontal, 12).padding(.vertical, 6)
            .background(red ? Color.red.opacity(0.8) : Color(white: 0.22)).foregroundColor(.white).clipShape(Capsule())
    }
}

struct AccountSheet: Identifiable {
    enum Kind { case login, importAuth, key, rename, logout, delete }
    let kind: Kind; let id: String
}

struct AddAccountSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var name = ""; @State private var note = ""; @State private var err: String?
    var body: some View {
        NavigationStack {
            Form {
                TextField("账号名称", text: $name); TextField("备注(可选)", text: $note)
                if let e = err { Text(e).foregroundColor(.red) }
            }.navigationTitle("添加账号")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("创建") { Task {
                    do { _ = try await store.addAccount(name: name, note: note); dismiss() } catch { err = error.localizedDescription } } } }
            }
        }
    }
}

struct AccountSheetView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let sheet: AccountSheet
    @State private var text = ""; @State private var text2 = ""; @State private var err: String?
    @State private var login: LoginState?
    @State private var polling: Task<Void, Never>?

    var card: AccountCard? { store.account(sheet.id) }

    var body: some View {
        NavigationStack {
            Form {
                if let a = card { Section { HStack { Circle().fill(accountColor(a.id)).frame(width: 12, height: 12); Text("账号:\(a.name)  #\(a.id.prefix(6))") } } }
                switch sheet.kind {
                case .login: loginBody
                case .importAuth:
                    Section("粘贴 auth.json 内容") {
                        TextEditor(text: $text).frame(minHeight: 160).font(.system(.footnote, design: .monospaced))
                        Text("在能正常登录 Muse 的设备上执行 muse login 后,取 ~/.config/muse/auth.json 的内容。仅保存到该账号的私有目录,并立即用官方接口校验。").font(.caption).foregroundColor(.secondary)
                    }
                    action("导入并校验") { try await store.importAuth(sheet.id, json: text); dismiss() }
                case .key:
                    Section("API Key(加密保存,不再显示)") { SecureField("粘贴 API Key", text: $text) }
                    Text("注意:API Key 是按量计费,没有订阅额度,额度会显示获取失败。").font(.caption).foregroundColor(.secondary)
                    action("保存") { try await store.setKey(sheet.id, key: text); dismiss() }
                case .rename:
                    Section { TextField("账号名称", text: $text); TextField("备注", text: $text2) }
                        .onAppear { text = card?.name ?? ""; text2 = card?.note ?? "" }
                    action("保存") { try await store.update(sheet.id, name: text, note: text2); dismiss() }
                case .logout:
                    Section("退出登录会清除该账号的登录凭据并终止其任务,其他账号不受影响。请输入账号名确认:") { TextField(card?.name ?? "", text: $text) }
                    action("确认退出", red: true) { try await store.logout(sheet.id, confirmName: text); dismiss() }
                case .delete:
                    Section("删除后无法恢复。请输入账号名确认:") { TextField(card?.name ?? "", text: $text) }
                    action("确认删除", red: true) { try await store.delete(sheet.id, confirmName: text); dismiss() }
                }
                if let e = err { Section { Text(e).foregroundColor(.red) } }
            }
            .navigationTitle("账号操作")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { polling?.cancel(); if sheet.kind == .login { Task { await store.loginCancel(sheet.id) } }; dismiss() } } }
        }
    }

    func action(_ title: String, red: Bool = false, _ f: @escaping () async throws -> Void) -> some View {
        Button(title) { Task { do { err = nil; try await f() } catch { err = error.localizedDescription } } }
            .foregroundColor(red ? .red : .accentColor)
    }

    @ViewBuilder var loginBody: some View {
        Section("Meta 账号登录(官方设备码)") {
            if let l = login, l.state == "waiting" {
                Text("1. 点下面的按钮打开官方授权页,用要绑定的 Meta 账号登录并批准。")
                if let u = l.url, let url = URL(string: u) { Link("打开授权页面", destination: url) }
                Text("2. 核对验证码一致:").font(.footnote)
                Text(l.code ?? "……").font(.system(size: 30, weight: .bold, design: .monospaced)).frame(maxWidth: .infinity)
                Text("等待你在官方页面批准…").foregroundColor(.secondary)
                Text("若授权页提示“您所在的地区不可用”,说明 Meta 对该地区限制了访问,本应用无法也不会绕过。可改用「导入凭据」(在可用地区的设备上完成登录后导入 auth.json)。")
                    .font(.caption).foregroundColor(.orange)
            } else if let l = login, l.state == "done" { Text("登录成功 ✅").onAppear { dismiss() } }
            else if let l = login { Text("登录\(l.state == "cancelled" ? "已取消" : "失败")").foregroundColor(.red); Text(l.tail ?? "").font(.caption) }
            else { Text("正在启动官方登录流程…") }
        }
        .onAppear {
            polling = Task {
                do {
                    login = try await store.loginStart(sheet.id)
                    while !Task.isCancelled, login?.state == "waiting" {
                        try await Task.sleep(nanoseconds: 1_500_000_000)
                        login = try await store.loginStatus(sheet.id)
                    }
                    await store.refresh()
                } catch { err = error.localizedDescription }
            }
        }
    }
}

// MARK: - 额度统计
struct QuotaView: View {
    @EnvironmentObject var store: Store
    @State private var msg: String?
    var body: some View {
        NavigationStack {
            List {
                Section { Text("每个账号的额度独立统计、独立读取,不合并、不共享。数据来源:官方 muse usage。").font(.caption).foregroundColor(.secondary) }
                ForEach(store.accounts) { a in
                    Section {
                        HStack { Circle().fill(accountColor(a.id)).frame(width: 10, height: 10); Text(a.name).bold(); Spacer(); StatusBadge(text: a.statusLabel, status: a.status) }
                        if !a.quotaOk { Text("获取失败: \(a.quotaError ?? "尚未读取")").font(.caption).foregroundColor(.orange) }
                        ForEach(a.windows) { WindowView(w: $0) }
                        Text(todayText(a)).font(.footnote)
                        Text("最后刷新: \(timeText(a.quotaTime))" + (a.quotaOk ? "" : "(最后成功: \(timeText(a.quotaOkTime)))")).font(.caption2).foregroundColor(.secondary)
                        Button("刷新此账号额度") { Task { do { let r = try await store.refreshQuota(a.id); msg = r.ok ? nil : "「\(a.name)」获取失败: \(r.error ?? "")" } catch { msg = error.localizedDescription } } }
                    }
                }
                if let m = msg { Text(m).foregroundColor(.orange) }
            }
            .navigationTitle("额度统计")
            .refreshable { await store.refresh() }
        }
    }
}

// MARK: - 任务记录
struct TasksView: View {
    @EnvironmentObject var store: Store
    @State private var pick: String = ""
    var body: some View {
        NavigationStack {
            VStack {
                if store.accounts.isEmpty { Text("暂无账号").foregroundColor(.secondary) }
                else {
                    Picker("账号", selection: $pick) { ForEach(store.accounts) { Text($0.name).tag($0.id) } }.pickerStyle(.menu)
                    if store.account(pick) != nil { AccountTasksView(accountID: pick).id(pick) }
                }
            }
            .navigationTitle("任务记录")
            .onAppear { if pick.isEmpty || store.account(pick) == nil { pick = store.focusID ?? store.accounts.first?.id ?? "" } }
            .onChange(of: pick) { store.setFocus($0) }
        }
    }
}

struct AccountTasksView: View {
    @EnvironmentObject var store: Store
    let accountID: String      // 视图实例与账号 ID 绑定,切换账号会重建视图(.id(pick))
    @State private var prompt = ""; @State private var err: String?
    @State private var detail: MTask?
    @State private var poll: Task<Void, Never>?

    var body: some View {
        List {
            if let a = store.account(accountID) {
                Section { AccountBanner(a: a) }
                Section("新建任务(仅绑定到「\(a.name)」)") {
                    TextField("输入任务内容", text: $prompt, axis: .vertical).lineLimit(2...5)
                    Button("运行") { Task {
                        do { err = nil; try await store.createTask(accountID: accountID, prompt: prompt); prompt = "" }
                        catch { err = error.localizedDescription } } }
                    if let e = err { Text(e).foregroundColor(.red).font(.footnote) }
                }
            }
            Section("该账号的任务") {
                ForEach(store.tasks[accountID] ?? []) { t in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack { Text(taskStatusText(t.status)).bold(); Spacer(); Text(timeText(t.created)).font(.caption2).foregroundColor(.secondary) }
                        Text(t.prompt ?? "").lineLimit(2).font(.footnote)
                        if let tk = t.tokens { Text("用量: \(fmt(tk["total_tokens"] ?? ((tk["input_tokens"] ?? 0) + (tk["output_tokens"] ?? 0)))) tokens").font(.caption2) }
                        else { Text("用量: 官方未返回").font(.caption2).foregroundColor(.secondary) }
                        if let q = t.quotaDelta { ForEach(q.keys.sorted(), id: \.self) { k in
                            Text("额度变化 \(k): " + (q[k] ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \(fmt($0.value))" }.joined(separator: " ") + (t.exclusive == 1 ? "" : "(并发,仅供参考)"))
                                .font(.caption2).foregroundColor(.secondary) } }
                        if let e = t.error { Text(e).font(.caption2).foregroundColor(.red).lineLimit(3) }
                        HStack {
                            Button("详情") { Task { detail = try? await store.taskDetail(accountID, t.id) } }
                            if t.status == "running" { Button("暂停") { act(t, "pause") } }
                            if t.status == "paused" { Button("继续") { act(t, "resume") } }
                            if t.status == "running" || t.status == "paused" { Button("取消", role: .destructive) { act(t, "cancel") } }
                        }.buttonStyle(.bordered).font(.caption)
                    }
                }
            }
        }
        .navigationTitle("任务")
        .sheet(item: $detail) { t in
            NavigationStack { ScrollView { VStack(alignment: .leading, spacing: 8) {
                Text("账号 #\(t.accountId.prefix(6)) · \(taskStatusText(t.status)) · 退出码 \(t.exitCode.map(String.init) ?? "—")").font(.caption)
                Text(t.prompt ?? "").font(.footnote)
                if let r = t.result { Text("结果").bold(); Text(r).font(.footnote) }
                Text("输出日志").bold(); Text(t.log ?? "").font(.system(.caption2, design: .monospaced))
            }.padding() }.navigationTitle("任务详情") }
        }
        .onAppear { poll = Task { while !Task.isCancelled { await store.loadTasks(accountID); try? await Task.sleep(nanoseconds: 4_000_000_000) } } }
        .onDisappear { poll?.cancel() }
    }
    func act(_ t: MTask, _ a: String) { Task { do { try await store.taskAction(accountID, t.id, a) } catch { err = error.localizedDescription } } }
}

// MARK: - 设置 / 连接 / 签名
struct SetupView: View {
    @EnvironmentObject var store: Store
    @State private var url = ""; @State private var pw = ""; @State private var busy = false
    var body: some View {
        NavigationStack {
            Form {
                Section("连接 Muse 管理终端服务器") {
                    TextField("服务器地址,如 https://example.com", text: $url).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("控制台密码", text: $pw)
                    Text("本应用是客户端:官方登录与额度读取由服务器上的官方 muse 命令完成。控制台密码只保存在本机钥匙串。").font(.caption).foregroundColor(.secondary)
                }
                if let e = store.lastError { Text(e).foregroundColor(.red) }
                Button(busy ? "连接中…" : "连接") { busy = true; Task { _ = await store.connect(url: url, password: pw); busy = false } }.disabled(url.isEmpty || pw.isEmpty || busy)
            }.navigationTitle("欢迎使用")
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sign: SignManager
    @State private var url = ""; @State private var pw = ""; @State private var msg: String?
    @State private var logs: [AuditItem] = []
    var body: some View {
        NavigationStack {
            Form {
                Section("签名有效期(免费 Apple ID 为 7 天)") {
                    Text(sign.remaining > 0 ? String(format: "剩余约 %.1f 天", sign.daysLeft) : "已过期").bold().foregroundColor(sign.daysLeft < 2 ? .orange : .green)
                    Text("到期时间: \(sign.expires.formatted(date: .abbreviated, time: .shortened))").font(.footnote)
                    Button("我已在 AltStore/SideStore 续签(重置计时)") { sign.markRenewed() }
                    Text("应用会在到期前 48/24/3 小时发出通知。续签方法:连接同一 Wi-Fi,打开 AltStore/SideStore → 我的应用 → 点「刷新」。").font(.caption).foregroundColor(.secondary)
                }
                Section("服务器") {
                    TextField("服务器地址", text: $url).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("控制台密码(不修改请留空)", text: $pw)
                    Button("保存并重新连接") { Task {
                        let p = pw.isEmpty ? (Keychain.get("console_password") ?? "") : pw
                        msg = await store.connect(url: url, password: p) ? "已连接" : (store.lastError ?? "连接失败"); pw = "" } }
                    Text(store.connected ? "状态: 已连接" : "状态: 未连接").font(.footnote)
                    if let m = msg { Text(m).font(.footnote) }
                }
                Section("全部账号操作日志") {
                    Button("加载日志") { Task { logs = (try? await store.audit(nil)) ?? [] } }
                    ForEach(logs.prefix(60)) { l in
                        VStack(alignment: .leading) { Text("\(l.name ?? "") · \(l.action)").font(.footnote.bold())
                            Text("\(timeText(l.ts)) \(l.detail ?? "")").font(.caption2).foregroundColor(.secondary) }
                    }
                }
            }.navigationTitle("设置").onAppear { url = store.serverURL }
        }
    }
}
