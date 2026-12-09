import SwiftUI
import SwiftBoardKit
#if os(macOS)
import AppKit
#endif

struct ContentDetailView: View {
    let course: Course
    let content: CourseContent

    @Environment(AppModel.self) private var model
    @Environment(DownloadCenter.self) private var downloads
    @Environment(\.openURL) private var openURL
    @State private var activeSheet: ActiveSheet?
    @State private var assignmentAttachments: [AssignmentAttachment]?
    @State private var attachmentsLoading = false
    @State private var attachmentsError: String?
    @State private var contentFiles: [ContentFile] = []
    @State private var attemptsSummary: [AssignmentAttempt]?
    @State private var childrenRefreshNonce = 0

    private enum ActiveSheet: String, Identifiable {
        case submit
        case history

        var id: String { rawValue }
    }

    var body: some View {
        Group {
            if content.isContainer {
                containerBody
            } else {
                unifiedDetailBody
            }
        }
        .background(Theme.canvas)
        .navigationTitle(content.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: content.id) {
            await loadSupplementalData()
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["SWIFTBOARD_HISTORY"] == "1", activeSheet == nil {
                activeSheet = .history
            }
            if ProcessInfo.processInfo.environment["SWIFTBOARD_SUBMIT"] == "1", activeSheet == nil {
                activeSheet = .submit
            }
        }
        #endif
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .submit:
                AssignmentSubmissionView(course: course, content: content) {
                    model.assignmentSubmitted(courseID: course.id)
                    Task { await loadAttemptsSummary() }
                }
                .environment(model)
                .environment(downloads)
            case .history:
                AssignmentHistoryView(course: course, content: content)
                    .environment(model)
                    .environment(downloads)
            }
        }
    }

    // MARK: - Layouts

    /// Unified single-scroll layout for assignments, documents, files, and links.
    /// Avoids cramped non-scrolling split panes when attachments or Dynamic Type are large.
    private var unifiedDetailBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                headerCard

                if content.kind == .assignment, let summary = attemptsSummary {
                    assignmentStatusCard(summary)
                }

                actions

                if attachmentsLoading && assignmentAttachments == nil {
                    LoadingRows(count: 1)
                } else if let attachmentsError, !reachedAttemptLimit {
                    ErrorBanner(message: "附件加载失败：\(attachmentsError)") {
                        Task { await loadAssignmentAttachments() }
                    }
                } else if let assignmentAttachments, !assignmentAttachments.isEmpty {
                    AssignmentAttachmentsView(
                        attachments: assignmentAttachments,
                        course: course,
                        showsFooter: contentFileAttachments.isEmpty
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                contentFilesSection

                if content.hasBody {
                    HTMLView(html: content.bodyHTML, autoSize: true, minHeight: 56)
                        .cardSurface(padding: 0, radius: 14)
                } else {
                    metadataCard
                    if content.kind != .assignment {
                        HStack {
                            Button {
                                openURL(pageURL)
                            } label: {
                                Label("在教学网中打开", systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(SecondaryActionButtonStyle(compact: true))
                            .foregroundStyle(Theme.accent)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 14)
            .padding(.bottom, 36)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            await loadSupplementalData()
        }
    }

    private var containerBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                headerCard
                if content.hasBody {
                    HTMLView(html: content.bodyHTML, autoSize: true, minHeight: 56)
                        .cardSurface(padding: 0, radius: 14)
                }
                ContentChildrenList(
                    course: course,
                    parentID: content.id,
                    refreshTrigger: childrenRefreshNonce
                )
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 14)
            .padding(.bottom, 36)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .refreshable {
            childrenRefreshNonce += 1
        }
    }

    // MARK: - Supplemental loading

    private func loadSupplementalData() async {
        async let a: Void = loadAssignmentAttachments()
        async let b: Void = loadContentFiles()
        async let c: Void = loadAttemptsSummary()
        _ = await (a, b, c)
    }

    private var contentFileAttachments: [AssignmentAttachment] {
        contentFiles.compactMap { file in
            guard let url = file.url else { return nil }
            return AssignmentAttachment(name: file.name, url: url)
        }
    }

    @ViewBuilder
    private var contentFilesSection: some View {
        if !contentFileAttachments.isEmpty {
            AssignmentAttachmentsView(
                attachments: contentFileAttachments,
                course: course,
                title: "课件 / 附件"
            )
        }
    }

    private func loadContentFiles() async {
        guard content.kind == .document, let folderID = content.parentID else { return }
        contentFiles = []
        guard let attachments = try? await model.client.blackboard.contentAttachments(
            courseID: content.courseID,
            folderID: folderID
        ) else { return }
        withAnimation(.easeOut(duration: 0.2)) {
            contentFiles = attachments[content.id] ?? []
        }
    }

    private func loadAssignmentAttachments() async {
        guard content.kind == .assignment else { return }
        attachmentsLoading = true
        attachmentsError = nil
        defer { attachmentsLoading = false }
        do {
            let form = try await model.client.blackboard.assignments.uploadForm(
                courseID: content.courseID,
                contentID: content.id
            )
            withAnimation(.easeOut(duration: 0.2)) {
                assignmentAttachments = form.attachments
            }
            #if DEBUG
            if ProcessInfo.processInfo.environment["SWIFTBOARD_ATTACHMENT_PREVIEW"] == "1",
               let first = form.attachments.first {
                downloads.preview(first, course: course, api: model.client.blackboard)
            }
            #endif
        } catch {
            if !error.isRequestCancellation {
                attachmentsError = error.localizedDescription
            }
        }
    }

    private func loadAttemptsSummary() async {
        guard content.kind == .assignment else { return }
        var columnID = content.gradeColumnID
        if columnID == nil {
            let columns = try? await model.client.blackboard.gradeColumns(courseID: content.courseID)
            columnID = columns?.first(where: { $0.contentID == content.id })?.id
        }
        guard let columnID else { return }
        if let fetched = try? await model.client.blackboard.assignments.history(
            courseID: content.courseID,
            contentID: content.id,
            columnID: columnID
        ) {
            withAnimation(.easeOut(duration: 0.2)) {
                attemptsSummary = fetched
            }
        }
    }

    // MARK: - Header & Status

    private var headerCard: some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(symbol: symbol, tint: tint, size: 48)

            VStack(alignment: .leading, spacing: 6) {
                Text(content.title)
                    .font(Theme.Typography.screenTitle)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    Text(course.title)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .accessibilityHidden(true)
                    Text(kindLabel)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }

                FlowLayout(spacing: 6, lineSpacing: 6) {
                    if let due = content.dueDate {
                        DueChip(dueDate: due, showExactTime: true)
                    }
                    if let points = content.possiblePoints, points > 0 {
                        Chip(text: "\(SBFormat.score(points)) 分", tint: Theme.accent)
                    }
                    if content.kind == .assignment, let limit = content.attemptLimit {
                        if limit == 0 {
                            Chip(text: "不限次数", tint: Theme.muted)
                        } else {
                            Chip(text: limit == 1 ? "仅一次提交" : "最多 \(limit) 次", tint: Theme.accent)
                        }
                    }
                    if let file = content.file {
                        Chip(text: fileExtension(file.name), tint: Theme.muted)
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .cardSurface(padding: 16, radius: 18)
        .accessibilityElement(children: .combine)
    }

    private var reachedAttemptLimit: Bool {
        guard let limit = content.attemptLimit, limit > 0, let count = attemptsSummary?.count else {
            return false
        }
        return count >= limit
    }

    private func assignmentStatusCard(_ attempts: [AssignmentAttempt]) -> some View {
        let latest = attempts.last
        let count = attempts.count
        let limit = content.attemptLimit ?? 0

        let (symbol, statusTitle, detail, tint): (String, String, String, Color) = {
            if count == 0 {
                return ("circle.dashed", "尚未提交", limit > 0 ? "最多可提交 \(limit) 次" : "点击下方按钮提交作业", Theme.muted)
            }
            if let score = latest?.score {
                let possible = content.possiblePoints.flatMap { $0 > 0 ? " / \(SBFormat.score($0))" : nil } ?? ""
                let usage = limit > 0 ? "已提交 \(count)/\(limit) 次" : "已提交 \(count) 次"
                return ("checkmark.seal.fill", "\(SBFormat.score(score))\(possible) 分", usage, Theme.success)
            }
            let usage = limit > 0 ? "已提交 \(count)/\(limit) 次 · 等待评分" : "已提交 \(count) 次 · 等待评分"
            return ("checkmark.circle.fill", "已提交", usage, Theme.info)
        }()

        return HStack(spacing: 12) {
            IconTile(symbol: symbol, tint: tint, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 4)
            if count > 0 {
                Button("查看记录") {
                    activeSheet = .history
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .buttonStyle(.plain)
            }
        }
        .cardSurface(padding: 14, radius: 16, style: .flat)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    @ViewBuilder
    private var actions: some View {
        if let file = content.file {
            let state = downloads.state(for: content)
            let isDownloading = state?.isDownloading == true
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        downloads.preview(content, course: course, api: model.client.blackboard)
                    } label: {
                        Label(isDownloading ? "正在下载…" : "预览文件", systemImage: "eye")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryActionButtonStyle())
                    .disabled(isDownloading)

                    if let url = file.url {
                        Button {
                            openURL(url)
                        } label: {
                            Label("浏览器", systemImage: "safari")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryActionButtonStyle())
                    }
                }

                if let state, state.isDownloading {
                    VStack(spacing: 6) {
                        ProgressView(value: state.progress)
                            .tint(Theme.accent)
                        HStack {
                            Text("正在下载 \(file.name)")
                                .lineLimit(1)
                            Spacer()
                            Text("\(Int(state.progress * 100))%")
                                .monospacedDigit()
                            Button("取消") {
                                downloads.cancel(content)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.accent)
                        }
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                    }
                    .padding(.top, 2)
                } else if let state, let error = state.error {
                    ErrorBanner(message: error) {
                        downloads.preview(content, course: course, api: model.client.blackboard)
                    }
                } else if let url = downloads.existingFile(for: content, course: course) {
                    HStack(spacing: 12) {
                        ShareLink(item: url) {
                            Label("分享 / 保存", systemImage: "square.and.arrow.up")
                                .font(.caption.weight(.medium))
                        }
                        .foregroundStyle(Theme.accent)

                        #if os(macOS)
                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        } label: {
                            Label("在 Finder 中显示", systemImage: "folder")
                                .font(.caption.weight(.medium))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.muted)
                        #endif

                        Spacer()
                        Text("已下载")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 4)
                }
            }
        } else if content.kind == .assignment {
            let hasSubmitted = (attemptsSummary?.count ?? 0) > 0
            FlowLayout(spacing: 8, lineSpacing: 8) {
                if !reachedAttemptLimit {
                    Button {
                        activeSheet = .submit
                    } label: {
                        Label(
                            hasSubmitted ? "再次提交" : "提交作业",
                            systemImage: "paperplane.fill"
                        )
                    }
                    .buttonStyle(PrimaryActionButtonStyle(compact: true))
                }

                Button {
                    activeSheet = .history
                } label: {
                    Label("提交记录", systemImage: "clock.arrow.circlepath")
                }
                .buttonStyle(SecondaryActionButtonStyle(compact: true))

                Button {
                    openURL(pageURL)
                } label: {
                    Label("在教学网打开", systemImage: "safari")
                }
                .buttonStyle(SecondaryActionButtonStyle(compact: true))
            }
        } else if let url = content.externalURL, content.kind == .link {
            HStack {
                Button {
                    openURL(url)
                } label: {
                    Label("打开链接", systemImage: "link")
                }
                .buttonStyle(PrimaryActionButtonStyle(compact: true))
                Spacer(minLength: 0)
            }
        }
    }

    private var metadataCard: some View {
        VStack(spacing: 0) {
            metaRow("类型", kindLabel)
            if let file = content.file {
                Divider().padding(.leading, 16)
                metaRow("文件名", file.name)
                Divider().padding(.leading, 16)
                metaRow("格式", fileExtension(file.name).uppercased())
            }
            if let due = content.dueDate {
                Divider().padding(.leading, 16)
                metaRow("截止时间", "\(SBDate.fullDate(due)) \(SBDate.time(due))")
            }
            if let points = content.possiblePoints, points > 0 {
                Divider().padding(.leading, 16)
                metaRow("分值", "\(SBFormat.score(points)) 分")
            }
            if let external = content.externalURL, content.kind == .link {
                Divider().padding(.leading, 16)
                metaRow("链接", external.absoluteString)
            }
        }
        .cardSurface(padding: 0, radius: 16)
    }

    private func metaRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(.caption)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Helpers

    private var pageURL: URL {
        if content.kind == .link, let url = content.externalURL { return url }
        return model.client.blackboard.contentPageURL(course: course, content: content)
    }

    private var symbolAndTint: (String, Color) {
        if content.kind == .file, let name = content.file?.name {
            return fileSymbol(for: name)
        }
        return (content.kind.symbol, content.kind.tint)
    }

    private var symbol: String { symbolAndTint.0 }
    private var tint: Color { symbolAndTint.1 }

    private var kindLabel: String {
        switch content.kind {
        case .folder: "文件夹"
        case .file: "文件"
        case .document: "课程页面"
        case .assignment: "作业"
        case .test: "在线测试"
        case .link: "外部链接"
        case .lesson: "课程单元"
        case .discussion: "讨论板"
        case .other: "内容"
        }
    }

    private func fileExtension(_ name: String) -> String {
        let ext = (name as NSString).pathExtension
        return ext.isEmpty ? "文件" : ext.uppercased()
    }
}

struct ContentChildrenList: View {
    let course: Course
    let parentID: String
    var refreshTrigger: Int = 0

    @Environment(AppModel.self) private var model
    @State private var items: [CourseContent] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: "文件夹内容",
                subtitle: items.isEmpty ? nil : "\(items.count) 项",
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
                    symbol: "folder",
                    title: "文件夹是空的",
                    message: "老师还没有在这里放入内容。"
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
        .task(id: parentID) { await load() }
        .onChange(of: refreshTrigger) { _, _ in
            Task { await load(force: true) }
        }
    }

    private func load(force: Bool = false) async {
        if !force, !items.isEmpty { return }
        isLoading = true
        defer { isLoading = false }
        do {
            items = try await model.contents(courseID: course.id, parentID: parentID, force: force)
            errorMessage = nil
        } catch {
            if !error.isRequestCancellation {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct ContentByIDView: View {
    let courseID: String
    let contentID: String

    @Environment(AppModel.self) private var model
    @State private var content: CourseContent?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let content, let course = model.course(id: courseID) {
                ContentDetailView(course: course, content: content)
            } else if let errorMessage {
                EmptyStateView(
                    symbol: "exclamationmark.triangle",
                    title: "无法加载这项内容",
                    message: errorMessage,
                    actionTitle: "重试"
                ) {
                    Task { await load(force: true) }
                }
                .padding(24)
            } else {
                ScrollView {
                    LoadingRows(count: 4)
                        .padding(20)
                }
            }
        }
        .background(Theme.canvas)
        .navigationTitle(content?.title ?? "加载中")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await load() }
    }

    private func load(force: Bool = false) async {
        if !force, content != nil { return }
        errorMessage = nil
        do {
            content = try await model.client.blackboard.content(courseID: courseID, contentID: contentID)
        } catch {
            if error.isRequestCancellation { return }
            if let api = error as? APIError, case .notAuthenticated = api {
                model.expireSession()
            }
            errorMessage = error.localizedDescription
        }
    }
}
