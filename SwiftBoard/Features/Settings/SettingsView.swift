import SwiftUI
import SwiftBoardKit
import UserNotifications
#if os(iOS)
import UIKit
#endif

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @AppStorage("appearance") private var appearance = "system"

    @State private var confirmSignOut = false
    @State private var confirmClearCache = false
    @State private var isClearing = false
    @State private var isSigningOut = false
    @State private var notificationsEnabled = DeadlineNotificationCenter.isEnabled
    @State private var notificationAuthorization: UNAuthorizationStatus = .notDetermined
    @State private var notificationBusy = false
    @State private var testNotificationSent = false

    private static let courseWebURL = URL(string: "https://course.pku.edu.cn")!
    private static let githubURL = URL(string: "https://github.com/illusionaries/swiftboard")!
    private static let pku3bURL = URL(string: "https://github.com/sshwy/pku3b")!

    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                profileCard

                if let error = model.loadError {
                    ErrorBanner(message: error) {
                        Task { await model.refreshAll() }
                    }
                }

                accountSection
                appearanceSection
                dataSection
                replaySection
                notificationSection
                aboutSection
                signOutButton
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
        .sensoryFeedback(.selection, trigger: appearance)
        .navigationTitle("我的")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .confirmationDialog("清除缓存并重新加载？", isPresented: $confirmClearCache, titleVisibility: .visible) {
            Button("清除并刷新", role: .destructive) {
                isClearing = true
                Task {
                    await model.clearCacheAndRefresh()
                    isClearing = false
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将清除本地课程与通知缓存并从教学网重新拉取，已下载的离线回放不会被删除。")
        }
        .confirmationDialog("退出登录？", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) {
                isSigningOut = true
                Task {
                    await model.signOut()
                    isSigningOut = false
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将清除本机保存的登录状态、缓存与离线回放，账号密码会从钥匙串中移除。")
        }
        .task {
            await refreshNotificationState()
        }
    }

    // MARK: - Profile

    private var profileCard: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.heroGradient)

            Circle()
                .fill(.white.opacity(0.06))
                .frame(width: 190)
                .offset(x: 60, y: -80)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            HStack(spacing: 15) {
                if let profile = model.profile {
                    AvatarView(initials: profile.initials, size: 58)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(profile.displayName)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(profile.email.isEmpty ? profile.userName : profile.email)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.68))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        HStack(spacing: 6) {
                            Text("学号 \(profile.userName)")
                                .font(.caption2)
                                .foregroundStyle(.white.opacity(0.60))
                            if let role = profile.systemRole, !role.isEmpty, role != "无" {
                                Text("·")
                                    .foregroundStyle(.white.opacity(0.35))
                                    .accessibilityHidden(true)
                                Text(role)
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.60))
                            }
                        }
                    }
                    Spacer()
                    AcademicMark(size: 40, monochrome: true)
                        .opacity(0.9)
                } else {
                    Circle()
                        .fill(.white.opacity(0.2))
                        .frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 6) {
                        RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.25)).frame(width: 120, height: 14)
                        RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.16)).frame(width: 160, height: 10)
                    }
                    Spacer()
                }
            }
            .padding(20)
        }
        .frame(minHeight: 96)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Theme.accentDeep.opacity(0.16), radius: 10, y: 5)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Sections

    private var accountSection: some View {
        SettingsGroup(title: "同步") {
            SettingsValueRow(label: "最近同步", value: model.lastUpdated.map { SBDate.relative($0) } ?? "尚未同步")
            divider
            SettingsValueRow(label: "课程", value: "\(model.courses.count) 门")
        }
    }

    private var appearanceSection: some View {
        SettingsGroup(title: "外观") {
            HStack(spacing: 8) {
                ForEach(AppearanceMode.allCases) { mode in
                    appearanceButton(mode)
                }
            }
            .padding(12)
        }
    }

    private func appearanceButton(_ mode: AppearanceMode) -> some View {
        let selected = appearance == mode.rawValue
        return Button {
            withAnimation(.snappy(duration: 0.18)) {
                appearance = mode.rawValue
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: mode.symbol)
                    .font(.body.weight(.medium))
                Text(mode.title)
                    .font(.caption.weight(.medium))
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(selected ? Theme.accent : Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                if !selected {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 0.8)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("外观模式：\(mode.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var currentAppearance: AppearanceMode {
        AppearanceMode(rawValue: appearance) ?? .system
    }

    private var dataSection: some View {
        SettingsGroup(title: "数据") {
            Button {
                Task { await model.refreshAll() }
            } label: {
                SettingsActionRow(
                    symbol: "arrow.clockwise",
                    title: "立即刷新",
                    detail: model.isRefreshing ? "正在同步…" : nil,
                    tint: Theme.accent,
                    accessory: model.isRefreshing ? .loading : .none
                )
            }
            .buttonStyle(.plain)
            .disabled(model.isRefreshing)

            divider

            Button {
                confirmClearCache = true
            } label: {
                SettingsActionRow(
                    symbol: "trash",
                    title: "清除缓存并刷新",
                    detail: isClearing ? "正在处理…" : (model.hasCachedData ? "有离线缓存" : nil),
                    tint: Theme.muted,
                    accessory: isClearing ? .loading : .none
                )
            }
            .buttonStyle(.plain)
            .disabled(isClearing || model.isRefreshing)
        }
    }

    private var replaySection: some View {
        SettingsGroup(title: "离线回放") {
            NavigationLink {
                ReplayDownloadsView()
            } label: {
                SettingsActionRow(
                    symbol: "arrow.down.circle",
                    title: "已下载的回放",
                    detail: model.replayDownloads.items.isEmpty
                        ? "暂无下载"
                        : "\(model.replayDownloads.items.count) 个",
                    tint: Theme.accent,
                    accessory: .chevron
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var notificationSection: some View {
        let isDenied = notificationAuthorization == .denied
        return SettingsGroup(title: "通知") {
            HStack(spacing: 11) {
                IconTile(symbol: "bell", tint: Theme.accent, size: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text("作业截止提醒")
                        .font(.subheadline)
                    Text("截止前 24 小时和 1 小时发送本地通知")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)
                if notificationBusy {
                    ProgressView().controlSize(.small)
                } else {
                    Toggle("", isOn: notificationBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(Theme.accent)
                        .disabled(isDenied)
                        .accessibilityLabel("作业截止提醒")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            if isDenied {
                divider
                Button {
                    openNotificationSettings()
                } label: {
                    SettingsActionRow(
                        symbol: "bell.slash",
                        title: "系统通知权限已关闭",
                        detail: "前往设置",
                        tint: Theme.warning,
                        accessory: .externalLink
                    )
                }
                .buttonStyle(.plain)
            } else if notificationsEnabled {
                divider
                Button {
                    testNotificationSent = true
                    Task {
                        await model.deadlineNotifications.sendTestNotification()
                        try? await Task.sleep(for: .seconds(5))
                        testNotificationSent = false
                    }
                } label: {
                    SettingsActionRow(
                        symbol: "bell.badge",
                        title: "发送测试通知",
                        detail: testNotificationSent ? "已安排，5 秒后送达" : "5 秒后送达",
                        tint: Theme.accent,
                        accessory: .none
                    )
                }
                .buttonStyle(.plain)
                .disabled(testNotificationSent)
            }
        }
    }

    private var notificationBinding: Binding<Bool> {
        Binding(
            get: { notificationsEnabled && notificationAuthorization != .denied },
            set: { newValue in
                notificationsEnabled = newValue
                notificationBusy = true
                Task {
                    let effective = await model.deadlineNotifications.setEnabled(
                        newValue,
                        deadlines: model.deadlines
                    )
                    notificationAuthorization = model.deadlineNotifications.authorizationStatus
                    notificationsEnabled = effective
                    notificationBusy = false
                }
            }
        )
    }

    private func refreshNotificationState() async {
        await model.deadlineNotifications.refreshAuthorization()
        notificationAuthorization = model.deadlineNotifications.authorizationStatus
        notificationsEnabled = DeadlineNotificationCenter.isEnabled
    }

    private func openNotificationSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
        #else
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            openURL(url)
        }
        #endif
    }

    private var aboutSection: some View {
        SettingsGroup(title: "关于") {
            SettingsValueRow(label: "版本", value: version)
            divider
            SettingsValueRow(label: "名称", value: "SwiftBoard")
            divider
            Button {
                openURL(Self.courseWebURL)
            } label: {
                SettingsActionRow(
                    symbol: "globe",
                    title: "北京大学教学网",
                    detail: "course.pku.edu.cn",
                    tint: Theme.accent,
                    accessory: .externalLink
                )
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isLink)
            divider
            Button {
                openURL(Self.githubURL)
            } label: {
                SettingsActionRow(
                    symbol: "chevron.left.forwardslash.chevron.right",
                    title: "GitHub 仓库",
                    detail: "illusionaries/swiftboard",
                    tint: Theme.accent,
                    accessory: .externalLink
                )
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isLink)
            divider
            Button {
                openURL(Self.pku3bURL)
            } label: {
                SettingsActionRow(
                    symbol: "heart",
                    title: "致谢 pku3b",
                    detail: "Blackboard 接口探索",
                    tint: Theme.danger,
                    accessory: .externalLink
                )
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isLink)
            divider
            VStack(alignment: .leading, spacing: 4) {
                Text("非官方客户端")
                    .font(.subheadline)
                Text("SwiftBoard 由学生开发，与北京大学及 Blackboard 官方无关。登录信息仅保存在本机钥匙串中，所有数据直接来自 course.pku.edu.cn。")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
    }

    private var signOutButton: some View {
        Button {
            confirmSignOut = true
        } label: {
            HStack(spacing: 8) {
                if isSigningOut {
                    ProgressView().controlSize(.small)
                }
                Text(isSigningOut ? "正在退出…" : "退出登录")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(DestructiveActionButtonStyle())
        .disabled(isSigningOut)
    }

    private var footer: some View {
        Text("SwiftBoard · 用 SwiftUI 为 iOS、iPadOS 与 macOS 打造")
            .font(.caption2)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
    }

    private var divider: some View {
        Divider().padding(.leading, 14)
    }
}

private enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }
}

// MARK: - Building blocks

struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .padding(.leading, 5)
            VStack(spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 0, radius: 14)
        }
    }
}

struct SettingsValueRow: View {
    let label: String
    let value: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 16) {
                    Text(label)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(value)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

struct SettingsActionRow: View {
    enum Accessory {
        case chevron
        case externalLink
        case loading
        case none
    }

    let symbol: String
    let title: String
    var detail: String?
    var tint: Color = Theme.accent
    var accessory: Accessory = .chevron

    var body: some View {
        HStack(spacing: 11) {
            IconTile(symbol: symbol, tint: tint, size: 28)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.primary)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            switch accessory {
            case .chevron:
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            case .externalLink:
                Image(systemName: "arrow.up.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            case .loading:
                ProgressView()
                    .controlSize(.small)
            case .none:
                EmptyView()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
