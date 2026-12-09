import SwiftUI
import SwiftBoardKit
import QuickLook
#if os(macOS)
import QuickLookUI
import AppKit
#endif

struct AssignmentHeader: View {
    let course: Course
    let content: CourseContent
    var extraChipText: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CourseGlyph(course: course, size: 42)
            VStack(alignment: .leading, spacing: 5) {
                Text(content.title)
                    .font(Theme.Typography.screenTitle)
                    .lineLimit(3)
                Text(course.title)
                    .font(.caption)
                    .foregroundStyle(Theme.courseColor(course.colorIndex))
                    .lineLimit(1)
                FlowLayout(spacing: 6, lineSpacing: 6) {
                    if let due = content.dueDate {
                        DueChip(dueDate: due, showExactTime: true)
                    }
                    if let points = content.possiblePoints, points > 0 {
                        Chip(text: "\(SBFormat.score(points)) 分", tint: Theme.accent)
                    }
                    if let limit = content.attemptLimit {
                        if limit == 0 {
                            Chip(text: "不限次数", tint: Theme.muted)
                        } else {
                            Chip(text: limit == 1 ? "仅一次提交" : "最多 \(limit) 次", tint: Theme.accent)
                        }
                    }
                    if let extraChipText {
                        Chip(text: extraChipText, tint: Theme.info)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct AssignmentHistoryView: View {
    let course: Course
    let content: CourseContent

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var attempts: [AssignmentAttempt]?
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var downloadingFileID: String?
    @State private var previewURL: URL?
    @State private var downloadError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .top, spacing: 12) {
                        AssignmentHeader(
                            course: course,
                            content: content,
                            extraChipText: attemptUsageLabel
                        )
                        Button {
                            Task { await load(force: true) }
                        } label: {
                            Group {
                                if isLoading {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.muted)
                                }
                            }
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoading)
                        .help("刷新提交记录")
                        .accessibilityLabel("刷新提交记录")
                    }

                    if let downloadError {
                        ErrorBanner(message: downloadError)
                    }

                    if isLoading && attempts == nil {
                        LoadingRows(count: 3)
                    } else if let loadError {
                        ErrorBanner(message: loadError) {
                            Task { await load(force: true) }
                        }
                    } else if let attempts, attempts.isEmpty {
                        EmptyStateView(
                            symbol: "tray",
                            title: "还没有提交记录",
                            message: "提交作业后，上传的文件和老师的反馈会显示在这里。通过外部工具提交的作业可能不显示。"
                        )
                    } else if let attempts {
                        let ordered = Array(attempts.reversed())
                        ForEach(Array(ordered.enumerated()), id: \.element.id) { index, attempt in
                            AttemptHistoryCard(
                                attempt: attempt,
                                number: attempts.count - index,
                                possiblePoints: content.possiblePoints,
                                expandFeedbackByDefault: index == 0 && attempt.hasFeedback,
                                downloadingFileID: downloadingFileID,
                                onPreview: { preview($0) }
                            )
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.canvas)
            .refreshable { await load(force: true) }
            .navigationTitle("提交记录")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .task { await load() }
        .quickLookPreview($previewURL)
        #if os(macOS)
        .frame(minWidth: 600, minHeight: 600)
        #endif
    }

    private var attemptUsageLabel: String? {
        guard let count = attempts?.count, count > 0 else { return nil }
        if let limit = content.attemptLimit, limit > 0 {
            return "已用 \(count)/\(limit) 次"
        }
        return "已提交 \(count) 次"
    }

    private func preview(_ file: AssignmentSubmittedFile) {
        guard downloadingFileID == nil else { return }
        downloadingFileID = file.id
        downloadError = nil
        Task {
            do {
                let directory = FileManager.default.temporaryDirectory
                    .appendingPathComponent("SwiftBoardSubmitted", isDirectory: true)
                    .appendingPathComponent(UUID().uuidString, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let destination = directory.appendingPathComponent(sanitize(file.name))
                try await model.client.blackboard.downloadFile(from: file.url, to: destination)
                previewURL = destination
            } catch {
                if let api = error as? APIError, case .notAuthenticated = api {
                    model.expireSession()
                }
                downloadError = error.localizedDescription
            }
            downloadingFileID = nil
        }
    }

    private func load(force: Bool = false) async {
        if !force, attempts != nil { return }
        isLoading = true
        loadError = nil
        defer { isLoading = false }

        do {
            var columnID = content.gradeColumnID
            if columnID == nil {
                let columns = try await model.client.blackboard.gradeColumns(courseID: content.courseID)
                columnID = columns.first(where: { $0.contentID == content.id })?.id
            }
            guard let columnID else {
                loadError = "无法定位这项作业的成绩项，暂时不能读取提交记录。"
                return
            }
            let fetched = try await model.client.blackboard.assignments.history(
                courseID: content.courseID,
                contentID: content.id,
                columnID: columnID
            )
            withAnimation(.snappy(duration: 0.2)) {
                attempts = fetched
            }
            #if DEBUG
            if ProcessInfo.processInfo.environment["SWIFTBOARD_HISTORY_PREVIEW"] == "1",
               previewURL == nil,
               let firstFile = attempts?.first?.files.first {
                preview(firstFile)
            }
            #endif
        } catch is CancellationError {
            // Ignore SwiftUI task cancellation on view updates.
        } catch let api as APIError where api.isCancellation {
            // Ignore URLSession cancellation.
        } catch {
            if let api = error as? APIError, case .notAuthenticated = api {
                model.expireSession()
            }
            if attempts == nil {
                loadError = error.localizedDescription
            }
        }
    }

    private func sanitize(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "submission" : String(cleaned.prefix(160))
    }
}

private struct AttemptHistoryCard: View {
    let attempt: AssignmentAttempt
    let number: Int
    let possiblePoints: Double?
    let downloadingFileID: String?
    let onPreview: (AssignmentSubmittedFile) -> Void

    @State private var feedbackExpanded: Bool

    init(
        attempt: AssignmentAttempt,
        number: Int,
        possiblePoints: Double?,
        expandFeedbackByDefault: Bool,
        downloadingFileID: String?,
        onPreview: @escaping (AssignmentSubmittedFile) -> Void
    ) {
        self.attempt = attempt
        self.number = number
        self.possiblePoints = possiblePoints
        self.downloadingFileID = downloadingFileID
        self.onPreview = onPreview
        _feedbackExpanded = State(initialValue: expandFeedbackByDefault)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("第 \(number) 次提交")
                            .font(Theme.Typography.rowTitle)
                        if attempt.score == nil {
                            statusChip
                        }
                    }
                    HStack(spacing: 9) {
                        if let submittedAt = attempt.submittedAt {
                            Label("\(SBDate.fullDate(submittedAt)) \(SBDate.time(submittedAt))", systemImage: "clock")
                        } else {
                            Label("提交时间未知", systemImage: "clock")
                        }
                        if let size = attempt.submissionSize, size > 0 {
                            Text(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                }

                Spacer(minLength: 4)

                if let score = attempt.score {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(SBFormat.score(score))
                            .font(.title3.bold())
                            .monospacedDigit()
                            .foregroundStyle(Theme.accent)
                        if let possible = possiblePoints, possible > 0 {
                            Text("/ \(SBFormat.score(possible))")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .accessibilityElement(children: .combine)

            if attempt.files.isEmpty {
                Text("没有找到提交文件，可能通过其他方式提交。")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            } else {
                VStack(spacing: 8) {
                    ForEach(attempt.files) { file in
                        fileRow(file)
                    }
                }
            }

            if attempt.hasFeedback, let feedback = attempt.feedbackHTML {
                DisclosureGroup(isExpanded: $feedbackExpanded) {
                    Text(feedback.htmlToPlainText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Label("教师反馈", systemImage: "text.bubble")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
                .tint(Theme.accent)
            }
        }
        .cardSurface(padding: 16, radius: 18)
    }

    private func fileRow(_ file: AssignmentSubmittedFile) -> some View {
        let info = fileSymbol(for: file.name)
        let isDownloading = downloadingFileID == file.id
        return Button {
            onPreview(file)
        } label: {
            HStack(spacing: 10) {
                IconTile(symbol: info.0, tint: info.1, size: 32)
                Text(file.name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                if isDownloading {
                    ProgressView().controlSize(.mini)
                } else {
                    Label("预览", systemImage: "eye")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Theme.accent)
                }
            }
            .padding(10)
            .frame(minHeight: 44)
            .background(Theme.field.opacity(0.7), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(downloadingFileID != nil)
    }

    private var statusChip: some View {
        let (text, tint): (String, Color) = {
            switch attempt.status {
            case "Completed":
                return ("已评分", Theme.success)
            case "NeedsGrading":
                return ("待评分", Theme.warning)
            case "InProgress":
                return ("进行中", Theme.info)
            case "NotAttempted":
                return ("未提交", Theme.muted)
            default:
                return ("已提交", Theme.info)
            }
        }()
        return Chip(text: text, tint: tint)
    }
}
