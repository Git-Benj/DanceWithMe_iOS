import Shared
import SwiftUI

/// "Join Ana's courses?" for an invite code from a link or typed in.
struct JoinTeacherSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let code: String

    @State private var teacher: JoinTeacher?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let teacher {
                    if teacher.own {
                        Text("This is your own invite code. Share it with your students.")
                    } else {
                        Text(courseCountText(teacher.courseCount))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(teacher.joined
                             ? "You already joined. Their courses are in your schedule."
                             : "Their courses are added to your schedule. You can sign up there.")
                        if let error { Text(error).foregroundStyle(.red) }
                        Button {
                            if teacher.joined { showSchedule() } else { Task { await join() } }
                        } label: {
                            Text(teacher.joined ? "Show schedule" : (busy ? "Joining…" : "Join"))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(busy)
                        .padding(.top, 8)
                    }
                } else if let error {
                    Text(error)
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
                Spacer()
            }
            .padding()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(teacher?.joined == true || teacher?.own == true ? "Close" : "Cancel") { dismiss() }
                }
            }
            .task {
                do { teacher = try await app.api.previewJoin(code: code) } catch { self.error = errorText(error) }
            }
        }
        .presentationDetents([.medium])
    }

    private var title: String {
        guard let teacher else { return error != nil ? "Invite not found" : "Teacher invite" }
        if teacher.own { return "Your own invite" }
        return teacher.joined ? teacher.teacher : "Join \(teacher.teacher)?"
    }

    private func courseCountText(_ count: Int64) -> String {
        switch count {
        case 0: return "No courses offered right now"
        case 1: return "1 course offered"
        default: return "\(count) courses offered"
        }
    }

    private func join() async {
        busy = true
        error = nil
        do {
            _ = try await app.api.join(code: code)
            showSchedule()
        } catch {
            self.error = errorText(error)
        }
        busy = false
    }

    private func showSchedule() {
        app.tab = .schedule
        app.reloadSchedule()
        dismiss()
    }
}

/// Scan the code a teacher shows, or type in (or paste) the code or link they shared.
struct JoinTeacherCodeSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onCode: (String) -> Void

    @State private var text = ""
    @State private var scanning = false
    @State private var scanned: String?

    var body: some View {
        let code = JoinLinks.shared.codeFrom(text: text)
        NavigationStack {
            Form {
                Section {
                    Button { scanning = true } label: {
                        Label("Scan code with camera", systemImage: "qrcode.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("Code or link, e.g. ABCD2345", text: $text)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .onSubmit { if let code { onCode(code) } }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Or enter the code or link your teacher sent you. You then see their courses in your schedule.")
                        if !text.isEmpty && code == nil {
                            Text("Codes have 8 letters and digits").foregroundStyle(.red)
                        }
                    }
                }
            }
            .navigationTitle("Join a teacher")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continue") { if let code { onCode(code) } }
                        .disabled(code == nil)
                }
            }
            .fullScreenCover(isPresented: $scanning, onDismiss: {
                if let scanned { onCode(scanned) }
            }) {
                InviteScannerView { code in
                    scanned = code
                    scanning = false
                }
            }
        }
        .presentationDetents([.medium])
    }
}
