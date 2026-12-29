# Muse 多账号终端(iOS 客户端)

SwiftUI 原生 iOS 应用(iOS 16+,全中文),是「Muse 管理终端」服务器(../muse-console)的客户端。
官方登录与额度读取由服务器上的官方 `muse` 命令完成;App 负责展示和操作。

## 构建未签名 IPA(需要 macOS,本仓库用 GitHub Actions 的 macOS 机器)
1. 把本目录推到你自己的 GitHub 仓库(含 .github/workflows/build-ipa.yml)。
2. 仓库 Actions → 「构建未签名 IPA」→ Run workflow。
3. 完成后下载 Artifact `MuseTerminal-unsigned-ipa` → 解压得到 `MuseTerminal-unsigned.ipa`。

## 用 AltStore / SideStore 安装(个人 Apple ID,免费 7 天)
1. 电脑安装 AltServer(AltStore)或按 SideStore 官方指引配置;Apple ID 只在你自己的电脑/手机上输入给 Apple,不会给本应用。
2. iPhone 打开 AltStore/SideStore → 「我的应用」左上角「+」→ 选 `MuseTerminal-unsigned.ipa`。
3. 免费账号同时最多 3 个侧载应用;证书 7 天过期。
## 续签
- 与 AltServer 同一 Wi-Fi 时,AltStore 会自动后台刷新;也可手动:AltStore/SideStore → 我的应用 → 刷新。
- App 内「设置」页显示剩余天数,到期前 48/24/3 小时发本地通知;续签后点「我已续签」重置计时。
