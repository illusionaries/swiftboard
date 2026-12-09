import SwiftUI
import SwiftBoardKit

struct CoursesView: View {
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    @State private var search = ""
    @State private var scope: Scope = .current
    @AppStorage("coursesLayout") private var layoutMode = "grid"

    enum Scope: String, CaseIterable, Identifiable {
        case current = "本学期"
        case all = "全部学期"

        var id: String { rawValue }
    }

    var body: some View {
        let filteredGroups = groups

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                controlsBar

                if let error = model.loadError {
                    ErrorBanner(message: error) {
                        Task { await model.refreshAll() }
                    }
                }

                if model.courses.isEmpty && model.isRefreshing {
                    LoadingRows(count: 4)
                } else if filteredGroups.isEmpty {
                    EmptyStateView(
                        symbol: search.isEmpty ? "books.vertical" : "magnifyingglass",
                        title: search.isEmpty ? "还没有课程" : "没有找到匹配的课程",
                        message: search.isEmpty
                            ? "下拉刷新，或者前往教学网确认选课。"
                            : "换一个关键词，或者切换到「全部学期」试试。",
                        actionTitle: search.isEmpty ? "重新加载" : "清除搜索"
                    ) {
                        if search.isEmpty {
                            Task { await model.refreshAll() }
                        } else {
                            search = ""
                        }
                    }
                } else {
                    ForEach(filteredGroups) { group in
                        groupView(group)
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
        .searchable(text: $search, prompt: "搜索课程名称、编号或学期")
        .refreshable { await model.refreshAll() }
        .sensoryFeedback(.selection, trigger: scope)
        .navigationTitle("我的课程")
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

    private var controlsBar: some View {
        HStack(spacing: 8) {
            ForEach(Scope.allCases) { item in
                FilterChip(title: item.rawValue, isSelected: scope == item) {
                    withAnimation(.snappy(duration: 0.2)) { scope = item }
                }
            }
            Text("共 \(model.courses.count) 门")
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .padding(.leading, 4)
            Spacer(minLength: 8)
            Picker("布局", selection: $layoutMode) {
                Image(systemName: "square.grid.2x2").tag("grid")
                    .accessibilityLabel("网格视图")
                Image(systemName: "list.bullet").tag("list")
                    .accessibilityLabel("列表视图")
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityLabel("课程显示方式")
        }
    }

    private func groupView(_ group: AppModel.CourseGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(group.title)
                    .font(Theme.Typography.sectionTitle)
                Text("\(group.courses.count) 门")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                Spacer()
            }

            if layoutMode == "list" {
                VStack(spacing: 0) {
                    ForEach(group.courses) { course in
                        NavigationLink(value: AppRoute.course(id: course.id, tab: .content)) {
                            courseListRow(course)
                        }
                        .buttonStyle(.plain)
                        if course.id != group.courses.last?.id {
                            Divider().padding(.leading, 62)
                        }
                    }
                }
                .cardSurface(padding: 0, radius: 14)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 220, maximum: 340), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(group.courses) { course in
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

    private func courseListRow(_ course: Course) -> some View {
        let pending = model.upcomingDeadlineCount(for: course.id)
        return HStack(spacing: 12) {
            CourseGlyph(course: course, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(course.title)
                    .font(Theme.Typography.rowTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    if !course.description.isEmpty {
                        Text(course.description)
                    }
                    if !course.description.isEmpty && course.resolvedTermName != nil {
                        Text("·").accessibilityHidden(true)
                    }
                    if let term = course.resolvedTermName {
                        Text(term)
                    }
                }
                .font(.caption2)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            if pending > 0 {
                Chip(text: "\(pending) 待办", tint: Theme.warning)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var groups: [AppModel.CourseGroup] {
        let base: [AppModel.CourseGroup]
        switch scope {
        case .current:
            base = model.courseGroups.filter { $0.sortKey == model.currentTermKey }
        case .all:
            base = model.courseGroups
        }
        guard !search.isEmpty else { return base }
        return base.compactMap { group in
            let matches = group.courses.filter { course in
                course.title.localizedStandardContains(search)
                    || course.description.localizedStandardContains(search)
                    || course.externalID.localizedStandardContains(search)
                    || (course.resolvedTermName?.localizedStandardContains(search) ?? false)
            }
            guard !matches.isEmpty else { return nil }
            return AppModel.CourseGroup(id: group.id, title: group.title, sortKey: group.sortKey, courses: matches)
        }
    }
}
