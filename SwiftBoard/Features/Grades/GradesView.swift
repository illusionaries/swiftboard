import SwiftUI
import SwiftBoardKit

struct GradesView: View {
    @Environment(AppModel.self) private var model

    private var isAnyLoading: Bool {
        model.isRefreshing || !model.gradesLoading.isEmpty
    }

    private var publishedCourseCount: Int {
        model.currentCourses.filter { course in
            guard let grade = model.grades[course.id] else { return false }
            return !grade.gradedItems.isEmpty
        }.count
    }

    private var totalGradedItems: Int {
        model.currentCourses.reduce(0) { total, course in
            total + (model.grades[course.id]?.gradedItems.count ?? 0)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let error = model.loadError {
                    ErrorBanner(message: error) {
                        Task { await refreshAll() }
                    }
                }

                if model.currentCourses.isEmpty && model.isRefreshing {
                    LoadingRows(count: 4)
                } else if model.currentCourses.isEmpty {
                    EmptyStateView(
                        symbol: "chart.bar.doc.horizontal",
                        title: "本学期还没有课程",
                        message: "选课数据同步后，这里会显示每门课程的成绩概览。"
                    )
                } else {
                    semesterSummaryCard

                    VStack(spacing: 8) {
                        ForEach(model.currentCourses) { course in
                            NavigationLink(value: AppRoute.course(id: course.id, tab: .grades)) {
                                GradeOverviewCard(course: course)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("成绩数据来自教学网，仅供参考，最终成绩以教务系统为准。")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 12)
            .padding(.bottom, 36)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
        .refreshable {
            await refreshAll()
        }
        .navigationTitle("成绩")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            await model.loadAllGrades()
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.loadAllGrades(force: true) }
                } label: {
                    Group {
                        if isAnyLoading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .frame(width: 24, height: 24)
                }
                .disabled(isAnyLoading)
                .help("刷新成绩")
                .accessibilityLabel("刷新成绩")
            }
        }
    }

    private func refreshAll() async {
        async let base: Void = model.refreshAll()
        async let grades: Void = model.loadAllGrades(force: true)
        _ = await (base, grades)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("成绩")
                .font(Theme.Typography.screenTitle)
            Text("\(model.currentTermName ?? "本学期") · \(model.currentCourses.count) 门课程")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
    }

    private var semesterSummaryCard: some View {
        HStack(spacing: 16) {
            summaryMetric(value: "\(publishedCourseCount)/\(model.currentCourses.count)", label: "已出分课程")
            Divider().frame(height: 28)
            summaryMetric(value: "\(totalGradedItems)", label: "已评分项目")
            Divider().frame(height: 28)
            summaryMetric(
                value: model.lastUpdated.map { SBDate.relative($0) } ?? "—",
                label: "最近同步",
                compactValue: true
            )
            Spacer(minLength: 0)
        }
        .cardSurface(padding: 16, radius: 18)
        .accessibilityElement(children: .combine)
    }

    private func summaryMetric(value: String, label: String, compactValue: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(compactValue ? .subheadline.weight(.semibold) : .title3.bold())
                .monospacedDigit()
                .foregroundStyle(.primary)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
        }
    }
}

struct GradeOverviewCard: View {
    let course: Course
    @Environment(AppModel.self) private var model

    private var grade: CourseGrade? { model.grades[course.id] }
    private var isLoading: Bool { model.gradesLoading.contains(course.id) }
    private var loadError: String? { model.gradeErrors[course.id] }

    var body: some View {
        HStack(spacing: 13) {
            CourseGlyph(course: course, size: 44)

            VStack(alignment: .leading, spacing: 6) {
                Text(course.title)
                    .font(Theme.Typography.rowTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if let grade, !grade.items.isEmpty {
                    HStack(spacing: 9) {
                        ProgressView(value: min(1, max(0, grade.progress ?? 0)))
                            .tint(Theme.accent)
                            .frame(width: 72)
                            .accessibilityHidden(true)
                        Text("\(grade.gradedItems.count)/\(grade.items.count) 项")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                            .fixedSize()
                    }
                } else if isLoading {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text("正在同步成绩…")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                } else if loadError != nil {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption2)
                            .foregroundStyle(Theme.warning)
                        Text("成绩加载失败")
                            .font(.caption2)
                            .foregroundStyle(Theme.warning)
                    }
                } else {
                    Text(grade == nil ? "暂无成绩数据" : "老师尚未发布成绩")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 1) {
                if let score = grade?.displayScore, score.isFinite {
                    Text(SBFormat.score(score))
                        .font(.title2.bold())
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    if let possible = grade?.displayPossible, possible.isFinite, possible > 0 {
                        Text("/ \(SBFormat.score(possible))")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .monospacedDigit()
                    }
                } else {
                    Text("—")
                        .font(.title2.bold())
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(minWidth: 56, alignment: .trailing)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .cardSurface(padding: 12, radius: 14, style: .flat)
        .hoverCard(radius: 14, scale: 1.008)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(.snappy(duration: 0.2), value: grade?.fetchedAt)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        if let grade, let score = grade.displayScore, score.isFinite {
            let possible = grade.displayPossible.isFinite && grade.displayPossible > 0
                ? "，满分 \(SBFormat.score(grade.displayPossible))"
                : ""
            return "\(course.title)，已评分 \(grade.gradedItems.count) / \(grade.items.count) 项，当前 \(SBFormat.score(score)) 分\(possible)"
        }
        if loadError != nil {
            return "\(course.title)，成绩加载失败"
        }
        if isLoading {
            return "\(course.title)，正在同步成绩"
        }
        return "\(course.title)，暂无已发布成绩"
    }
}
