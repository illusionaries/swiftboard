import SwiftUI
import SwiftBoardKit

struct CourseGradesSection: View {
    let course: Course
    var refreshTrigger: Int = 0
    @Environment(AppModel.self) private var model

    @State private var grade: CourseGrade?
    @State private var isLoading = false
    @ScaledMetric(relativeTo: .title3) private var ringSize: CGFloat = 82

    private var errorMessage: String? {
        model.gradeErrors[course.id]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "成绩",
                subtitle: grade.map { "\($0.items.count) 项成绩" },
                actionTitle: "刷新",
                showsChevron: false,
                isLoading: isLoading && grade != nil,
                action: { Task { await load(force: true) } }
            )

            if isLoading && grade == nil {
                LoadingRows(count: 3)
            } else if let errorMessage, grade == nil {
                ErrorBanner(message: errorMessage) {
                    Task { await load(force: true) }
                }
            } else if let grade, !grade.items.isEmpty {
                if let errorMessage {
                    ErrorBanner(message: "刷新失败（显示上次缓存）：\(errorMessage)") {
                        Task { await load(force: true) }
                    }
                }
                summary(grade)
                itemsList(grade)
                Text("成绩以教学网为准。部分项目可能尚未发布。")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 2)
            } else {
                EmptyStateView(
                    symbol: "chart.bar.doc.horizontal",
                    title: "暂无成绩",
                    message: "老师还没有发布这门课程的成绩。"
                )
            }
        }
        .task(id: course.id) {
            grade = nil
            await load(force: false)
        }
        .onChange(of: refreshTrigger) { _, _ in
            Task { await load(force: true) }
        }
    }

    private func summary(_ grade: CourseGrade) -> some View {
        let clampedProgress = min(1, max(0, grade.progress ?? 0))
        return HStack(spacing: 20) {
            ZStack {
                Circle()
                    .stroke(Theme.subtleFill, lineWidth: 9)
                Circle()
                    .trim(from: 0, to: clampedProgress)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.45), value: clampedProgress)
                VStack(spacing: 1) {
                    Text(percentText(grade.progress))
                        .font(.headline.bold())
                        .monospacedDigit()
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)
                    Text("得分率")
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 6)
            }
            .frame(width: ringSize, height: ringSize)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("得分率 \(percentText(grade.progress))")

            VStack(alignment: .leading, spacing: 4) {
                Text(grade.hasReleasedTotal ? "已发布成绩" : "已获得分数")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(grade.displayScore.map(SBFormat.score) ?? "—")
                        .font(.largeTitle.bold())
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if grade.displayPossible.isFinite, grade.displayPossible > 0 {
                        Text("/ \(SBFormat.score(grade.displayPossible))")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.muted)
                            .monospacedDigit()
                    }
                }
                Text("已评分 \(grade.gradedItems.count) 项 · 共 \(grade.items.count) 项")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .cardSurface(padding: 16, radius: 14)
        .accessibilityElement(children: .combine)
    }

    private func itemsList(_ grade: CourseGrade) -> some View {
        VStack(spacing: 0) {
            ForEach(grade.items) { item in
                VStack(spacing: 0) {
                    if let contentID = item.column.contentID {
                        NavigationLink(value: AppRoute.gradeContent(courseID: course.id, contentID: contentID)) {
                            gradeItemRow(item)
                        }
                        .buttonStyle(.plain)
                    } else {
                        gradeItemRow(item)
                    }

                    if item.id != grade.items.last?.id {
                        Divider().padding(.leading, 14)
                    }
                }
            }
        }
        .cardSurface(padding: 0, radius: 14)
    }

    private func gradeItemRow(_ item: GradeItem) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(Theme.Typography.rowTitle)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let due = item.column.dueDate {
                    Text("截止 \(SBDate.dateTime(due))")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            Spacer(minLength: 6)

            if item.isGraded {
                HStack(spacing: 10) {
                    if item.possible > 0 {
                        let progress = ratio(item)
                        ZStack {
                            Circle()
                                .stroke(Theme.subtleFill, lineWidth: 3)
                            Circle()
                                .trim(from: 0, to: progress)
                                .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 24, height: 24)
                        .accessibilityHidden(true)
                    }

                    VStack(alignment: .trailing, spacing: 1) {
                        Text(item.score.map(SBFormat.score) ?? item.text ?? "—")
                            .font(.headline.bold())
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                        if item.possible.isFinite, item.possible > 0 {
                            Text("/ \(SBFormat.score(item.possible))")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                                .monospacedDigit()
                        }
                    }
                    .frame(minWidth: 44, alignment: .trailing)
                }
            } else {
                statusChip(item)
            }

            if item.column.contentID != nil {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(rowAccessibilityLabel(item))
    }

    private func rowAccessibilityLabel(_ item: GradeItem) -> String {
        if item.isGraded {
            let scoreText = item.score.map(SBFormat.score) ?? item.text ?? "已评分"
            let possibleText = item.possible > 0 ? "，满分 \(SBFormat.score(item.possible))" : ""
            return "\(item.name)，\(scoreText) 分\(possibleText)"
        }
        return "\(item.name)，\(statusText(item))"
    }

    private func statusText(_ item: GradeItem) -> String {
        if item.isExempt { return "免修" }
        if item.isPending { return "待评分" }
        if item.isGraded { return "已评分" }
        if item.column.gradesReleased { return "未提交" }
        return "未发布"
    }

    private func statusChip(_ item: GradeItem) -> some View {
        let tint: Color
        if item.isExempt {
            tint = Theme.muted
        } else if item.isPending {
            tint = Theme.warning
        } else if item.isGraded {
            tint = Theme.success
        } else {
            tint = Theme.muted
        }
        return Chip(text: statusText(item), tint: tint)
    }

    private func ratio(_ item: GradeItem) -> Double {
        guard item.possible > 0, let score = item.score, score.isFinite else { return 0 }
        return min(1, max(0, score / item.possible))
    }

    private func percentText(_ progress: Double?) -> String {
        guard let progress, progress.isFinite else { return "—" }
        return "\(Int((progress * 100).rounded()))%"
    }

    private func load(force: Bool = false) async {
        if !force, grade != nil { return }
        isLoading = true
        defer { isLoading = false }
        grade = await model.grade(for: course, force: force)
    }
}
