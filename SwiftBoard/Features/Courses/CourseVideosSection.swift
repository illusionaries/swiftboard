import SwiftUI
import SwiftBoardKit

struct CourseVideosSection: View {
    let course: Course
    var refreshTrigger: Int = 0

    @Environment(AppModel.self) private var model
    @State private var videos: [CourseVideo]?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedVideo: CourseVideo?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "课程回放",
                subtitle: videos.map { "\($0.count) 节课" },
                actionTitle: "刷新",
                showsChevron: false,
                isLoading: isLoading && videos != nil,
                action: { Task { await load(force: true) } }
            )

            if isLoading && videos == nil {
                LoadingRows(count: 3)
            } else if let errorMessage {
                ErrorBanner(message: errorMessage) {
                    Task { await load(force: true) }
                }
            } else if let videos, videos.isEmpty {
                EmptyStateView(
                    symbol: "play.rectangle",
                    title: "暂无课程回放",
                    message: "老师还没有上传这门课的回放。"
                )
            } else if let videos {
                VStack(spacing: 0) {
                    ForEach(videos) { video in
                        videoRow(video)
                        if video.id != videos.last?.id {
                            Divider().padding(.leading, 60)
                        }
                    }
                }
                .cardSurface(padding: 0, radius: 14)

                Text("回放由北大在线课堂提供，仅对已选课同学开放，请勿传播。")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: course.id) {
            videos = nil
            errorMessage = nil
            await load(force: false)
        }
        .onChange(of: refreshTrigger) { _, _ in
            Task { await load(force: true) }
        }
        .sheet(item: $selectedVideo) { video in
            VideoPlayerSheet(video: video, course: course)
                .environment(model)
        }
    }

    private func videoRow(_ video: CourseVideo) -> some View {
        let downloadState = model.replayDownloads.state(for: video.id)
        let isDownloaded = model.replayDownloads.item(for: video.id) != nil

        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    selectedVideo = video
                } label: {
                    HStack(spacing: 12) {
                        IconTile(symbol: "play.fill", tint: Theme.accent, size: 40)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(video.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            HStack(spacing: 6) {
                                if !video.time.isEmpty {
                                    Text(video.time)
                                }
                                if !video.time.isEmpty && !video.teacher.isEmpty {
                                    Text("·").accessibilityHidden(true)
                                }
                                if !video.teacher.isEmpty {
                                    Text(video.teacher)
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if case .downloading(let completed, let total) = downloadState {
                    HStack(spacing: 6) {
                        Text(total > 0 ? "\(Int(Double(completed) / Double(total) * 100))%" : "下载中")
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.accent)
                        Button {
                            model.replayDownloads.cancel(videoID: video.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(Theme.muted)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("取消下载")
                    }
                } else {
                    if isDownloaded {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(Theme.success)
                            .help("已下载到离线回放")
                            .accessibilityLabel("已下载")
                    } else {
                        Button {
                            model.replayDownloads.startDownload(
                                video: video,
                                course: course,
                                service: model.client.blackboard.videos
                            )
                        } label: {
                            Image(systemName: "arrow.down.circle")
                                .font(.subheadline)
                                .foregroundStyle(Theme.accent)
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("下载离线回放")
                        .accessibilityLabel("下载 \(video.title)")
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            if case .downloading = downloadState, let state = downloadState {
                ProgressView(value: state.progress)
                    .tint(Theme.accent)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
    }

    private func load(force: Bool = false) async {
        if !force, videos != nil { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let items = try await model.client.blackboard.videos.list(courseID: course.id)
            videos = items
            #if DEBUG
            if ProcessInfo.processInfo.environment["SWIFTBOARD_VIDEO"] == "1",
               selectedVideo == nil,
               let first = items.first {
                selectedVideo = first
            }
            #endif
        } catch {
            if error.isRequestCancellation { return }
            if let api = error as? APIError, case .notAuthenticated = api {
                model.expireSession()
            }
            errorMessage = error.localizedDescription
        }
    }
}
