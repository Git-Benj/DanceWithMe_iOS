import GoogleSignIn
import Shared
import SwiftUI

/// "Delete account" in the Profile tab: says what is deleted and what stays, and asks for the
/// password if the account has one. Afterwards the app shows the login screen.
struct DeleteAccountView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var busy = false
    @State private var error: String?

    private var needsPassword: Bool { app.session?.needsPasswordToDelete ?? true }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("The account \(app.session?.email ?? "") is deleted for good. This cannot be undone.")
                    Text("Deleted: your profile, photo, logins, course sign-ups, joined teachers and received messages.")
                    Text("If you taught: courses you created and messages you sent stay, with your name.")
                }
                Section {
                    if needsPassword {
                        SecureField("Your password", text: $password)
                            .textContentType(.password)
                            .disabled(busy)
                    }
                    Button(role: .destructive) {
                        Task { await deleteAccount() }
                    } label: {
                        HStack {
                            Spacer()
                            if busy { ProgressView() } else { Text("Delete account").bold() }
                            Spacer()
                        }
                    }
                    .disabled(busy || (needsPassword && password.isEmpty))
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Delete account?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(busy)
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private func deleteAccount() async {
        guard !busy else { return }
        let google = app.session?.isGoogle ?? false
        busy = true
        error = nil
        do {
            _ = try await app.api.deleteAccount(password: needsPassword ? password : nil)
            if google { GIDSignIn.sharedInstance.signOut() }
            dismiss()
            app.show("Your account has been deleted")
        } catch {
            self.error = errorText(error)
        }
        busy = false
    }
}
