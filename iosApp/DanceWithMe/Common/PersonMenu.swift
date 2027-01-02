import Shared
import SwiftUI

/// Three dots next to a person or message: report and block.
/// Shows nothing for oneself and for names without an account.
struct PersonMenu: View {
    @EnvironmentObject private var app: AppModel

    let userId: Int64?
    let name: String
    /// set for a message in the own inbox: then the message is reported
    var messageId: Int64?
    /// the lists on screen must load again
    var onBlocked: () -> Void = {}

    @State private var reporting = false
    @State private var blocking = false
    /// "Block" tapped after sending a report: opens once the report sheet is closed
    @State private var blockAfterReport = false

    var body: some View {
        if let userId, userId != app.session?.userId {
            Menu {
                Button(messageId != nil ? "Report message" : "Report \(name)") { reporting = true }
                Button("Block \(name)", role: .destructive) { blocking = true }
            } label: {
                Image(systemName: "ellipsis")
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Report or block \(name)")
            .sheet(isPresented: $reporting, onDismiss: {
                if blockAfterReport {
                    blockAfterReport = false
                    blocking = true
                }
            }) {
                ReportSheet(userId: userId, name: name, messageId: messageId) { blockAfterReport = true }
            }
            .alert("Block \(name)?", isPresented: $blocking) {
                Button("Block", role: .destructive) { Task { await block(userId) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You no longer get messages from each other or see each other's courses. Course sign-ups between you are deleted, with the paid ticks. Unblocking does not bring them back.\n\n\(name) is not told. You can unblock them in the Profile tab.")
            }
        }
    }

    private func block(_ userId: Int64) async {
        do {
            _ = try await app.api.block(userId: userId)
            app.show("\(name) is blocked")
            app.reloadSchedule()
            onBlocked()
        } catch {
            app.show(errorText(error))
        }
    }
}

/// Why, and what happened; afterwards a thank you with the offer to block the person too.
private struct ReportSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let userId: Int64
    let name: String
    let messageId: Int64?
    let onBlockToo: () -> Void

    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var busy = false
    @State private var sent = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if sent {
                    Section {
                        Text("We check your report. \(name) is not told who reported. You can also block \(name).")
                        Button("Block \(name)", role: .destructive) {
                            onBlockToo()
                            dismiss()
                        }
                    }
                } else {
                    Section {
                        ForEach(Moderation.shared.reasons, id: \.name) { option in
                            Button {
                                reason = option
                            } label: {
                                HStack {
                                    Text(option.label).foregroundStyle(Color.primary)
                                    Spacer()
                                    if reason?.name == option.name {
                                        Image(systemName: "checkmark").foregroundStyle(Palette.accent)
                                    }
                                }
                            }
                            .accessibilityAddTraits(reason?.name == option.name ? .isSelected : [])
                        }
                    }
                    Section {
                        TextField("What happened? (optional)", text: $details, axis: .vertical)
                            .lineLimit(2...6)
                    } footer: {
                        if let error { Text(error).foregroundStyle(.red) }
                    }
                }
            }
            .disabled(busy)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(sent ? "Done" : "Cancel") { dismiss() }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if !sent {
                        Button(busy ? "Sending…" : "Report") {
                            if let reason { Task { await send(reason) } }
                        }
                        .disabled(reason == nil || busy)
                    }
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }

    private var title: String {
        if sent { return "Thank you" }
        return messageId != nil ? "Report this message?" : "Report \(name)?"
    }

    private func send(_ reason: ReportReason) async {
        busy = true
        error = nil
        do {
            _ = try await app.api.report(userId: userId, messageId: messageId.kotlin, reason: reason, details: details)
            sent = true
        } catch {
            self.error = errorText(error)
        }
        busy = false
    }
}
