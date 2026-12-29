import CoreImage.CIFilterBuiltins
import Shared
import SwiftUI

/// The teacher's invite: QR code, code, link; share, copy; new code.
struct InviteView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var invite: TeacherInvite?
    @State private var error: String?
    @State private var confirmRenew = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text("Students who join with this code see your courses in their schedule"
                         + (invite.map { " · \($0.studentCount) joined so far" } ?? ""))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if let invite {
                        let url = JoinLinks.shared.inviteUrl(serverApiUrl: AppConfig.inviteServerURL, code: invite.code)
                        let text = JoinLinks.shared.inviteText(teacherName: invite.teacher, url: url, code: invite.code)

                        if let qr = Self.qrImage(url) {
                            Image(uiImage: qr)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 260)
                                .accessibilityLabel("QR code of the invite link")
                        }
                        Text(invite.code)
                            .font(.system(size: 28, weight: .semibold, design: .monospaced))
                            .kerning(4)
                            .textSelection(.enabled)
                        Text(url).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)

                        HStack {
                            ShareLink(item: text, subject: Text("Dance courses with \(invite.teacher)")) {
                                Label("Share link", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.borderedProminent)
                            Button {
                                UIPasteboard.general.string = url
                                app.show("Link copied")
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.bordered)
                        }

                        Button("New code (old links stop working)") { confirmRenew = true }
                            .font(.footnote)
                            .padding(.top, 8)
                    } else if let error {
                        Text(error).foregroundStyle(.red)
                        Button("Retry") { Task { await load(renew: false) } }
                    } else {
                        ProgressView().padding(48)
                    }
                }
                .padding()
            }
            .navigationTitle("Invite students")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .task { await load(renew: false) }
            .alert("Create a new code?", isPresented: $confirmRenew) {
                Button("New code", role: .destructive) { Task { await load(renew: true) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Links and QR codes you already sent stop working. Students who already joined stay.")
            }
        }
    }

    private func load(renew: Bool) async {
        error = nil
        do {
            invite = renew ? try await app.api.renewMyInvite() : try await app.api.myInvite()
            if renew { app.show("New code created, old links no longer work") }
        } catch {
            self.error = errorText(error)
        }
    }

    static func qrImage(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
