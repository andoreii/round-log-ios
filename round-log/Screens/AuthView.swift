import SwiftUI

struct AuthView: View {
    @Environment(AuthStore.self) private var auth
    @State private var signUp = false
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var busy = false
    @State private var message: String?
    @State private var messageIsNotice = false
    @State private var resetting: ResetRequest?

    private var rules: [(String, Bool)] {
        [("8+ CHARS", password.count >= 8),
         ("A NUMBER", password.rangeOfCharacter(from: .decimalDigits) != nil),
         ("A LETTER", password.rangeOfCharacter(from: .letters) != nil)]
    }
    private var ready: Bool {
        signUp ? !name.isEmpty && email.contains("@") && rules.allSatisfy(\.1) : email.contains("@") && !password.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(signUp ? "Sign up" : "Sign in").heroTitle()
                    .contentTransition(.opacity)
                Spacer()
                LogoMark(size: 34)
            }
            .frame(height: 46)
            .padding(.leading, 22).padding(.trailing, 16)
            .padding(.top, -6)

            VStack(spacing: 0) {
                formCard
                PrimaryGlassButton(title: signUp ? "Create account" : "Sign in", height: 56, enabled: ready && !busy) { submit() }
                    .disabled(!ready || busy)
                    .padding(.top, 16)

                if let message {
                    Text(message).font(.inter(14)).foregroundStyle(messageIsNotice ? Color.muted : Color.badText)
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)
                        .padding(.top, 10)
                        .transition(.opacity)
                }

                HStack(spacing: 12) {
                    Color.black.opacity(0.1).frame(height: 1)
                    MonoLabel("OR")
                    Color.black.opacity(0.1).frame(height: 1)
                }
                .padding(.horizontal, 6).padding(.top, 22).padding(.bottom, 16)

                PrimaryGlassButton(title: "Continue with Apple", height: 56, dark: true, icon: AnyView(Image(systemName: "apple.logo").font(.system(size: 18)))) {
                    run { try await auth.service.signInWithApple() }
                }

                Spacer(minLength: 16)

                HStack(spacing: 4) {
                    Text(signUp ? "Have an account?" : "New here?").foregroundStyle(Color.muted)
                    Button(signUp ? "Sign in" : "Create an account") {
                        withAnimation(.logSpring) { signUp.toggle(); message = nil }
                    }
                    .font(.inter(15, .medium)).foregroundStyle(Color.ink)
                    .overlay(alignment: .bottom) { Rectangle().fill(Color.accent).frame(height: 2).offset(y: 4) }
                }
                .font(.inter(15))
                .frame(maxWidth: .infinity)
                .padding(.bottom, 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 40)
        }
        .background(Color.bg.ignoresSafeArea())
        .ignoresSafeArea(.keyboard)
        .bottomSheet(item: $resetting) { r in ResetPasswordSheet(email: r.email) }
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            MonoLabel(signUp ? "NEW ACCOUNT" : "YOUR ACCOUNT")
            SentenceView(pieces: sentence, size: 27, lineHeight: 1.7)
                .padding(.top, 18)
            if signUp {
                HStack(spacing: 6) {
                    ForEach(rules, id: \.0) { r in
                        Text((r.1 ? "✓ " : "") + r.0)
                            .font(.mono(10)).tracking(1)
                            .foregroundStyle(r.1 ? Color.goodText : Color(hex: 0x8A8A86))
                            .padding(.horizontal, 10).frame(height: 26)
                            .background(Capsule().fill(r.1 ? Color.goodPill : Color.black.opacity(0.05)))
                    }
                }
                .padding(.top, 14)
                .animation(.easeOut(duration: 0.2), value: rules.map(\.1))
            } else {
                HStack {
                    Spacer()
                    MonoButton(title: "FORGOT PASSWORD?", color: .label, size: 11, tracking: 1.4) {
                        let e = email.trimmingCharacters(in: .whitespaces)
                        if e.contains("@") { message = nil; resetting = ResetRequest(email: e) }
                        else { withAnimation { messageIsNotice = true; message = "Enter your email first." } }
                    }
                    .padding(.trailing, -8)
                }
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(30)
    }

    private var sentence: [SentencePiece] {
        let size: CGFloat = 27
        let emailField = InlineField(text: $email, placeholder: "you@email.com", size: size, weight: .light, tracking: -0.6, keyboard: .emailAddress, contentType: .emailAddress, capitalization: .never)
        let pwField = HStack(spacing: 6) {
            InlineField(text: $password, placeholder: "••••••••", size: size, weight: .light, tracking: -0.6, secure: true, reveal: showPassword,
                        contentType: signUp ? .newPassword : .password, capitalization: .never, onCommit: { if ready { submit() } })
            Button { showPassword.toggle() } label: {
                Image(systemName: showPassword ? "eye.slash" : "eye").font(.system(size: 18))
                    .foregroundStyle(showPassword ? Color.accent : Color(hex: 0x9A9A96))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPassword ? "Hide password" : "Show password")
        }
        if signUp {
            return [
                .text("Hi, I'm "),
                .view(AnyView(InlineField(text: $name, placeholder: "your name", size: size, weight: .light, tracking: -0.6, contentType: .name))),
                .view(AnyView(Text(".").font(.inter(size, .light)).foregroundStyle(Color.inkSoft)), glue: true),
                .lineBreak, .text("Reach me at "), .view(AnyView(emailField)),
                .lineBreak, .text("with password "), .view(AnyView(pwField))
            ]
        }
        return [
            .text("I'm "), .view(AnyView(emailField)),
            .lineBreak, .text("and my password is "), .view(AnyView(pwField))
        ]
    }

    private func submit() {
        let n = name, e = email.trimmingCharacters(in: .whitespaces), p = password
        run { signUp ? try await auth.service.signUp(name: n, email: e, password: p) : try await auth.service.signIn(email: e, password: p) }
    }

    private func run(_ op: @escaping () async throws -> AuthUser) {
        busy = true
        withAnimation { message = nil }
        Task {
            do {
                let u = try await op()
                Haptics.success()
                auth.set(u)
            } catch AuthError.cancelled {
            } catch {
                withAnimation {
                    if case AuthError.notice = error { messageIsNotice = true } else { messageIsNotice = false }
                    message = error.localizedDescription
                }
            }
            busy = false
        }
    }
}

struct ResetRequest: Identifiable {
    let email: String
    var id: String { email }
}

struct ResetPasswordSheet: View {
    let email: String
    @Environment(AuthStore.self) private var auth
    @State private var sent = false
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        SheetChrome(title: "Reset password") {
            VStack(alignment: .leading, spacing: 0) {
                Text(sent ? "Check \(email) and open the link on this phone." : "We'll email a reset link to \(email).")
                    .font(.inter(17)).foregroundStyle(Color.inkSoft)
                    .contentTransition(.opacity)
                if let message {
                    Text(message).font(.inter(14)).foregroundStyle(Color.badText).padding(.top, 12)
                }
                if !sent {
                    PrimaryGlassButton(title: "Send link", height: 56, enabled: !busy) { send() }
                        .disabled(busy)
                        .padding(.top, 20)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
    }

    private func send() {
        busy = true
        message = nil
        Task {
            do {
                try await auth.service.sendPasswordReset(email: email)
                withAnimation(.logSpring) { sent = true }
            } catch {
                withAnimation { message = error.localizedDescription }
            }
            busy = false
        }
    }
}

struct NewPasswordRequest: Identifiable {
    let id = UUID()
}

struct NewPasswordSheet: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var busy = false
    @State private var message: String?

    private var rules: [(String, Bool)] {
        [("8+ CHARS", password.count >= 8),
         ("A NUMBER", password.rangeOfCharacter(from: .decimalDigits) != nil),
         ("A LETTER", password.rangeOfCharacter(from: .letters) != nil)]
    }

    var body: some View {
        SheetChrome(title: "New password") {
            VStack(alignment: .leading, spacing: 0) {
                SentenceView(pieces: [
                    .text("My new password is "),
                    .view(AnyView(InlineField(text: $password, placeholder: "••••••••", size: 24, weight: .light, secure: true, contentType: .newPassword, capitalization: .never)))
                ], size: 24, lineHeight: 1.7)
                MonoLabel(rules.map(\.0).joined(separator: " · ")).padding(.top, 12)
                if let message {
                    Text(message).font(.inter(14)).foregroundStyle(Color.badText).padding(.top, 12)
                }
                PrimaryGlassButton(title: "Save password", height: 56, enabled: !busy && rules.allSatisfy(\.1)) { save() }
                    .disabled(busy || !rules.allSatisfy(\.1))
                    .padding(.top, 20)
            }
            .padding(.horizontal, 24).padding(.bottom, 24)
        }
    }

    private func save() {
        busy = true
        message = nil
        Task {
            do {
                auth.set(try await auth.service.setPassword(password))
                Haptics.success()
                dismiss()
            } catch {
                withAnimation { message = error.localizedDescription }
            }
            busy = false
        }
    }
}
