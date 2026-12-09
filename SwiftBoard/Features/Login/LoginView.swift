import SwiftUI
import SwiftBoardKit

struct LoginView: View {
    @Environment(AppModel.self) private var model

    @State private var username = ""
    @State private var password = ""
    @State private var otp = ""
    @State private var remember = true
    @State private var showPassword = false
    @State private var passwordFieldFocused = false
    @State private var restoreMacPasswordFocus = false
    @State private var needsOTP = false
    @State private var needsCaptcha = false
    @State private var randCode = ""
    @State private var captchaNonce = UUID()
    @State private var errorMessage: String?
    @State private var errorShakeCount = 0
    @State private var isSubmitting = false
    @State private var showHelp = false
    @State private var showOfflineReplays = false
    @FocusState private var focus: Field?

    private enum Field: Hashable {
        case username
        case password
        case captcha
        case otp
    }

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width >= 900 {
                HStack(spacing: 0) {
                    hero
                        .frame(width: max(430, proxy.size.width * 0.47))
                    formPanel
                }
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        compactHero
                            .frame(minHeight: 256)
                        formCard
                            .padding(.horizontal, 20)
                            .padding(.top, -36)
                        disclaimerText
                            .padding(.top, 16)
                            .padding(.bottom, 30)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .background(Theme.canvas)
                .ignoresSafeArea(edges: .top)
            }
        }
        .background(Theme.canvas)
        .sensoryFeedback(.error, trigger: errorShakeCount)
        .sheet(isPresented: $showOfflineReplays) {
            NavigationStack {
                ReplayDownloadsView(showsCloseButton: true)
                    .environment(model)
            }
            #if os(iOS)
            .presentationDetents([.large])
            #else
            .frame(minWidth: 560, minHeight: 460)
            #endif
        }
        .task {
            if username.isEmpty {
                #if DEBUG
                if ProcessInfo.processInfo.environment["SWIFTBOARD_DEMO"] == "1" {
                    username = "0000000000"
                } else {
                    username = UserDefaults.standard.string(forKey: "lastUsername") ?? ""
                }
                #else
                username = UserDefaults.standard.string(forKey: "lastUsername") ?? ""
                #endif
            }
            errorMessage = model.sessionMessage
            #if DEBUG
            if ProcessInfo.processInfo.environment["SWIFTBOARD_FORCE_CAPTCHA"] == "1" {
                needsCaptcha = true
            }
            if ProcessInfo.processInfo.environment["SWIFTBOARD_LOGIN_OFFLINE"] == "1",
               showOfflineReplays == false,
               !model.replayDownloads.items.isEmpty {
                showOfflineReplays = true
            }
            #endif

            // Focus the first incomplete field on launch.
            if username.isEmpty {
                focus = .username
            } else {
                #if os(iOS)
                focus = .password
                #endif
            }
        }
    }

    private var disclaimerText: some View {
        Text("非官方客户端 · 数据来自 course.pku.edu.cn")
            .font(.caption2)
            .foregroundStyle(Theme.muted)
    }

    // MARK: - Hero

    private var hero: some View {
        ZStack {
            Theme.heroGradient
            rings
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    AcademicMark(size: 42, monochrome: true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("SwiftBoard")
                            .font(.headline)
                        Text("北京大学教学网")
                            .font(.caption)
                            .opacity(0.70)
                    }
                }
                .foregroundStyle(.white)
                .accessibilityElement(children: .combine)

                Spacer(minLength: 30)

                Text("把课堂\n装进口袋")
                    .font(.system(size: 46, weight: .bold))
                    .lineSpacing(4)
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)

                Text("课程资料、课程通知、作业截止与成绩，\n一个清爽的客户端就够了。")
                    .font(.body)
                    .lineSpacing(5)
                    .foregroundStyle(.white.opacity(0.76))
                    .padding(.top, 16)

                VStack(alignment: .leading, spacing: 13) {
                    feature("books.vertical", "课程内容与文件集中浏览")
                    feature("megaphone", "通知与作业截止一目了然")
                    feature("chart.bar.xaxis", "成绩动态及时同步")
                }
                .padding(.top, 34)

                Spacer(minLength: 30)

                Text("非官方客户端 · 数据来自 course.pku.edu.cn")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.48))
            }
            .padding(48)
        }
        .ignoresSafeArea()
    }

    private var compactHero: some View {
        ZStack {
            Theme.heroGradient
            rings.opacity(0.8)
            VStack(spacing: 10) {
                AcademicMark(size: 58, monochrome: true)
                Text("SwiftBoard")
                    .font(.title.bold())
                    .foregroundStyle(.white)
                Text("北京大学教学网")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.74))
            }
            .padding(.top, 44)
            .padding(.bottom, 54)
            .accessibilityElement(children: .combine)
        }
        .clipped()
    }

    private func feature(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .frame(width: 28, height: 28)
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.88))
        }
    }

    private var rings: some View {
        Canvas { context, size in
            let radius = min(size.width, size.height) * 0.9
            for index in 0..<6 {
                let inset = CGFloat(index) * 52
                let rect = CGRect(
                    x: size.width * 0.55 - radius + inset,
                    y: size.height * 0.42 - radius + inset,
                    width: radius * 2 - inset * 2,
                    height: radius * 2 - inset * 2
                )
                context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.055)), lineWidth: 1)
            }
            var line = Path()
            line.move(to: CGPoint(x: 0, y: size.height * 0.78))
            line.addLine(to: CGPoint(x: size.width, y: size.height * 0.55))
            context.stroke(line, with: .color(.white.opacity(0.05)), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - Form

    private var formPanel: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack {
                    Spacer(minLength: 40)
                    formContent
                        .cardSurface(padding: 28, radius: 24)
                        .modifier(ShakeEffect(shakes: errorShakeCount))
                        .frame(maxWidth: 420)
                    Spacer(minLength: 40)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: proxy.size.height)
                .padding(.horizontal, 36)
            }
            .background(Theme.canvas)
        }
    }

    private var formCard: some View {
        formContent
            .cardSurface(padding: 24, radius: 24)
            .modifier(ShakeEffect(shakes: errorShakeCount))
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
    }

    private var formContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("登录教学网")
                    .font(.title.bold())
                Text("使用学号与北大统一身份认证密码")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }

            VStack(spacing: 12) {
                inputField(
                    icon: "person.text.rectangle",
                    placeholder: "学号",
                    text: $username,
                    field: .username
                )
                passwordField
                if needsCaptcha {
                    captchaField
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if needsOTP {
                    inputField(
                        icon: "number.square",
                        placeholder: "手机令牌验证码",
                        text: $otp,
                        field: .otp
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .animation(.snappy(duration: 0.24), value: needsCaptcha)
            .animation(.snappy(duration: 0.24), value: needsOTP)

            if let errorMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.footnote)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                    Text(errorMessage)
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.danger)
                .accessibilityElement(children: .combine)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(spacing: 10) {
                Toggle(isOn: $remember) {
                    Text("记住我")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .toggleStyle(.switch)
                .tint(Theme.accent)
                #if os(macOS)
                .controlSize(.small)
                #endif
                .fixedSize()

                Spacer()

                Button {
                    showHelp = true
                } label: {
                    Text("登录遇到问题？")
                        .font(.footnote)
                        .foregroundStyle(Theme.accent)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showHelp, arrowEdge: .bottom) {
                    helpContent
                        .padding(18)
                        .frame(maxWidth: 300)
                        .presentationCompactAdaptation(.popover)
                }
            }

            Button(action: submit) {
                HStack(spacing: 8) {
                    if isSubmitting {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                        Text("正在登录…")
                    } else {
                        Text("登录")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(!canSubmit)
            #if os(macOS)
            .keyboardShortcut(.defaultAction)
            #endif

            Text("密码仅保存在本机钥匙串中，不会上传到任何第三方服务器。")
                .font(.caption2)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)

            if !model.replayDownloads.items.isEmpty {
                Button {
                    showOfflineReplays = true
                } label: {
                    HStack(spacing: 10) {
                        IconTile(symbol: "play.rectangle.fill", tint: Theme.accent, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("离线回放")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.primary)
                            Text("无需登录，观看已下载的课程")
                                .font(.caption2)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 8)
                        Text("\(model.replayDownloads.items.count) 节")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(minHeight: 52)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
        .animation(.snappy(duration: 0.22), value: errorMessage)
    }

    private var captchaField: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.shield")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
                .frame(width: 20)
                .accessibilityHidden(true)
            TextField("验证码", text: $randCode)
                .textFieldStyle(.plain)
                .font(.body)
                .focused($focus, equals: .captcha)
                .submitLabel(needsOTP ? .next : .go)
                .onSubmit {
                    if needsOTP {
                        focus = .otp
                    } else {
                        submit()
                    }
                }
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
            Button {
                captchaNonce = UUID()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(.white)
                    AsyncImage(url: captchaURL) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFit()
                        case .failure:
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.clockwise")
                                Text("重试")
                            }
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                        default:
                            ProgressView().controlSize(.mini)
                        }
                    }
                    .padding(2)
                }
                .frame(width: 92, height: 34)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Theme.stroke, lineWidth: 0.8)
                )
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("图形验证码")
            .accessibilityHint("轻点刷新验证码")
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(focus == .captcha ? Theme.accent.opacity(0.55) : Theme.stroke, lineWidth: focus == .captcha ? 1.4 : 0.8)
        }
    }

    private var captchaURL: URL? {
        var components = URLComponents(string: "https://iaaa.pku.edu.cn/iaaa/servlet/DrawServlet")
        components?.queryItems = [URLQueryItem(name: "Rand", value: captchaNonce.uuidString)]
        return components?.url
    }

    private var passwordField: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
                .frame(width: 20)
                .accessibilityHidden(true)

            passwordInput

            Button {
                restoreMacPasswordFocus = passwordFieldFocused
                showPassword.toggle()
            } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPassword ? "隐藏密码" : "显示密码")
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    (focus == .password || passwordFieldFocused) ? Theme.accent.opacity(0.55) : Theme.stroke,
                    lineWidth: (focus == .password || passwordFieldFocused) ? 1.4 : 0.8
                )
        }
        .onChange(of: password) { _, value in
            let sanitized = String(value.filter { $0.isASCII })
            if sanitized != value {
                password = sanitized
            }
        }
    }

    private func advanceFromPassword() {
        if needsCaptcha {
            focus = .captcha
        } else if needsOTP {
            focus = .otp
        } else {
            submit()
        }
    }

    @ViewBuilder
    private var passwordInput: some View {
        #if os(macOS)
        MacPasswordField(
            text: $password,
            isSecure: !showPassword,
            placeholder: "密码",
            shouldRestoreFocus: restoreMacPasswordFocus,
            onSubmit: advanceFromPassword,
            onFocusChange: { focused in
                passwordFieldFocused = focused
                if focused { restoreMacPasswordFocus = false }
            }
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 24)
        .id(showPassword)
        #else
        Group {
            if showPassword {
                TextField("密码", text: $password)
            } else {
                SecureField("密码", text: $password)
            }
        }
        .textFieldStyle(.plain)
        .font(.body)
        .focused($focus, equals: .password)
        .submitLabel((needsCaptcha || needsOTP) ? .next : .go)
        .onSubmit(advanceFromPassword)
        .textContentType(.password)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .keyboardType(.asciiCapable)
        #endif
    }

    private func inputField(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        field: Field
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.muted)
                .frame(width: 20)
                .accessibilityHidden(true)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.body)
                .focused($focus, equals: field)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .keyboardType(field == .otp ? .numberPad : .default)
                #endif
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(focus == field ? Theme.accent.opacity(0.55) : Theme.stroke, lineWidth: focus == field ? 1.4 : 0.8)
        }
        .onSubmit {
            if field == .username { focus = .password }
            if field == .otp { submit() }
        }
        .submitLabel(field == .username ? .next : .go)
        #if os(iOS)
        .textContentType(field == .username ? .username : .oneTimeCode)
        #endif
    }

    private var helpContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("关于登录")
                .font(.headline)
            Text("• 账号为学号（10 位数字），密码为北大统一身份认证密码。")
            Text("• 如果开启了手机令牌，登录时会出现验证码输入框。")
            Text("• 如果提示需要图形验证码，输入右侧图片中的 4 个字符。")
            Text("• 如果提示“登录尝试过于频繁”，请等待半小时后再试。")
            Text("• 也可以前往 course.pku.edu.cn 使用网页端登录。")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var canSubmit: Bool {
        !isSubmitting
            && !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !password.isEmpty
            && (!needsOTP || !otp.isEmpty)
            && (!needsCaptcha || randCode.count >= 4)
    }

    private func reportError(_ message: String) {
        withAnimation(.snappy(duration: 0.24)) {
            errorMessage = message
            errorShakeCount += 1
        }
        AccessibilityNotification.Announcement(message).post()
    }

    private func submit() {
        guard canSubmit else { return }
        focus = nil
        isSubmitting = true
        withAnimation(.easeOut(duration: 0.15)) {
            errorMessage = nil
        }
        model.sessionMessage = nil

        Task {
            do {
                try await model.signIn(
                    username: username,
                    password: password,
                    otp: otp,
                    remember: remember,
                    randCode: randCode
                )
            } catch let api as APIError {
                if case .login(let message, let code) = api {
                    withAnimation(.snappy(duration: 0.24)) {
                        if code == "E05" || code == "E04" {
                            needsOTP = code == "E05"
                            if needsOTP { focus = .otp }
                        } else if code == "E03" {
                            needsCaptcha = true
                            randCode = ""
                            captchaNonce = UUID()
                            focus = .captcha
                        }
                    }
                    reportError(message)
                } else {
                    reportError(api.localizedDescription)
                }
                isSubmitting = false
            } catch {
                reportError(error.localizedDescription)
                isSubmitting = false
            }
        }
    }
}

private struct ShakeEffect: GeometryEffect {
    var shakes: Int
    var animatableData: CGFloat {
        get { CGFloat(shakes) }
        set { shakes = Int(newValue) }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let translation = 7 * sin(animatableData * .pi * 3)
        return ProjectionTransform(CGAffineTransform(translationX: translation, y: 0))
    }
}
