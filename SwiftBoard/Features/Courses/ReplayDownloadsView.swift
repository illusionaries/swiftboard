import SwiftUI
import SwiftBoardKit

struct ReplayDownloadsView: View {
    var showsCloseButton = false

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: ActiveSheet?
    @State private var pendingDelete: ReplayDownload?

    private enum ActiveSheet: Identifiable {
        case play(ReplayDownload)
        case export(ReplayDownload)

        var id: String {
            switch self {
            case .play(let item): "play-\(item.id)"
            case .export(let item): "export-\(item.id)"
            }
        }

        var download: ReplayDownload {
            switch self {
            case .play(let item), .export(let item): item
            }
        }
    }

    private var activeDownloads: [(String, ReplayDownloadCenter.DownloadState)] {
        model.replayDownloads.states
            .filter { $0.value.isActive }
            .sorted { $0.key < $1.key }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !activeDownloads.isEmpty {
                    activeDownloadsSection
                }

                if model.replayDownloads.items.isEmpty && activeDownloads.isEmpty {
                    EmptyStateView(
                        symbol: "arrow.down.circle",
                        title: "还没有离线回放",
                        message: "在课程回放的播放器里点「下载」，就会出现在这里。"
                    )
                } else if !model.replayDownloads.items.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(model.replayDownloads.items) { item in
                            row(item)
                            if item.id != model.replayDownloads.items.last?.id {
                                Divider().padding(.leading, 66)
                            }
                        }
                    }
                    .cardSurface(padding: 0, radius: 18)

                    Text("共 \(model.replayDownloads.items.count) 个 · \(totalSizeText)")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, Theme.Layout.pagePadding)
            .padding(.top, 16)
            .padding(.bottom, 40)
            .frame(maxWidth: Theme.Layout.contentMaxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Theme.canvas)
        .navigationTitle("离线回放")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if showsCloseButton {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .confirmationDialog(
            "删除这条离线回放？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let item = pendingDelete {
                Button("删除下载", role: .destructive) {
                    if sheet?.download.id == item.id { sheet = nil }
                    withAnimation(.snappy(duration: 0.2)) {
                        model.replayDownloads.delete(item)
                    }
                    pendingDelete = nil
                }
            }
            Button("取消", role: .cancel) {
                pendingDelete = nil
            }
        } message: {
            if let item = pendingDelete {
                Text("将从本机移除「\(item.title)」（\(sizeText(item.totalBytes))），可随时重新下载。")
            }
        }
        .sheet(item: $sheet) { active in
            switch active {
            case .play(let item):
                VideoPlayerSheet(download: item)
                    .environment(model)
            case .export(let item):
                ReplayExportSheet(download: item)
                    .environment(model)
            }
        }
        .task {
            #if DEBUG
            guard sheet == nil, let first = model.replayDownloads.items.first else { return }
            if ProcessInfo.processInfo.environment["SWIFTBOARD_EXPORT"] == "1" {
                sheet = .export(first)
            } else if ProcessInfo.processInfo.environment["SWIFTBOARD_OFFLINE"] == "1" {
                sheet = .play(first)
            }
            #endif
        }
    }

    private var activeDownloadsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("正在下载")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal, 4)

            VStack(spacing: 10) {
                ForEach(activeDownloads, id: \.0) { videoID, state in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("回放下载中")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            if case .downloading(let completed, let total) = state, total > 0 {
                                Text("\(completed)/\(total) 分片 · \(Int(state.progress * 100))%")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.muted)
                                    .monospacedDigit()
                            }
                            Button("取消") {
                                model.replayDownloads.cancel(videoID: videoID)
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .buttonStyle(.plain)
                        }
                        ProgressView(value: state.progress)
                            .tint(Theme.accent)
                    }
                    .cardSurface(padding: 14, radius: 14, style: .flat)
                }
            }
        }
    }

    private func row(_ item: ReplayDownload) -> some View {
        HStack(spacing: 4) {
            Button {
                sheet = .play(item)
            } label: {
                HStack(spacing: 12) {
                    IconTile(symbol: "play.fill", tint: Theme.accent, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(item.courseTitle)
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                        Text("\(item.teacher) · \(durationText(item.duration)) · \(sizeText(item.totalBytes))")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    sheet = .export(item)
                } label: {
                    #if os(macOS)
                    Label("导出 MP4", systemImage: "square.and.arrow.up")
                    #else
                    Label("导出视频（TS）", systemImage: "square.and.arrow.up")
                    #endif
                }
                Button("删除下载", role: .destructive) {
                    pendingDelete = item
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("更多操作")
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
    }

    private var totalSizeText: String {
        let total = model.replayDownloads.items.reduce(Int64(0)) { $0 + $1.totalBytes }
        return sizeText(total)
    }

    private func sizeText(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func durationText(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, total % 60)
        }
        return String(format: "%d:%02d", minutes, total % 60)
    }
}
