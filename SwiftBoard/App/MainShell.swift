import SwiftUI
import SwiftBoardKit
import QuickLook
#if os(macOS)
import QuickLookUI
#endif

struct MainShell: View {
    @Environment(DownloadCenter.self) private var downloads

    var body: some View {
        @Bindable var downloads = downloads
        shellContent
            .quickLookPreview($downloads.previewURL)
            #if os(macOS)
            .frame(minWidth: 980, minHeight: 620)
            #endif
    }

    @ViewBuilder
    private var shellContent: some View {
        #if os(macOS)
        SplitShell()
        #else
        if horizontalSizeClass == .regular {
            SplitShell()
        } else {
            CompactShell()
        }
        #endif
    }

    #if !os(macOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
}

struct SplitShell: View {
    @Environment(AppRouter.self) private var router
    @State private var visibility: NavigationSplitViewVisibility = .all

    var body: some View {
        NavigationSplitView(columnVisibility: $visibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 224, ideal: 248, max: 290)
        } detail: {
            SectionDetail(section: router.section)
        }
        .navigationSplitViewStyle(.balanced)
    }
}

struct CompactShell: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        let selection = Binding<AppSection>(
            get: { router.section == .downloads ? .settings : router.section },
            set: { newSection in
                if router.section == newSection {
                    router.popToRoot(newSection)
                } else {
                    router.show(newSection)
                }
            }
        )

        TabView(selection: selection) {
            SectionStack(section: .home, path: $router.homePath)
                .tabItem { Label("首页", systemImage: router.section == .home ? "house.fill" : "house") }
                .badge(model.urgentDeadlineCount)
                .tag(AppSection.home)

            SectionStack(section: .courses, path: $router.coursesPath)
                .tabItem { Label("课程", systemImage: router.section == .courses ? "books.vertical.fill" : "books.vertical") }
                .tag(AppSection.courses)

            SectionStack(section: .announcements, path: $router.announcementsPath)
                .tabItem { Label("通知", systemImage: router.section == .announcements ? "megaphone.fill" : "megaphone") }
                .tag(AppSection.announcements)

            SectionStack(section: .grades, path: $router.gradesPath)
                .tabItem { Label("成绩", systemImage: router.section == .grades ? "chart.bar.doc.horizontal.fill" : "chart.bar.doc.horizontal") }
                .tag(AppSection.grades)

            SectionStack(section: .settings, path: $router.settingsPath)
                .tabItem { Label("我的", systemImage: router.section == .settings ? "person.crop.circle.fill" : "person.crop.circle") }
                .tag(AppSection.settings)
        }
    }
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var hoveredKey: String?

    private var activeReplayDownloads: Int {
        model.replayDownloads.states.values.filter(\.isActive).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                navRow(.home)
                navRow(.courses)
                navRow(.announcements)
                navRow(.grades)
                navRow(.downloads)

                if !model.currentCourses.isEmpty {
                    Text(model.currentTermName ?? "本学期课程")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 8)
                        .padding(.top, 16)
                        .padding(.bottom, 4)

                    ForEach(model.currentCourses) { course in
                        courseRow(course)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .background(Theme.canvas)
        .navigationTitle("SwiftBoard")
        .safeAreaInset(edge: .bottom) {
            SidebarProfile()
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .padding(.top, 4)
                .background(Theme.canvas)
        }
    }

    private func navRow(_ section: AppSection) -> some View {
        // When a specific course is active in the sidebar, highlight that course instead of "我的课程".
        let selected = router.section == section && !(section == .courses && router.activeCourseID != nil)
        let key = "section.\(section.rawValue)"
        let hovered = hoveredKey == key

        return Button {
            if router.section == section {
                router.popToRoot(section)
            } else {
                router.show(section)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? section.selectedIcon : section.icon)
                    .font(.subheadline)
                    .frame(width: 18)
                    .foregroundStyle(selected ? Theme.accent : .secondary)
                Text(section.sidebarTitle)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Theme.accent : .primary)
                Spacer(minLength: 4)
                trailingBadge(for: section)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(
                selected
                    ? Theme.accent.opacity(0.11)
                    : (hovered ? Theme.subtleFill : Color.clear),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredKey = isHovering ? key : (hoveredKey == key ? nil : hoveredKey)
        }
    }

    @ViewBuilder
    private func trailingBadge(for section: AppSection) -> some View {
        switch section {
        case .home where model.urgentDeadlineCount > 0:
            Text("\(model.urgentDeadlineCount)")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Theme.danger, in: Capsule())
        case .announcements where !model.announcements.isEmpty:
            Text("\(model.announcements.count)")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        case .grades where !model.currentCourses.isEmpty:
            Text("\(model.currentCourses.count)")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        case .downloads:
            if activeReplayDownloads > 0 {
                ProgressView().controlSize(.mini)
            } else if !model.replayDownloads.items.isEmpty {
                Text("\(model.replayDownloads.items.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        default:
            EmptyView()
        }
    }

    private func courseRow(_ course: Course) -> some View {
        let selected = router.section == .courses && router.activeCourseID == course.id
        let key = "course.\(course.id)"
        let hovered = hoveredKey == key
        let pending = model.upcomingDeadlineCount(for: course.id)

        return Button {
            router.openCourse(course)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "book.closed.fill" : "book.closed")
                    .font(.caption)
                    .frame(width: 18)
                    .foregroundStyle(selected ? Theme.accent : .secondary)
                Text(course.title)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Theme.accent : .primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if pending > 0 {
                    Text("\(pending)")
                        .font(.caption2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.warning)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .background(
                selected
                    ? Theme.accent.opacity(0.11)
                    : (hovered ? Theme.subtleFill : Color.clear),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            hoveredKey = isHovering ? key : (hoveredKey == key ? nil : hoveredKey)
        }
    }
}

struct SidebarProfile: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        Group {
            if let profile = model.profile {
                Button {
                    #if os(macOS)
                    openSettings()
                    #else
                    router.show(.settings)
                    #endif
                } label: {
                    HStack(spacing: 10) {
                        AvatarView(initials: profile.initials, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(profile.displayName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(model.isRefreshing ? Theme.warning : Theme.success)
                                    .frame(width: 6, height: 6)
                                Text(syncLabel)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "gearshape")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Theme.card.opacity(0.86), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Theme.stroke, lineWidth: 0.8)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("打开设置")
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(profile.displayName)，\(syncLabel)，打开设置")
            }
        }
    }

    private var syncLabel: String {
        if model.isRefreshing { return "正在同步…" }
        if let updated = model.lastUpdated { return "同步于 \(SBDate.relative(updated))" }
        return model.profile?.userName ?? ""
    }
}

struct SectionDetail: View {
    let section: AppSection
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        switch section {
        case .home:
            SectionStack(section: .home, path: $router.homePath)
        case .courses:
            SectionStack(section: .courses, path: $router.coursesPath)
        case .announcements:
            SectionStack(section: .announcements, path: $router.announcementsPath)
        case .grades:
            SectionStack(section: .grades, path: $router.gradesPath)
        case .downloads:
            SectionStack(section: .downloads, path: $router.downloadsPath)
        case .settings:
            SectionStack(section: .settings, path: $router.settingsPath)
        }
    }
}

struct SectionStack: View {
    let section: AppSection
    @Binding var path: NavigationPath

    var body: some View {
        NavigationStack(path: $path) {
            content
                .navigationDestination(for: AppRoute.self) { route in
                    RouteDestination(route: route)
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch section {
        case .home:
            HomeView()
        case .courses:
            CoursesView()
        case .announcements:
            AnnouncementsView()
        case .grades:
            GradesView()
        case .downloads:
            ReplayDownloadsView()
        case .settings:
            SettingsView()
        }
    }
}

struct RouteDestination: View {
    let route: AppRoute
    @Environment(AppModel.self) private var model

    var body: some View {
        switch route {
        case .course(let id, let tab):
            if let course = model.course(id: id) {
                CourseDetailView(course: course, initialTab: tab)
                    .id(course.id)
            } else {
                EmptyStateView(symbol: "questionmark.folder", title: "找不到这门课程", message: "它可能已从教学网移除。")
            }
        case .content(let content):
            if let course = model.course(id: content.courseID) {
                ContentDetailView(course: course, content: content)
            } else {
                EmptyStateView(symbol: "questionmark.folder", title: "找不到该内容")
            }
        case .gradeContent(let courseID, let contentID):
            ContentByIDView(courseID: courseID, contentID: contentID)
        case .announcement(let announcement):
            AnnouncementDetailView(announcement: announcement, course: model.course(id: announcement.courseID))
        case .downloads:
            ReplayDownloadsView()
        }
    }
}
