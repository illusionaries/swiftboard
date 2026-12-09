import SwiftUI
import SwiftBoardKit
#if os(macOS)
import AppKit
#endif

struct AssignmentAttachmentsView: View {
    let attachments: [AssignmentAttachment]
    let course: Course
    var title = "作业附件"
    var showsFooter = true

    @Environment(AppModel.self) private var model
    @Environment(DownloadCenter.self) private var downloads

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(title, systemImage: "paperclip")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(attachments.count) 个")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }

            ForEach(attachments) { attachment in
                row(attachment)
            }
        }
        .cardSurface(padding: 14, radius: 14)
    }

    @ViewBuilder
    private func row(_ attachment: AssignmentAttachment) -> some View {
        let state = downloads.state(for: attachment)
        let localURL = downloads.existingFile(for: attachment, course: course)
        let symbolInfo = fileSymbol(for: attachment.name)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    if state?.isDownloading == true {
                        downloads.cancel(attachment)
                    } else {
                        downloads.preview(attachment, course: course, api: model.client.blackboard)
                    }
                } label: {
                    HStack(spacing: 10) {
                        IconTile(symbol: symbolInfo.0, tint: symbolInfo.1, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(attachment.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if let subtitle = statusSubtitle(state: state) {
                                Text(subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(state?.error != nil ? Theme.danger : Theme.muted)
                            }
                        }
                        Spacer(minLength: 4)
                    }
                    .frame(minHeight: 38)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let state, state.isDownloading {
                    Button {
                        downloads.cancel(attachment)
                    } label: {
                        Text("取消")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 8)
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else if let localURL {
                    ShareLink(item: localURL) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("分享 \(attachment.name)")
                    #if os(macOS)
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([localURL])
                    } label: {
                        Image(systemName: "folder")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .frame(width: 32, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("在 Finder 中显示")
                    .accessibilityLabel("在 Finder 中显示")
                    #endif
                } else {
                    Button {
                        downloads.preview(attachment, course: course, api: model.client.blackboard)
                    } label: {
                        Image(systemName: state?.error != nil ? "arrow.clockwise" : "arrow.down.circle")
                            .font(.subheadline)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(state?.error != nil ? "重试下载" : "下载并预览")
                }
            }

            if let state, state.isDownloading {
                ProgressView(value: state.progress)
                    .tint(Theme.accent)
                    .controlSize(.mini)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .modifier(OptionalDraggableModifier(url: localURL))
    }

    private func statusSubtitle(state: DownloadCenter.State?) -> String? {
        if let state, state.isDownloading {
            return "正在下载 \(Int(state.progress * 100))%"
        }
        if let error = state?.error {
            return "下载失败：\(error)"
        }
        return nil
    }
}

private struct OptionalDraggableModifier: ViewModifier {
    let url: URL?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let url {
            content.draggable(url)
        } else {
            content
        }
    }
}
