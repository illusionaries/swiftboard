import SwiftUI
import SwiftBoardKit

extension ContentKind {
    var symbol: String {
        switch self {
        case .folder: "folder.fill"
        case .file: "doc.fill"
        case .document: "doc.richtext.fill"
        case .assignment: "square.and.pencil"
        case .test: "checklist"
        case .link: "link"
        case .lesson: "rectangle.stack.fill"
        case .discussion: "bubble.left.and.bubble.right.fill"
        case .other: "square.grid.2x2.fill"
        }
    }

    var tint: Color {
        switch self {
        case .folder: Theme.warning
        case .file: Theme.info
        case .document: Theme.success
        case .assignment: Theme.accent
        case .test: Color.adaptive(light: 0x7A5AA6, dark: 0xB394E0)
        case .link: Color.adaptive(light: 0x2F7C82, dark: 0x5CC2CA)
        case .lesson: Color.adaptive(light: 0x50639B, dark: 0x8BA0DB)
        case .discussion: Color.adaptive(light: 0x8C5278, dark: 0xD48FB9)
        case .other: Theme.muted
        }
    }
}

func fileSymbol(for name: String) -> (String, Color) {
    let ext = (name as NSString).pathExtension.lowercased()
    switch ext {
    case "pdf": return ("doc.richtext", Theme.danger)
    case "ppt", "pptx", "key": return ("rectangle.on.rectangle", Theme.warning)
    case "doc", "docx", "pages", "rtf": return ("doc.text", Theme.info)
    case "xls", "xlsx", "csv", "numbers": return ("tablecells", Theme.success)
    case "zip", "rar", "7z", "tar", "gz": return ("archivebox", Color.adaptive(light: 0x7A6A55, dark: 0xB8A68E))
    case "png", "jpg", "jpeg", "gif", "heic", "webp", "svg": return ("photo", Color.adaptive(light: 0x7A5AA6, dark: 0xB394E0))
    case "mp4", "mov", "m4v", "avi", "mkv": return ("play.rectangle", Color.adaptive(light: 0x2F7C82, dark: 0x5CC2CA))
    case "mp3", "wav", "m4a": return ("waveform", Color.adaptive(light: 0x2F7C82, dark: 0x5CC2CA))
    case "md", "txt": return ("doc.plaintext", Theme.muted)
    default: return ("doc.fill", Theme.info)
    }
}

struct ContentRow: View {
    let content: CourseContent

    private var symbolAndTint: (String, Color) {
        if content.kind == .file, let name = content.file?.name {
            return fileSymbol(for: name)
        }
        return (content.kind.symbol, content.kind.tint)
    }

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbolAndTint.0, tint: symbolAndTint.1, size: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text(content.title)
                    .font(Theme.Typography.rowTitle)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    if !content.subtitle.isEmpty {
                        Text(content.subtitle)
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    if let due = content.dueDate {
                        if !content.subtitle.isEmpty {
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                                .accessibilityHidden(true)
                        }
                        Text(SBDate.dueDescription(due))
                            .font(.caption2.weight(due >= Date() && due.timeIntervalSinceNow < 48 * 3600 ? .semibold : .regular))
                            .foregroundStyle(due < Date() ? Theme.muted : SBDate.dueTint(due))
                    }
                }
            }

            Spacer(minLength: 6)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
