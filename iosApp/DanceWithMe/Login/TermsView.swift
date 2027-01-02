import GoogleSignIn
import Shared
import SwiftUI

/// After the login, until the user has accepted the terms of use (the server remembers it).
/// Nobody can write messages, upload a photo or create courses before.
struct TermsView: View {
    @EnvironmentObject private var app: AppModel

    @State private var busy = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Be kind on and off the dance floor").font(.title2.bold())
                    Text("•  No harassment, threats, hate or discrimination")
                    Text("•  No sexual content, violence or anything illegal")
                    Text("•  No spam, and do not pretend to be someone else")
                    Text("•  Only photos and texts you may share")
                } footer: {
                    Text("You can report and block people with the three dots next to them. We delete what breaks these rules and can close accounts.")
                }
                Section {
                    Link("Terms of Use", destination: LegalLinks.termsOfUse)
                    Link("Privacy Policy", destination: LegalLinks.privacyPolicy)
                } footer: {
                    Text("By tapping \"I accept\" you accept the Terms of Use and confirm that you have read the Privacy Policy.")
                }
                Section {
                    Button {
                        Task { await accept() }
                    } label: {
                        HStack {
                            Spacer()
                            if busy { ProgressView() } else { Text("I accept").bold() }
                            Spacer()
                        }
                    }
                    Button("Log out", role: .destructive) { Task { await logout() } }
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }
                .disabled(busy)
            }
            .navigationTitle("2 Tiempo")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func accept() async {
        busy = true
        error = nil
        do {
            _ = try await app.api.acceptTerms()
        } catch {
            self.error = errorText(error)
        }
        busy = false
    }

    private func logout() async {
        busy = true
        if app.session?.isGoogle == true { GIDSignIn.sharedInstance.signOut() }
        _ = try? await app.api.logout()
        busy = false
    }
}
