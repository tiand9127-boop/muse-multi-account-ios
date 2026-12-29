import SwiftUI

@main
struct MuseApp: App {
    @StateObject private var store = Store()
    @StateObject private var sign = SignManager()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(sign)
                .preferredColorScheme(.dark)
                .task {
                    if !store.needsSetup, let pw = Keychain.get("console_password") {
                        _ = await store.connect(url: store.serverURL, password: pw)
                    }
                }
                .onChange(of: phase) { p in
                    if p == .active { if store.connected { store.startLoop() } } else { store.stopLoop() }
                }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var sign: SignManager
    var body: some View {
        if store.needsSetup {
            SetupView()
        } else {
            TabView {
                HomeView().tabItem { Label("首页", systemImage: "square.grid.2x2.fill") }
                AccountsView().tabItem { Label("账号管理", systemImage: "person.2.fill") }
                QuotaView().tabItem { Label("额度统计", systemImage: "chart.bar.fill") }
                TasksView().tabItem { Label("任务记录", systemImage: "list.bullet.rectangle") }
                SettingsView().tabItem { Label("设置", systemImage: "gearshape.fill") }
            }
            .overlay(alignment: .top) {
                if sign.daysLeft < 2 {
                    Text(sign.remaining > 0 ? "签名将在 \(Int(sign.remaining / 3600)) 小时后过期,请在 AltStore/SideStore 中刷新" : "签名已过期,请立即刷新")
                        .font(.footnote.bold()).padding(8).frame(maxWidth: .infinity).background(Color.orange).foregroundColor(.black)
                }
            }
        }
    }
}
