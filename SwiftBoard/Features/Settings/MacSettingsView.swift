#if os(macOS)
import SwiftUI
import AppKit
import SwiftBoardKit

/// Native macOS Settings window (`⌘,`) organized into standard Preferences tabs.
struct MacSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage(DeadlineNotificationCenter.enabledKey) private var notificationsEnabled = false

    @State private var notificationBusy = false
    @State private var testNotificationSent = false
    @State private var confirmClearCache = false
    @State private var confirmSignOut = false
    @State private var isSigningOut = false
    @State private var showDownloadsSheet = false

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("通用", systemImage: "gearshape") }

            notificationsTab
                .tabItem { Label("通知", systemImage: "bell") }

            storageTab
                .tabItem { Label("离线与缓存", systemImage: "externaldrive") }

            accountTab
                .tabItem { Label("账户", systemImage: "person.crop.circle") }

            aboutTab
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 540, height: 400)
        .task {
            await model.deadlineNotifications.refreshAuthorization()
        }
        .confirmationDialog("清除缓存并重新加载？", isPresented: $confirmClearCache, titleVisibility: .visible) {
            Button("清除并刷新", role: .destructive) {
                Task { await model.clearCacheAndRefresh() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将清除本地课程与通知缓存并从教学网重新拉取，已下载的离线回放不会被删除。")
        }
        .confirmationDialog("退出当前账号？", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) {
                isSigningOut = true
                Task {
                    await model.signOut()
                    isSigningOut = false
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将清除钥匙串中的登录会话、凭据以及全部离线回放。")
        }
        .sheet(isPresented: $showDownloadsSheet) {
            NavigationStack {
                ReplayDownloadsView(showsCloseButton: true)
                    .environment(model)
            }
            .frame(minWidth: 560, minHeight: 460)
        }
    }

    private var generalTab: some View {
        Form {
            Section("外观") {
                Picker("主题模式", selection: $appearance) {
                    Text("跟随系统").tag("system")
                    Text("浅色").tag("light")
                    Text("深色").tag("dark")
                }
                .pickerStyle(.segmented)
            }
        }
        .formStyle(.grouped)
    }

    private var aboutTab: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    AcademicMark(size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SwiftBoard")
                            .font(.headline)
                        Text("版本 \(appVersion)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }

            Section("链接与致谢") {
                if let url = URL(string: "https://course.pku.edu.cn") {
                    Link("北京大学教学网 (course.pku.edu.cn)", destination: url)
                }
                if let url = URL(string: "https://github.com/illusionaries/swiftboard") {
                    Link("GitHub 仓库", destination: url)
                }
                if let url = URL(string: "https://github.com/sshwy/pku3b") {
                    Link("致谢 pku3b（Blackboard 接口探索）", destination: url)
                }
            }

            Section {
                Text("SwiftBoard 为非官方客户端，与北京大学及 Blackboard 官方无关。登录凭据仅保存在本机钥匙串中。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var notificationsTab: some View {
        let denied = model.deadlineNotifications.authorizationStatus == .denied
        return Form {
            Section("作业截止提醒") {
                Toggle("截止前 24 小时与 1 小时发送本地通知", isOn: Binding(
                    get: { notificationsEnabled && !denied },
                    set: { newValue in
                        guard !notificationBusy else { return }
                        notificationBusy = true
                        Task {
                            let effective = await model.deadlineNotifications.setEnabled(
                                newValue,
                                deadlines: model.deadlines
                            )
                            notificationsEnabled = effective
                            notificationBusy = false
                        }
                    }
                ))
                .disabled(notificationBusy || denied)

                if denied {
                    HStack {
                        Text("系统通知权限已关闭")
                            .foregroundStyle(Theme.warning)
                        Spacer()
                        Button("打开系统设置") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                } else if notificationsEnabled {
                    HStack {
                        Button("发送测试通知") {
                            testNotificationSent = true
                            Task {
                                await model.deadlineNotifications.sendTestNotification()
                                try? await Task.sleep(for: .seconds(5))
                                testNotificationSent = false
                            }
                        }
                        .disabled(testNotificationSent)
                        if testNotificationSent {
                            Text("已安排，5 秒后送达")
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var storageTab: some View {
        Form {
            Section("数据同步") {
                LabeledContent("最近同步") {
                    Text(model.lastUpdated.map { SBDate.relative($0) } ?? "尚未同步")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("立即刷新") {
                        Task { await model.refreshAll() }
                    }
                    .disabled(model.isRefreshing)

                    Button("清除缓存并刷新") {
                        confirmClearCache = true
                    }
                    .disabled(model.isRefreshing)

                    if model.isRefreshing {
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                }
            }

            Section("离线回放") {
                LabeledContent("已下载回放", value: "\(model.replayDownloads.items.count) 个")
                Button("管理离线回放…") {
                    showDownloadsSheet = true
                }
            }
        }
        .formStyle(.grouped)
    }

    private var accountTab: some View {
        Form {
            if let profile = model.profile {
                Section("当前账号") {
                    LabeledContent("姓名", value: profile.displayName)
                    LabeledContent("学号", value: profile.userName)
                    if !profile.email.isEmpty {
                        LabeledContent("邮箱", value: profile.email)
                    }
                    LabeledContent("本学期课程", value: "\(model.currentCourses.count) 门")
                }

                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("退出登录")
                            Text("清除钥匙串凭据、本地缓存与全部离线回放")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            confirmSignOut = true
                        } label: {
                            if isSigningOut {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("退出登录")
                                    .foregroundStyle(Theme.danger)
                            }
                        }
                        .disabled(isSigningOut)
                    }
                }
            } else {
                Section {
                    Text("尚未登录教学网账号。")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var appVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
#endif
