import SwiftUI
import SwiftBoardKit

struct CourseDetailView: View {
    let course: Course

    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL
    @State private var tab: CourseTab
    @State private var refreshNonce = 0
    @Namespace private var tabNamespace

    init(course: Course, initialTab: CourseTab = .content) {
        self.course = course
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                hero
                tabSelector
                tabContent
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
        .refreshable {
            refreshNonce += 1
        }
        .onAppear {
            if router.activeCourseID != course.id {
                router.activeCourseID = course.id
            }
            router.lastCourseTab = tab
        }
        .onChange(of: tab) { _, newTab in
            router.lastCourseTab = newTab
        }
        .onDisappear {
            if router.activeCourseID == course.id && router.coursesPath.isEmpty {
                router.activeCourseID = nil
            }
        }
        .sensoryFeedback(.selection, trigger: tab)
        .navigationTitle(course.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    openURL(model.client.blackboard.coursePageURL(for: course))
                } label: {
                    Image(systemName: "safari")
                }
                .help("在浏览器中打开课程")
                .accessibilityLabel("在浏览器中打开课程")
            }
        }
    }

    // MARK: - Hero

    private var hero: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.courseGradient(course.colorIndex))

            Text(String(course.title.prefix(1)))
                .font(.system(size: 148, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.08))
                .offset(x: 18, y: 38)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    if let term = course.resolvedTermName {
                        chip(term, icon: "calendar")
                    }
                    if !course.description.isEmpty {
                        chip(course.description, icon: nil)
                    }
                    if course.role != .student {
                        chip(course.role.displayName, icon: "person.badge.key")
                    }
                }

                Spacer(minLength: 14)

                Text(course.title)
                    .font(Theme.Typography.heroTitle)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(minHeight: 136)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.10), lineWidth: 0.8)
        }
        .shadow(color: Theme.courseColors(course.colorIndex).1.opacity(0.18), radius: 10, y: 5)
    }

    private func chip(_ text: String, icon: String?) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .semibold))
            }
            Text(text)
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.white.opacity(0.16), in: Capsule())
    }

    // MARK: - Tabs

    private var tabSelector: some View {
        HStack(spacing: 3) {
            ForEach(CourseTab.allCases) { item in
                Button {
                    withAnimation(.snappy(duration: 0.22)) { tab = item }
                } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tab == item ? Theme.accent : Theme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background {
                            if tab == item {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Theme.card)
                                    .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
                                    .matchedGeometryEffect(id: "courseTabPill", in: tabNamespace)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(Theme.subtleFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 0.8)
        )
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .content:
            CourseContentSection(course: course, refreshTrigger: refreshNonce)
        case .videos:
            CourseVideosSection(course: course, refreshTrigger: refreshNonce)
        case .announcements:
            CourseAnnouncementsSection(course: course, refreshTrigger: refreshNonce)
        case .grades:
            CourseGradesSection(course: course, refreshTrigger: refreshNonce)
        case .info:
            CourseInfoSection(course: course)
        }
    }
}

// MARK: - Content

struct CourseContentSection: View {
    let course: Course
    var refreshTrigger: Int = 0
    @Environment(AppModel.self) private var model

    @State private var items: [CourseContent] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "课程内容",
                subtitle: items.isEmpty ? nil : "\(items.count) 个项目",
                actionTitle: "刷新",
                showsChevron: false,
                isLoading: isLoading && !items.isEmpty,
                action: { Task { await load(force: true) } }
            )

            if isLoading && items.isEmpty {
                LoadingRows(count: 4)
            } else if let errorMessage {
                ErrorBanner(message: errorMessage) {
                    Task { await load(force: true) }
                }
            } else if items.isEmpty {
                EmptyStateView(
                    symbol: "folder",
                    title: "暂无课程内容",
                    message: "老师还没有在这门课程中发布内容。"
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        NavigationLink(value: AppRoute.content(item)) {
                            ContentRow(content: item)
                        }
                        .buttonStyle(.plain)
                        if item.id != items.last?.id {
                            Divider().padding(.leading, 60)
                        }
                    }
                }
                .cardSurface(padding: 0, radius: 14)
            }
        }
        .task(id: course.id) {
            items = []
            errorMessage = nil
            await load(force: false)
        }
        .onChange(of: refreshTrigger) { _, _ in
            Task { await load(force: true) }
        }
    }

    private func load(force: Bool = false) async {
        if !force, !items.isEmpty { return }
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await model.contents(courseID: course.id, force: force)
            errorMessage = nil
        } catch {
            if !error.isRequestCancellation {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Announcements

struct CourseAnnouncementsSection: View {
    let course: Course
    var refreshTrigger: Int = 0
    @Environment(AppModel.self) private var model

    @State private var items: [Announcement] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "课程通知",
                subtitle: items.isEmpty ? nil : "\(items.count) 条",
                actionTitle: "刷新",
                showsChevron: false,
                isLoading: isLoading && !items.isEmpty,
                action: { Task { await load(force: true) } }
            )

            if isLoading && items.isEmpty {
                LoadingRows(count: 3)
            } else if let errorMessage {
                ErrorBanner(message: errorMessage) {
                    Task { await load(force: true) }
                }
            } else if items.isEmpty {
                EmptyStateView(
                    symbol: "megaphone",
                    title: "暂无课程通知",
                    message: "老师还没有发布通知。"
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        NavigationLink(value: AppRoute.announcement(item)) {
                            AnnouncementRow(announcement: item, course: course, showsCourse: false)
                        }
                        .buttonStyle(.plain)
                        if item.id != items.last?.id {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .cardSurface(padding: 0, radius: 14)
            }
        }
        .task(id: course.id) {
            items = []
            errorMessage = nil
            await load(force: false)
        }
        .onChange(of: refreshTrigger) { _, _ in
            Task { await load(force: true) }
        }
    }

    private func load(force: Bool = false) async {
        if !force, !items.isEmpty { return }
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await model.announcements(for: course, force: force)
            errorMessage = nil
        } catch {
            if !error.isRequestCancellation {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Info

struct CourseInfoSection: View {
    let course: Course
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "课程信息", subtitle: nil, actionTitle: nil, action: nil)

            VStack(spacing: 0) {
                infoRow("课程名称", course.displayName)
                Divider().padding(.leading, 16)
                infoRow("课程编号", course.externalID)
                Divider().padding(.leading, 16)
                infoRow("学期", course.resolvedTermName ?? "—")
                Divider().padding(.leading, 16)
                infoRow("课程类型", course.description.isEmpty ? "—" : course.description)
                Divider().padding(.leading, 16)
                infoRow("我的身份", course.role.displayName)
                Divider().padding(.leading, 16)
                infoRow("课程 ID", course.id)
                Divider().padding(.leading, 14)

                Button {
                    openURL(model.client.blackboard.coursePageURL(for: course))
                } label: {
                    HStack {
                        Text("在教学网中打开")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
            }
            .cardSurface(padding: 0, radius: 18)
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .frame(width: 82, alignment: .leading)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }
}
