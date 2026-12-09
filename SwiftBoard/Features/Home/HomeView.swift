import SwiftUI
import SwiftBoardKit

struct AnnouncementRow: View {
    let announcement: Announcement
    var course: Course?
    var showsCourse = true

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Theme.courseColor(course?.colorIndex ?? 0))
                .frame(width: 3)
                .padding(.vertical, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    if showsCourse {
                        Text(course?.title ?? "课程通知")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Theme.courseColor(course?.colorIndex ?? 0))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text(SBDate.relative(announcement.created))
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                Text(announcement.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !announcement.preview.isEmpty {
                    Text(announcement.preview)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var showAllDeadlines = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(deadlineAction: deadlineAction(proxy: proxy))

                    if let error = model.loadError {
                        ErrorBanner(message: error) {
                            Task { await model.refreshAll() }
                        }
                    }

                    if model.currentCourses.isEmpty && model.isRefreshing {
                        LoadingRows(count: 4)
                    } else if model.currentCourses.isEmpty {
                        EmptyStateView(
                            symbol: "books.vertical",
                            title: "还没有课程",
                            message: "下拉刷新，或者前往教学网确认本学期选课。",
                            actionTitle: "重新加载"
                        ) {
                            Task { await model.refreshAll() }
                        }
                    } else {
                        if !model.upcomingDeadlines.isEmpty {
                            deadlineSection
                        }
                        announcementSection
                        courseSection
                    }
                }
                .padding(.horizontal, Theme.Layout.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 36)
                .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.canvas)
            .refreshable { await model.refreshAll() }
        }
        .sensoryFeedback(.success, trigger: model.lastUpdated)
        .navigationTitle("")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.refreshAll() }
                } label: {
                    Group {
                        if model.isRefreshing {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .frame(width: 24, height: 24)
                }
                .help("刷新")
                .accessibilityLabel("刷新")
                .disabled(model.isRefreshing)
            }
        }
    }

    // MARK: - Header

    private func deadlineAction(proxy: ScrollViewProxy) -> (() -> Void)? {
        guard !model.upcomingDeadlines.isEmpty else { return nil }
        return {
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo("home.deadlines", anchor: .top)
            }
        }
    }

    private func header(deadlineAction: (() -> Void)?) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.heroGradient)

            GeometryReader { proxy in
                Circle()
                    .fill(.white.opacity(0.06))
                    .frame(width: proxy.size.width * 0.5)
                    .offset(x: proxy.size.width * 0.08, y: -proxy.size.width * 0.28)
                Circle()
                    .stroke(.white.opacity(0.08), lineWidth: 1)
                    .frame(width: proxy.size.width * 0.34)
                    .offset(x: proxy.size.width * 0.14, y: proxy.size.height * 0.52)
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .allowsHitTesting(false)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(SBDate.headerDate())
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white.opacity(0.74))
                    if let updated = model.lastUpdated, !model.isRefreshing {
                        Text("· 同步于 \(SBDate.relative(updated))")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.56))
                            .lineLimit(1)
                    }
                    Spacer()
                    if model.isRefreshing {
                        ProgressView().controlSize(.small).tint(.white)
                    }
                }

                Text("\(SBDate.greeting())，\(model.profile?.displayName ?? "同学")")
                    .font(Theme.Typography.heroTitle)
                    .foregroundStyle(.white)
                    .padding(.top, 6)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)

                if let term = model.currentTermName {
                    Text(term)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.74))
                        .padding(.top, 2)
                }

                Spacer(minLength: 14)

                FlowLayout(spacing: 8, lineSpacing: 8) {
                    statPill(
                        icon: "books.vertical",
                        value: "\(model.currentCourses.count)",
                        label: "课程",
                        action: { router.section = .courses }
                    )
                    statPill(
                        icon: "clock",
                        value: "\(model.upcomingDeadlines.count)",
                        label: "待办",
                        highlight: model.urgentDeadlineCount > 0,
                        action: deadlineAction
                    )
                    statPill(
                        icon: "megaphone",
                        value: "\(model.announcements.count)",
                        label: "通知",
                        action: { router.section = .announcements }
                    )
                }
            }
            .padding(18)
        }
        .frame(minHeight: 152)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Theme.accentDeep.opacity(0.18), radius: 10, x: 0, y: 5)
    }

    private func statPill(
        icon: String,
        value: String,
        label: String,
        highlight: Bool = false,
        action: (() -> Void)?
    ) -> some View {
        let content = HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(
            highlight ? Color.white.opacity(0.24) : Color.white.opacity(0.13),
            in: Capsule()
        )
        .overlay(
            Capsule().strokeBorder(.white.opacity(highlight ? 0.30 : 0.12), lineWidth: 0.8)
        )
        .contentShape(Capsule())
        .accessibilityLabel("\(value) \(label)")

        return Group {
            if let action {
                Button(action: action) {
                    content
                }
                .buttonStyle(.plain)
                .accessibilityHint("查看\(label)")
            } else {
                content
            }
        }
    }

    // MARK: - Deadlines

    private var deadlineSection: some View {
        let all = model.upcomingDeadlines
        let visible = showAllDeadlines ? all : Array(all.prefix(4))
        let hasMore = all.count > 4

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "即将截止",
                subtitle: nil,
                actionTitle: hasMore ? (showAllDeadlines ? "收起" : "全部 \(all.count) 项") : nil,
                showsChevron: false,
                action: hasMore ? {
                    withAnimation(.snappy(duration: 0.24)) {
                        showAllDeadlines.toggle()
                    }
                } : nil
            )
            .id("home.deadlines")

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 264), spacing: 12)], spacing: 12) {
                ForEach(visible) { deadline in
                    NavigationLink(value: route(for: deadline)) {
                        DeadlineCard(deadline: deadline)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func route(for deadline: Deadline) -> AppRoute {
        if let contentID = deadline.contentID, !contentID.isEmpty {
            return .gradeContent(courseID: deadline.courseID, contentID: contentID)
        }
        return .course(id: deadline.courseID, tab: .grades)
    }

    // MARK: - Announcements

    private var announcementSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "最新通知",
                subtitle: model.feedLoading ? "正在同步…" : nil,
                actionTitle: model.announcements.isEmpty ? nil : "全部",
                isLoading: model.feedLoading && model.announcements.isEmpty,
                action: { router.section = .announcements }
            )

            if model.announcements.isEmpty && model.feedLoading {
                LoadingRows(count: 3)
            } else if model.announcements.isEmpty {
                Text("最近没有新的课程通知。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 14)
            } else {
                VStack(spacing: 0) {
                    let recent = Array(model.announcements.prefix(5))
                    ForEach(recent) { announcement in
                        NavigationLink(value: AppRoute.announcement(announcement)) {
                            AnnouncementRow(
                                announcement: announcement,
                                course: model.course(id: announcement.courseID)
                            )
                        }
                        .buttonStyle(.plain)
                        if announcement.id != recent.last?.id {
                            Divider().padding(.leading, 28)
                        }
                    }
                }
                .cardSurface(padding: 0, radius: 14)
            }
        }
    }

    // MARK: - Courses

    private var courseSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "本学期课程",
                subtitle: model.currentTermName,
                actionTitle: "全部课程",
                action: { router.section = .courses }
            )
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 220, maximum: 340), spacing: 12)],
                spacing: 12
            ) {
                ForEach(model.currentCourses) { course in
                    NavigationLink(value: AppRoute.course(id: course.id, tab: .content)) {
                        CourseCard(
                            course: course,
                            pendingDeadlines: model.upcomingDeadlineCount(for: course.id)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct DeadlineCard: View {
    let deadline: Deadline

    private var tint: Color {
        let base = SBDate.dueTint(deadline.dueDate)
        return base == Theme.muted ? Theme.courseColor(deadline.colorIndex) : base
    }

    var body: some View {
        HStack(spacing: 13) {
            VStack(spacing: 1) {
                Text(SBDate.dayNumber(deadline.dueDate))
                    .font(.title2.bold())
                    .monospacedDigit()
                Text(SBDate.month(deadline.dueDate))
                    .font(.caption2)
            }
            .foregroundStyle(tint)
            .frame(width: 54, height: 56)
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(deadline.courseName)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                Text(deadline.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(SBDate.dueDescription(deadline.dueDate))
                        .foregroundStyle(SBDate.dueTint(deadline.dueDate))
                    Text("·")
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                    Text(SBDate.time(deadline.dueDate))
                        .foregroundStyle(Theme.muted)
                }
                .font(.caption2)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 84, maxHeight: .infinity, alignment: .leading)
        .cardSurface(padding: 0, radius: 14, style: .flat)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(deadline.courseName)，\(deadline.title)，\(SBDate.dateTime(deadline.dueDate))，\(SBDate.dueDescription(deadline.dueDate))")
    }
}
