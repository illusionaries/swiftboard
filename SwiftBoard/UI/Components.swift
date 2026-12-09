import SwiftUI
import SwiftBoardKit

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var actionTitle: String?
    var showsChevron: Bool = true
    var isLoading: Bool = false
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(Theme.Typography.sectionTitle)
                    .foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel("正在加载")
            } else if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionTitle)
                        if showsChevron {
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                        }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.accent)
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Button styles

struct PrimaryActionButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 13 : 16)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: compact ? 34 : 38)
            .background(
                LinearGradient(
                    colors: [Theme.accentBright, Theme.accent],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.988 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct SecondaryActionButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, compact ? 12 : 14)
            .padding(.vertical, compact ? 7 : 9)
            .frame(minHeight: compact ? 34 : 38)
            .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 0.8)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.988 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct DestructiveActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.danger)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .frame(minHeight: 38)
            .background(Theme.danger.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Theme.danger.opacity(0.22), lineWidth: 0.8)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.988 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - Chips, badges & callouts

struct Chip: View {
    let text: String
    var tint: Color = Theme.accent
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(filled ? Color.white : tint)
            .background(filled ? tint : tint.opacity(0.12), in: Capsule())
    }
}

struct DueChip: View {
    let dueDate: Date
    var showExactTime: Bool = false

    var body: some View {
        let tint = SBDate.dueTint(dueDate)
        let label = showExactTime
            ? "\(SBDate.dateTime(dueDate)) · \(SBDate.dueDescription(dueDate))"
            : SBDate.dueDescription(dueDate)
        Chip(text: label, tint: tint)
    }
}

struct FilterChip: View {
    let title: String
    var dotColor: Color?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let dotColor {
                    Circle()
                        .fill(isSelected ? Color.white : dotColor)
                        .frame(width: 6, height: 6)
                }
                Text(title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.white : .secondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .frame(minHeight: 30)
            .background(
                Capsule().fill(isSelected ? Theme.accent : Theme.subtleFill)
            )
            .overlay(
                Capsule().strokeBorder(isSelected ? Color.clear : Theme.stroke, lineWidth: 0.8)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        #if os(iOS)
        .frame(minHeight: 38)
        #endif
    }
}

struct InfoCallout: View {
    let symbol: String
    let message: String
    var tint: Color = Theme.info

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.20), lineWidth: 0.8)
        )
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Wrapping Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, min(currentX - spacing, maxWidth))
        }
        return CGSize(width: proposal.width ?? totalWidth, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
        }
    }
}

// MARK: - Hover feedback (no-op on content items; sidebar handles its own hover)

extension View {
    func hoverCard(radius: CGFloat = 14, scale: CGFloat = 1.0) -> some View {
        self
    }
}

// MARK: - Icons & avatars

struct IconTile: View {
    let symbol: String
    var tint: Color = Theme.accent
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct AvatarView: View {
    let initials: String
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xB32236), Color(hex: 0x6E0A18)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(initials)
                .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.8))
        .accessibilityHidden(true)
    }
}

struct AcademicMark: View {
    var size: CGFloat = 56
    var monochrome: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(
                    monochrome
                        ? LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color(hex: 0xB32236), Color(hex: 0x7A0C1B)], startPoint: .topLeading, endPoint: .bottomTrailing)
                )
            Image(systemName: "graduationcap.fill")
                .font(.system(size: size * 0.46, weight: .semibold))
                .foregroundStyle(.white)
                .offset(y: -size * 0.01)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 0.8)
        )
        .accessibilityHidden(true)
    }
}

// MARK: - Course cover

struct CourseCard: View {
    let course: Course
    var height: CGFloat = 132
    var pendingDeadlines: Int = 0

    private var watermark: String {
        String(course.title.prefix(1))
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Theme.courseGradient(course.colorIndex)
            Text(watermark)
                .font(.system(size: 112, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.09))
                .offset(x: 14, y: 28)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if !course.description.isEmpty {
                        Text(course.description)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.92))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.18), in: Capsule())
                    }
                    Spacer(minLength: 0)
                    if pendingDeadlines > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "clock.fill")
                                .font(.system(size: 9, weight: .bold))
                            Text("\(pendingDeadlines) 待办")
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.24), in: Capsule())
                    }
                }
                Spacer(minLength: 0)
                Text(course.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                Text(course.resolvedTermName ?? "课程")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.74))
                    .lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(minHeight: height)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(.white.opacity(0.10), lineWidth: 0.8)
        }
        .shadow(color: Theme.courseColors(course.colorIndex).1.opacity(0.18), radius: 8, x: 0, y: 4)
        .hoverCard(radius: 15, scale: 1.01)
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        var parts = [course.title]
        if let term = course.resolvedTermName { parts.append(term) }
        if pendingDeadlines > 0 { parts.append("\(pendingDeadlines) 项即将截止") }
        return parts.joined(separator: "，")
    }
}

// MARK: - Empty & error states

struct EmptyStateView: View {
    let symbol: String
    let title: String
    var message: String?
    var actionTitle: String?
    var showsChevron: Bool = true
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.muted)
                .frame(width: 64, height: 64)
                .background(Theme.subtleFill, in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .tint(Theme.accent)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }
}

struct ErrorBanner: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
                .accessibilityHidden(true)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("重试", action: retry)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Theme.warning.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.warning.opacity(0.24), lineWidth: 0.8)
        )
        .accessibilityElement(children: .contain)
    }
}

struct LoadingRows: View {
    var count: Int = 3

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { _ in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.subtleFill)
                        .frame(width: 38, height: 38)
                    VStack(alignment: .leading, spacing: 7) {
                        RoundedRectangle(cornerRadius: 4).fill(Theme.subtleFill).frame(height: 11)
                        RoundedRectangle(cornerRadius: 4).fill(Theme.subtleFill.opacity(0.7)).frame(width: 150, height: 9)
                    }
                }
                .padding(14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .redacted(reason: .placeholder)
        .allowsHitTesting(false)
        .accessibilityLabel("正在加载")
    }
}

// MARK: - Formatting helpers

enum SBFormat {
    static func score(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        let rounded = value.rounded()
        if abs(value - rounded) < 0.005 {
            return String(Int(rounded))
        }
        return String(format: "%.1f", value)
    }
}

// MARK: - Dates (cached FormatStyle — zero DateFormatter allocations)

enum SBDate {
    static let chinese = Locale(identifier: "zh_CN")

    private static let timeStyle = Date.VerbatimFormatStyle(
        format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
        locale: chinese,
        timeZone: .autoupdatingCurrent,
        calendar: .autoupdatingCurrent
    )
    private static let monthDayStyle = Date.VerbatimFormatStyle(
        format: "\(month: .defaultDigits)月\(day: .defaultDigits)日",
        locale: chinese,
        timeZone: .autoupdatingCurrent,
        calendar: .autoupdatingCurrent
    )
    private static let fullDateStyle = Date.VerbatimFormatStyle(
        format: "\(year: .defaultDigits)年\(month: .defaultDigits)月\(day: .defaultDigits)日",
        locale: chinese,
        timeZone: .autoupdatingCurrent,
        calendar: .autoupdatingCurrent
    )
    private static let weekdayStyle = Date.FormatStyle(
        locale: chinese,
        timeZone: .autoupdatingCurrent
    ).weekday(.wide)
    private static let dayNumberStyle = Date.VerbatimFormatStyle(
        format: "\(day: .defaultDigits)",
        locale: chinese,
        timeZone: .autoupdatingCurrent,
        calendar: .autoupdatingCurrent
    )
    private static let monthStyle = Date.VerbatimFormatStyle(
        format: "\(month: .defaultDigits)月",
        locale: chinese,
        timeZone: .autoupdatingCurrent,
        calendar: .autoupdatingCurrent
    )

    static func relative(_ date: Date, now: Date = Date()) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "刚刚" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前" }

        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "今天 " + time(date)
        }
        if calendar.isDateInYesterday(date) {
            return "昨天 " + time(date)
        }
        if seconds < 7 * 24 * 3600 {
            return weekday(date) + " " + time(date)
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return monthDay(date)
        }
        return fullDate(date)
    }

    static func time(_ date: Date) -> String {
        timeStyle.format(date)
    }

    static func monthDay(_ date: Date) -> String {
        monthDayStyle.format(date)
    }

    static func dateTime(_ date: Date) -> String {
        "\(monthDay(date)) \(time(date))"
    }

    static func fullDate(_ date: Date) -> String {
        fullDateStyle.format(date)
    }

    static func weekday(_ date: Date) -> String {
        weekdayStyle.format(date)
    }

    static func dayNumber(_ date: Date) -> String {
        dayNumberStyle.format(date)
    }

    static func month(_ date: Date) -> String {
        monthStyle.format(date)
    }

    static func dueTint(_ date: Date, now: Date = Date()) -> Color {
        let interval = date.timeIntervalSince(now)
        if interval < 48 * 3600 { return Theme.danger }
        if interval < 7 * 24 * 3600 { return Theme.warning }
        return Theme.muted
    }

    static func dueDescription(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let startOfDueDay = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: startOfToday, to: startOfDueDay).day ?? 0

        if date < now {
            let overdue = calendar.dateComponents([.day], from: date, to: now).day ?? 0
            return overdue <= 0 ? "刚刚截止" : "已截止 \(overdue) 天"
        }
        if calendar.isDateInToday(date) { return "今天 \(time(date)) 截止" }
        if days == 1 { return "明天 \(time(date)) 截止" }
        if days <= 30 { return "\(days) 天后截止" }
        return monthDay(date) + " 截止"
    }

    static func headerDate(_ date: Date = Date()) -> String {
        "\(monthDay(date)) \(weekday(date))"
    }

    static func greeting(_ date: Date = Date()) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<9: return "早上好"
        case 9..<12: return "上午好"
        case 12..<14: return "中午好"
        case 14..<18: return "下午好"
        default: return "晚上好"
        }
    }
}

struct CourseGlyph: View {
    let course: Course
    var size: CGFloat = 42

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(Theme.courseGradient(course.colorIndex))
            Text(String(course.title.prefix(1)))
                .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 0.8)
        )
        .accessibilityHidden(true)
    }
}

struct SearchField: View {
    @Binding var text: String
    var placeholder = "搜索"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.muted)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .submitLabel(.search)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.muted)
                        .frame(minWidth: 28, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 0.8)
        )
    }
}
