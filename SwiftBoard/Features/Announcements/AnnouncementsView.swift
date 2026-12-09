import SwiftUI
import SwiftBoardKit

struct AnnouncementsView: View {
    @Environment(AppModel.self) private var model

    @State private var selectedCourseID: String?
    @State private var search = ""

    private struct DateBucket: Identifiable {
        let id: String
        let title: String
        let items: [Announcement]
    }

    var body: some View {
        let coursesWithAnnouncements = currentCoursesWithAnnouncements
        let items = filteredAnnouncements
        let buckets = groupByDate(items)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let error = model.loadError {
                    ErrorBanner(message: error) {
                        Task { await model.refreshAll() }
                    }
                }

                if !coursesWithAnnouncements.isEmpty {
                    courseFilter(courses: coursesWithAnnouncements)
                }

                if model.announcements.isEmpty && (model.feedLoading || model.isRefreshing) {
                    LoadingRows(count: 4)
                } else if items.isEmpty {
                    let hasFilter = !search.isEmpty || selectedCourseID != nil
                    EmptyStateView(
                        symbol: hasFilter ? "magnifyingglass" : "megaphone",
                        title: hasFilter ? "没有找到相关通知" : "还没有通知",
                        message: hasFilter ? "试试清除筛选条件或换一个关键词。" : "本学期暂时没有新的课程通知。",
                        actionTitle: hasFilter ? "清除筛选" : nil
                    ) {
                        withAnimation(.snappy(duration: 0.2)) {
                            search = ""
                            selectedCourseID = nil
                        }
                    }
                } else {
                    ForEach(buckets) { bucket in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(bucket.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.muted)
                                Text("\(bucket.items.count)")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.muted.opacity(0.75))
                                    .monospacedDigit()
                            }
                            .padding(.horizontal, 2)

                            VStack(spacing: 0) {
                                ForEach(bucket.items) { item in
                                    NavigationLink(value: AppRoute.announcement(item)) {
                                        AnnouncementRow(
                                            announcement: item,
                                            course: model.coursesByID[item.courseID]
                                        )
                                    }
                                    .buttonStyle(.plain)

                                    if item.id != bucket.items.last?.id {
                                        Divider().padding(.leading, 28)
                                    }
                                }
                            }
                            .cardSurface(padding: 0, radius: 14)
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $search, prompt: "搜索通知标题或正文")
        .refreshable { await model.refreshAll() }
        .sensoryFeedback(.selection, trigger: selectedCourseID)
        .navigationTitle("课程通知")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.refreshAll() }
                } label: {
                    Group {
                        if model.isRefreshing || model.feedLoading {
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

    private var currentCoursesWithAnnouncements: [Course] {
        let ids = Set(model.announcements.map(\.courseID))
        return model.currentCourses.filter { ids.contains($0.id) }
    }

    private var filteredAnnouncements: [Announcement] {
        model.announcements.filter { item in
            if let selectedCourseID, item.courseID != selectedCourseID { return false }
            guard !search.isEmpty else { return true }
            return item.title.localizedStandardContains(search)
                || item.preview.localizedStandardContains(search)
        }
    }

    private func groupByDate(_ items: [Announcement]) -> [DateBucket] {
        let calendar = Calendar.current
        let weekAgo = Date().addingTimeInterval(-7 * 24 * 3600)
        var today: [Announcement] = []
        var thisWeek: [Announcement] = []
        var earlier: [Announcement] = []

        for item in items {
            if calendar.isDateInToday(item.created) {
                today.append(item)
            } else if item.created >= weekAgo {
                thisWeek.append(item)
            } else {
                earlier.append(item)
            }
        }

        var buckets: [DateBucket] = []
        if !today.isEmpty { buckets.append(DateBucket(id: "today", title: "今天", items: today)) }
        if !thisWeek.isEmpty { buckets.append(DateBucket(id: "week", title: "最近 7 天", items: thisWeek)) }
        if !earlier.isEmpty { buckets.append(DateBucket(id: "earlier", title: "更早", items: earlier)) }
        return buckets
    }

    private func header(totalCount: Int, filteredCount: Int, courseCount: Int) -> some View {
        let isFiltered = !search.isEmpty || selectedCourseID != nil
        return VStack(alignment: .leading, spacing: 5) {
            Text("课程通知")
                .font(Theme.Typography.screenTitle)
            Text(
                isFiltered
                    ? "显示 \(filteredCount) / \(totalCount) 条通知"
                    : "\(totalCount) 条通知 · 来自 \(courseCount) 门课程"
            )
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
        }
    }

    private func courseFilter(courses: [Course]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                FilterChip(title: "全部", isSelected: selectedCourseID == nil) {
                    withAnimation(.snappy(duration: 0.18)) { selectedCourseID = nil }
                }
                ForEach(courses) { course in
                    FilterChip(
                        title: course.title,
                        dotColor: Theme.courseColor(course.colorIndex),
                        isSelected: selectedCourseID == course.id
                    ) {
                        withAnimation(.snappy(duration: 0.18)) { selectedCourseID = course.id }
                    }
                    .frame(maxWidth: 180)
                }
            }
            .padding(.vertical, 2)
            .padding(.trailing, 4)
        }
        .scrollIndicators(.hidden)
    }
}

struct AnnouncementDetailView: View {
    let announcement: Announcement
    var course: Course?

    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 7) {
                    if let course {
                        Circle()
                            .fill(Theme.courseColor(course.colorIndex))
                            .frame(width: 7, height: 7)
                            .accessibilityHidden(true)
                        Text(course.title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.courseColor(course.colorIndex))
                            .lineLimit(1)
                        Text("·")
                            .foregroundStyle(Theme.muted)
                            .accessibilityHidden(true)
                    }
                    Text("\(SBDate.fullDate(announcement.created)) \(SBDate.time(announcement.created))")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer()
                }
                .accessibilityElement(children: .combine)

                Text(announcement.title)
                    .font(Theme.Typography.heroTitle)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if let course {
                    NavigationLink(value: AppRoute.course(id: course.id, tab: .announcements)) {
                        HStack(spacing: 4) {
                            Text("查看该课程全部通知")
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)

            Divider()

            if announcement.bodyHTML.isEmpty {
                EmptyStateView(symbol: "text.alignleft", title: "这条通知没有正文")
                    .frame(maxWidth: Theme.Layout.contentMaxWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HTMLView(html: announcement.bodyHTML)
                    .frame(maxWidth: Theme.Layout.contentMaxWidth, maxHeight: .infinity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.canvas)
        .navigationTitle("通知")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShareLink(item: shareText) {
                    Image(systemName: "square.and.arrow.up")
                }
                .help("分享通知")
                .accessibilityLabel("分享通知")

                if let course {
                    Button {
                        openURL(model.client.blackboard.coursePageURL(for: course))
                    } label: {
                        Image(systemName: "safari")
                    }
                    .help("在教学网中打开课程")
                    .accessibilityLabel("在教学网中打开课程")
                }
            }
        }
    }

    private var shareText: String {
        let prefix = course.map { "[\($0.title)] " } ?? ""
        let body = announcement.bodyHTML.htmlToPlainText
        return "\(prefix)\(announcement.title)\n\n\(body)"
    }
}
