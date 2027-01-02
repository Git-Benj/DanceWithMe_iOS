import GoogleSignIn
import Shared
import SwiftUI

/// Log in or create an account: e-mail and password, or Google when the server and the build allow it.
struct LoginView: View {
    @EnvironmentObject private var app: AppModel

    let notice: String?

    @State private var register = false
    @State private var config: AuthConfig?

    var body: some View {
        NavigationStack {
            Group {
                if register {
                    RegisterForm(googleEnabled: googleEnabled, onShowLogin: { register = false })
                } else {
                    LoginForm(
                        notice: notice,
                        googleEnabled: googleEnabled,
                        registrationEnabled: config?.registrationEnabled ?? true,
                        onShowRegister: { register = true }
                    )
                }
            }
            .task { config = try? await app.api.authConfig() }
        }
    }

    private var googleEnabled: Bool {
        (config?.googleEnabled ?? false) && !AppConfig.googleClientID.isEmpty
    }
}

private struct LoginForm: View {
    @EnvironmentObject private var app: AppModel

    let notice: String?
    let googleEnabled: Bool
    let registrationEnabled: Bool
    let onShowRegister: () -> Void

    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                AuthHeader(title: "2 Tiempo", subtitle: "Log in to see your courses and the salsa events in Graz")
            }
            Section {
                TextField("E-mail", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .onSubmit(submit)
            } footer: {
                if let message = error ?? notice {
                    Text(message).foregroundStyle(.red)
                }
            }
            Section {
                Button(action: submit) {
                    HStack {
                        Spacer()
                        if busy { ProgressView() } else { Text("Log in").bold() }
                        Spacer()
                    }
                }
                .disabled(busy || email.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)

                if googleEnabled {
                    GoogleButton(title: "Continue with Google", busy: $busy, error: $error)
                }
            } footer: {
                Text("You stay logged in on this iPhone.")
            }
            if registrationEnabled {
                Section {
                    Button("No account yet? Create one", action: onShowRegister)
                }
            }
            LegalConsentSection()
        }
    }

    private func submit() {
        guard !busy, !email.isEmpty, !password.isEmpty else { return }
        busy = true
        error = nil
        Task {
            do { _ = try await app.api.login(email: email, password: password) } catch { self.error = errorText(error) }
            busy = false
        }
    }
}

private struct RegisterForm: View {
    @EnvironmentObject private var app: AppModel

    let googleEnabled: Bool
    let onShowLogin: () -> Void

    @State private var nickname = ""
    @State private var email = ""
    @State private var password = ""
    @State private var repeatPassword = ""
    @State private var busy = false
    @State private var error: String?

    private var nicknameOk: Bool { (2...40).contains(nickname.trimmingCharacters(in: .whitespaces).count) }
    private var emailOk: Bool {
        email.trimmingCharacters(in: .whitespaces).range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil
    }
    private var passwordOk: Bool { password.count >= 8 }
    private var canSubmit: Bool { nicknameOk && emailOk && passwordOk && repeatPassword == password }

    var body: some View {
        Form {
            Section {
                AuthHeader(title: "Create account", subtitle: "Sign up for courses and get notified about salsa events")
            }
            if googleEnabled {
                Section {
                    GoogleButton(title: "Sign up with Google", busy: $busy, error: $error)
                }
            }
            Section {
                TextField("E-mail", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Nickname", text: $nickname)
                    .textContentType(.nickname)
                SecureField("Password", text: $password)
                    .textContentType(.newPassword)
                SecureField("Repeat password", text: $repeatPassword)
                    .textContentType(.newPassword)
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("You log in with your e-mail. Nickname: how others see you, 2–40 characters. Password: at least 8 characters.")
                    if !repeatPassword.isEmpty && repeatPassword != password {
                        Text("The passwords are not the same").foregroundStyle(.red)
                    }
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }
            Section {
                Button(action: submit) {
                    HStack {
                        Spacer()
                        if busy { ProgressView() } else { Text("Create account").bold() }
                        Spacer()
                    }
                }
                .disabled(busy || !canSubmit)
                Button("Already have an account? Log in", action: onShowLogin)
            }
            LegalConsentSection()
        }
    }

    private func submit() {
        guard !busy, canSubmit else { return }
        busy = true
        error = nil
        Task {
            do {
                let response = try await app.api.register(nickname: nickname, email: email, password: password)
                app.show("Welcome, \(response.user.nickname)!")
            } catch {
                self.error = errorText(error)
            }
            busy = false
        }
    }
}

private struct AuthHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "figure.socialdance")
                .font(.system(size: 48))
                .foregroundStyle(Palette.accent)
            Text(title).font(.largeTitle.bold())
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .listRowBackground(Color.clear)
    }
}

/// Google Sign-In: the SDK shows Google's page, the server checks the ID token.
private struct GoogleButton: View {
    @EnvironmentObject private var app: AppModel

    let title: String
    @Binding var busy: Bool
    @Binding var error: String?

    var body: some View {
        Button {
            Task { await signIn() }
        } label: {
            HStack {
                Spacer()
                Image(systemName: "g.circle.fill")
                Text(title)
                Spacer()
            }
        }
        .disabled(busy)
    }

    private func signIn() async {
        guard let presenter = UIApplication.shared.connectedScenes
            .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController })
            .first else { return }
        busy = true
        error = nil
        defer { busy = false }
        let serverClientID = AppConfig.googleServerClientID
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(
            clientID: AppConfig.googleClientID,
            serverClientID: serverClientID.isEmpty ? nil : serverClientID
        )
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: topMost(presenter))
            guard let idToken = result.user.idToken?.tokenString else {
                error = "Google did not send a login"
                return
            }
            let response = try await app.api.loginWithGoogle(idToken: idToken)
            if response.isFirstLogin { app.show("Welcome, \(response.user.nickname)!") }
        } catch let failure as GIDSignInError where failure.code == .canceled {
            // closed by the user
        } catch {
            self.error = errorText(error)
        }
    }

    private func topMost(_ controller: UIViewController) -> UIViewController {
        var top = controller
        while let presented = top.presentedViewController { top = presented }
        return top
    }
}
