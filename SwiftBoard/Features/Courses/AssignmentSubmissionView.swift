import SwiftUI
import SwiftBoardKit
import UniformTypeIdentifiers
import QuickLook
#if os(macOS)
import QuickLookUI
#endif
#if os(iOS)
import VisionKit
#endif

struct AssignmentSubmissionView: View {
    let course: Course
    let content: CourseContent
    var onSubmitted: () -> Void = {}

    @Environment(AppModel.self) private var model
    @Environment(DownloadCenter.self) private var downloads
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var form: AssignmentUploadForm?
    @State private var isLoadingForm = true
    @State private var loadError: String?
    @State private var selectedFile: SelectedUploadFile?
    @State private var showFileImporter = false
    @State private var isDropTargeted = false
    @State private var comment = ""
    @State private var instructionsExpanded = false
    @State private var isSubmitting = false
    @State private var showConfirmation = false
    @State private var receipt: AssignmentSubmissionReceipt?
    @State private var submittedAt: Date?
    @State private var submissionError: String?
    @State private var importError: String?
    @State private var showScanner = false
    @State private var isGeneratingPDF = false
    @State private var pendingScanURL: URL?
    @State private var pendingScanInfo: String?
    @State private var scanFileName = "扫描文稿.pdf"
    @State private var showScanNamePrompt = false
    @State private var shouldPromptScanNameOnDismiss = false
    @State private var attempts: [AssignmentAttempt] = []
    @State private var attemptsChecked = false
    @State private var isCheckingAttempts = false
    @State private var showHistory = false
    @State private var previewURL: URL?
    @State private var showRenameSheet = false
    @State private var renameDraft = ""

    private struct SelectedUploadFile: Identifiable {
        let id = UUID()
        let name: String
        let url: URL
        let size: Int64
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    AssignmentHeader(
                        course: course,
                        content: content,
                        extraChipText: form.flatMap { $0.existingFileCount > 0 ? "已有 \($0.existingFileCount) 个文件" : nil }
                    )

                    if let receipt {
                        resultCard(receipt)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    } else if isCheckingAttempts {
                        checkingAttemptsCard
                    } else if hasReachedAttemptLimit {
                        attemptLimitReachedCard
                    } else {
                        formContent
                    }
                }
                .padding(20)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("提交作业")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .disabled(isSubmitting)
                }
            }
        }
        .sensoryFeedback(.success, trigger: receipt != nil)
        .sensoryFeedback(.error, trigger: submissionError)
        .task { await loadForm() }
        .task { await checkAttempts() }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false,
            onCompletion: handleImport
        )
        #if os(iOS)
        .sheet(isPresented: $showScanNamePrompt) {
            FileNameSheet(
                title: "命名扫描文件",
                headline: "给扫描的 PDF 起一个文件名",
                subtitle: pendingScanInfo.map { "\($0) · 扩展名会自动补全为 .pdf。" } ?? "提交前可以修改；扩展名会自动补全为 .pdf。",
                placeholder: "扫描文稿.pdf",
                name: $scanFileName,
                onSave: finalizeScannedPDF,
                onCancel: cancelPendingScan
            )
        }
        .fullScreenCover(isPresented: $showScanner, onDismiss: {
            if shouldPromptScanNameOnDismiss, pendingScanURL != nil {
                shouldPromptScanNameOnDismiss = false
                showScanNamePrompt = true
            }
        }) {
            DocumentScannerView(
                onFinish: handleScan,
                onCancel: { showScanner = false },
                onError: { error in
                    showScanner = false
                    importError = "扫描失败：\(error.localizedDescription)"
                }
            )
            .ignoresSafeArea()
        }
        #endif
        .alert("确认提交作业？", isPresented: $showConfirmation) {
            Button("提交") {
                submit()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(submissionConfirmationMessage)
        }
        .quickLookPreview($previewURL)
        .interactiveDismissDisabled(isSubmitting || isGeneratingPDF)
        .onDisappear(perform: cleanup)
        #if os(macOS)
        .frame(minWidth: 600, minHeight: 640)
        #endif
    }

    // MARK: - Content

    @ViewBuilder
    private var formContent: some View {
        if let loadError {
            ErrorBanner(message: "表单加载失败：\(loadError)") {
                Task { await loadForm() }
            }
        }

        if finiteAttemptLimit != nil {
            attemptLimitNotice
        }

        if let fullInstructions {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("作业说明")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if fullInstructions.count > 260 {
                        Button(instructionsExpanded ? "收起" : "展开完整说明") {
                            withAnimation(.snappy(duration: 0.2)) {
                                instructionsExpanded.toggle()
                            }
                        }
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                        .buttonStyle(.plain)
                    }
                }
                Text(fullInstructions)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(instructionsExpanded ? nil : 6)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(padding: 16, radius: 16)
        }

        if let form, !form.attachments.isEmpty {
            AssignmentAttachmentsView(attachments: form.attachments, course: course)
        }

        fileSection
        commentSection

        if let importError {
            ErrorBanner(message: importError)
        }

        if let submissionError {
            ErrorBanner(message: submissionError)
        }

        submitButton
    }

    private var finiteAttemptLimit: Int? {
        guard let limit = content.attemptLimit, limit > 0 else { return nil }
        return limit
    }

    private var hasReachedAttemptLimit: Bool {
        guard attemptsChecked, let limit = finiteAttemptLimit else { return false }
        return attempts.count >= limit
    }

    private var remainingAttempts: Int? {
        guard let limit = finiteAttemptLimit else { return nil }
        return max(0, limit - attempts.count)
    }

    private var submissionConfirmationMessage: String {
        let base = "将把「\(selectedFile?.name ?? "")」上传到「\(course.title)」。"
        guard let limit = finiteAttemptLimit else {
            return base + "提交后请在教学网核对提交记录。"
        }
        if limit == 1 {
            return base + "该作业只允许一次提交，提交后无法修改，请确认文件无误。"
        }
        if attemptsChecked {
            let afterSubmit = max(0, limit - attempts.count - 1)
            return base + "该作业最多可提交 \(limit) 次，你已提交 \(attempts.count) 次；本次提交后还剩 \(afterSubmit) 次。"
        }
        return base + "该作业最多可提交 \(limit) 次。"
    }

    private var checkingAttemptsCard: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text("正在检查提交次数…")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 16, radius: 16)
    }

    private var attemptLimitNotice: some View {
        let limit = finiteAttemptLimit ?? 1
        let isUrgent = limit == 1 || (attemptsChecked && (remainingAttempts ?? 2) <= 1)
        let detail: String
        if !attemptsChecked {
            detail = "该作业最多可提交 \(limit) 次，请在教学网确认已提交次数，避免超过上限。"
        } else if limit == 1 {
            detail = "该作业只允许提交一次，提交后不能修改或重新提交，请确认文件与留言无误。"
        } else if attempts.isEmpty {
            detail = "该作业最多可提交 \(limit) 次，你目前还没有提交记录。"
        } else {
            detail = "该作业最多可提交 \(limit) 次；你已提交 \(attempts.count) 次，还剩 \(remainingAttempts ?? 0) 次。"
        }

        return InfoCallout(
            symbol: isUrgent ? "exclamationmark.triangle.fill" : "info.circle.fill",
            message: detail,
            tint: isUrgent ? Theme.warning : Theme.info
        )
    }

    private var attemptLimitReachedCard: some View {
        let limit = finiteAttemptLimit ?? 1
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.accent)
                Text(limit == 1 ? "该作业只允许一次提交" : "已达到提交次数上限")
                    .font(.headline)
            }

            if limit > 1 {
                Text("该作业最多可提交 \(limit) 次，你已提交 \(attempts.count) 次。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if let latest = attempts.last, let submittedAt = latest.submittedAt {
                Text("你已于 \(SBDate.fullDate(submittedAt)) \(SBDate.time(submittedAt)) 提交。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if !attempts.isEmpty {
                Text("你已有 \(attempts.count) 次提交记录。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text(limit == 1
                 ? "为避免覆盖已提交内容，本 App 不会再次上传。如需修改，请联系任课老师。"
                 : "已达到本次作业的提交上限，本 App 不会再次上传。如需额外机会，请联系任课老师。")
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button("查看提交记录") {
                    showHistory = true
                }
                .buttonStyle(PrimaryActionButtonStyle(compact: true))

                Button("在教学网查看") {
                    openURL(model.client.blackboard.contentPageURL(course: course, content: content))
                }
                .buttonStyle(SecondaryActionButtonStyle(compact: true))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(padding: 18, radius: 16)
        .sheet(isPresented: $showHistory) {
            AssignmentHistoryView(course: course, content: content)
                .environment(model)
                .environment(downloads)
        }
    }

    private func checkAttempts() async {
        guard finiteAttemptLimit != nil, let columnID = content.gradeColumnID else { return }
        isCheckingAttempts = true
        defer { isCheckingAttempts = false }
        do {
            attempts = try await model.client.blackboard.assignments.history(
                courseID: content.courseID,
                contentID: content.id,
                columnID: columnID
            )
            attemptsChecked = true
        } catch {
            attemptsChecked = false
        }
    }

    private var fileSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("提交文件")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if isLoadingForm || isGeneratingPDF {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        if isGeneratingPDF {
                            Text("正在生成 PDF…")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
            }

            if let selectedFile {
                HStack(spacing: 12) {
                    let info = fileSymbol(for: selectedFile.name)
                    IconTile(symbol: info.0, tint: info.1, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selectedFile.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(2)
                        Text(byteCount(selectedFile.size))
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 6)

                    Button {
                        previewURL = selectedFile.url
                    } label: {
                        Image(systemName: "eye")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("预览文件")

                    Menu {
                        Button {
                            renameDraft = selectedFile.name
                            showRenameSheet = true
                        } label: {
                            Label("重命名文件", systemImage: "pencil")
                        }
                        Button {
                            previewURL = selectedFile.url
                        } label: {
                            Label("预览文件", systemImage: "eye")
                        }
                        Divider()
                        Button(role: .destructive) {
                            withAnimation(.snappy(duration: 0.2)) {
                                cleanupSelectedFile()
                            }
                        } label: {
                            Label("移除文件", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("更多文件操作")
                    .disabled(isSubmitting)
                }
                .padding(12)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                HStack(spacing: 18) {
                    Button("重新选择文件") { showFileImporter = true }
                    #if os(iOS)
                    if VNDocumentCameraViewController.isSupported {
                        Button("扫描文稿") { showScanner = true }
                    }
                    #endif
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.accent)
                .buttonStyle(.plain)
                .disabled(isSubmitting || loadError != nil)
            } else {
                Button {
                    showFileImporter = true
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: isDropTargeted ? "arrow.down.doc.fill" : "arrow.up.doc")
                            .font(.title2.weight(.light))
                            .foregroundStyle(Theme.accent)
                        Text(isDropTargeted ? "松开以添加文件" : "选择或拖入要提交的文件")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("PDF、Word、PPT、压缩包等格式均可")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .background(
                        isDropTargeted ? Theme.accent.opacity(0.08) : Theme.field.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                isDropTargeted ? Theme.accent : Theme.strokeStrong,
                                style: StrokeStyle(lineWidth: isDropTargeted ? 1.8 : 1, dash: [6, 4])
                            )
                    }
                    .animation(.easeOut(duration: 0.15), value: isDropTargeted)
                }
                .buttonStyle(.plain)
                .disabled(isSubmitting || loadError != nil)
                .dropDestination(for: URL.self) { items, _ in
                    guard let first = items.first, !isSubmitting, loadError == nil else { return false }
                    importFile(first)
                    return true
                } isTargeted: { targeted in
                    isDropTargeted = targeted
                }

                #if os(iOS)
                if VNDocumentCameraViewController.isSupported {
                    Button {
                        showScanner = true
                    } label: {
                        Label("扫描文稿", systemImage: "doc.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryActionButtonStyle())
                    .foregroundStyle(Theme.accent)
                    .disabled(isSubmitting || loadError != nil)
                }
                #endif
            }
        }
        .cardSurface(padding: 16, radius: 16)
        .sheet(isPresented: $showRenameSheet) {
            FileNameSheet(
                title: "重命名文件",
                headline: "修改上传到教学网的文件名",
                subtitle: "扩展名会自动保留；如果去掉扩展名，会沿用原文件的扩展名。",
                placeholder: "文件名",
                name: $renameDraft,
                onSave: applySelectedFileRename,
                onCancel: {}
            )
        }
    }

    private var commentSection: some View {
        let nearLimit = comment.count >= 900
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("给老师留言")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(comment.count)/1000")
                    .font(.caption2)
                    .foregroundStyle(nearLimit ? Theme.danger : Theme.muted)
                    .monospacedDigit()
            }
            ZStack(alignment: .topLeading) {
                if comment.isEmpty {
                    Text("可选，例如：这是第三次作业的最终版本。")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextEditor(text: $comment)
                    .font(.subheadline)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 76)
                    .padding(4)
                    .disabled(isSubmitting || loadError != nil)
                    .accessibilityLabel("给老师留言")
            }
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onChange(of: comment) { _, value in
                if value.count > 1000 {
                    comment = String(value.prefix(1000))
                }
            }
        }
        .cardSurface(padding: 16, radius: 16)
    }

    private var submitButton: some View {
        Button {
            showConfirmation = true
        } label: {
            HStack(spacing: 8) {
                if isSubmitting {
                    ProgressView().controlSize(.small).tint(.white)
                } else {
                    Image(systemName: "paperplane.fill")
                        .font(.subheadline.weight(.semibold))
                }
                Text(isSubmitting ? "正在提交…" : "提交作业")
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryActionButtonStyle())
        .disabled(!canSubmit)
        #if os(macOS)
        .keyboardShortcut(.defaultAction)
        #endif
    }

    private func resultCard(_ receipt: AssignmentSubmissionReceipt) -> some View {
        let success = receipt.outcome == .submitted
        let tint = success ? Theme.success : Theme.warning
        return VStack(spacing: 12) {
            Image(systemName: success ? "checkmark.circle.fill" : "info.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(success ? "作业已提交" : "提交请求已发送")
                .font(.title3.weight(.semibold))
            Text(receipt.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 3) {
                Text("文件：\(receipt.fileName)")
                    .lineLimit(2)
                if let submittedAt {
                    Text("时间：\(SBDate.fullDate(submittedAt)) \(SBDate.time(submittedAt))")
                }
            }
            .font(.caption)
            .foregroundStyle(Theme.muted)

            HStack(spacing: 10) {
                Button {
                    openURL(model.client.blackboard.contentPageURL(course: course, content: content))
                } label: {
                    Label("在教学网查看", systemImage: "safari")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryActionButtonStyle(compact: true))

                Button {
                    dismiss()
                } label: {
                    Text("完成")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryActionButtonStyle(compact: true))
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .cardSurface(padding: 22, radius: 20)
    }

    // MARK: - Data

    private var fullInstructions: String? {
        let text = content.bodyHTML.htmlToPlainText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { return text }
        let description = content.description.trimmingCharacters(in: .whitespacesAndNewlines)
        return description.isEmpty ? nil : description
    }

    private var canSubmit: Bool {
        selectedFile != nil && form != nil && !isSubmitting && !isGeneratingPDF && loadError == nil
    }

    private func byteCount(_ size: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    private func loadForm() async {
        guard form == nil else { return }
        isLoadingForm = true
        loadError = nil
        defer { isLoadingForm = false }
        do {
            form = try await model.client.blackboard.assignments.uploadForm(
                courseID: content.courseID,
                contentID: content.id
            )
        } catch {
            if !error.isRequestCancellation {
                loadError = error.localizedDescription
            }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            importFile(url)
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError {
                importError = "无法选择文件：\(error.localizedDescription)"
            }
        }
    }

    private func importFile(_ url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            guard values.isDirectory != true else {
                importError = "请选择文件，而不是文件夹。"
                return
            }
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("SwiftBoardUploads", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            cleanupSelectedFile()
            let destination = directory.appendingPathComponent(url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: destination)
            let copied = try destination.resourceValues(forKeys: [.fileSizeKey])
            let size = Int64(copied.fileSize ?? values.fileSize ?? 0)
            withAnimation(.snappy(duration: 0.2)) {
                selectedFile = SelectedUploadFile(name: url.lastPathComponent, url: destination, size: size)
                importError = nil
            }
        } catch {
            importError = "无法读取所选文件：\(error.localizedDescription)"
        }
    }

    private func submit() {
        guard let selectedFile, !isSubmitting else { return }
        isSubmitting = true
        submissionError = nil
        Task {
            do {
                let result = try await model.client.blackboard.assignments.submit(
                    courseID: content.courseID,
                    contentID: content.id,
                    fileURL: selectedFile.url,
                    fileName: selectedFile.name,
                    comment: comment
                )
                withAnimation(.snappy(duration: 0.25)) {
                    submittedAt = Date()
                    receipt = result
                }
                onSubmitted()
            } catch let api as APIError where api.isCancellation {
                // Leave the sheet as-is so the student can retry.
            } catch {
                if let api = error as? APIError, case .notAuthenticated = api {
                    model.expireSession()
                }
                submissionError = error.localizedDescription
            }
            isSubmitting = false
        }
    }

    #if os(iOS)
    private func handleScan(_ scan: VNDocumentCameraScan) {
        do {
            let images = try ScannedDocumentPDF.extractImages(from: scan)
            showScanner = false
            isGeneratingPDF = true
            Task {
                defer { isGeneratingPDF = false }
                do {
                    let output = try await ScannedDocumentPDF.make(from: images)
                    pendingScanURL = output.url
                    pendingScanInfo = "共 \(output.pageCount) 页 · \(byteCount(output.size))"
                    scanFileName = "扫描文稿.pdf"
                    if showScanner {
                        shouldPromptScanNameOnDismiss = true
                    } else {
                        showScanNamePrompt = true
                    }
                } catch {
                    importError = "扫描文件生成失败：\(error.localizedDescription)"
                }
            }
        } catch {
            showScanner = false
            importError = "扫描文件生成失败：\(error.localizedDescription)"
        }
    }
    #endif

    private func finalizeScannedPDF() {
        guard let pending = pendingScanURL else { return }
        let name = normalizedScannedFileName()
        do {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("SwiftBoardUploads", isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(name)
            try FileManager.default.copyItem(at: pending, to: destination)
            let size = try destination.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            cleanupSelectedFile()
            withAnimation(.snappy(duration: 0.2)) {
                selectedFile = SelectedUploadFile(name: name, url: destination, size: Int64(size))
                importError = nil
            }
        } catch {
            importError = "保存扫描文件失败：\(error.localizedDescription)"
        }
        try? FileManager.default.removeItem(at: pending.deletingLastPathComponent())
        pendingScanURL = nil
        pendingScanInfo = nil
        showScanNamePrompt = false
    }

    private func cancelPendingScan() {
        if let pending = pendingScanURL {
            try? FileManager.default.removeItem(at: pending.deletingLastPathComponent())
        }
        pendingScanURL = nil
        pendingScanInfo = nil
        showScanNamePrompt = false
    }

    private func normalizedScannedFileName() -> String {
        var base = scanFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.lowercased().hasSuffix(".pdf") {
            base = String(base.dropLast(4))
        }
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        base = base.components(separatedBy: invalid).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty {
            base = "扫描文稿"
        }
        return String(base.prefix(110)) + ".pdf"
    }

    private func applySelectedFileRename() {
        guard let current = selectedFile else { return }
        var name = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        name = name.components(separatedBy: invalid).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        let originalExtension = (current.name as NSString).pathExtension
        if (name as NSString).pathExtension.isEmpty, !originalExtension.isEmpty {
            name += ".\(originalExtension)"
        }
        selectedFile = SelectedUploadFile(
            name: String(name.prefix(180)),
            url: current.url,
            size: current.size
        )
    }

    private func cleanup() {
        guard !isSubmitting else { return }
        cleanupSelectedFile()
    }

    private func cleanupSelectedFile() {
        if let pendingScanURL {
            try? FileManager.default.removeItem(at: pendingScanURL.deletingLastPathComponent())
            self.pendingScanURL = nil
        }
        if let selectedFile {
            try? FileManager.default.removeItem(at: selectedFile.url.deletingLastPathComponent())
        }
        selectedFile = nil
    }
}

struct FileNameSheet: View {
    let title: String
    let headline: String
    let subtitle: String
    let placeholder: String
    @Binding var name: String
    let onSave: () -> Void
    let onCancel: () -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(headline)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)

                TextField(placeholder, text: $name)
                    .textFieldStyle(.roundedBorder)
                    .focused($focused)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .onSubmit {
                        if !trimmedName.isEmpty { save() }
                    }

                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        onCancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(trimmedName.isEmpty)
                }
            }
            .task {
                focused = true
            }
        }
        #if os(iOS)
        .presentationDetents([.medium])
        #else
        .frame(minWidth: 420, minHeight: 220)
        #endif
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        onSave()
        dismiss()
    }
}
