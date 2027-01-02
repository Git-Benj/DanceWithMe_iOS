import Shared
import SwiftUI

/// Profile tab: whom the user blocked, with "Unblock".
struct BlockedPeopleView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var people: [BlockedPerson]?
    @State private var busyId: Int64?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                if let people {
                    if people.isEmpty {
                        Text("You have not blocked anyone.").foregroundStyle(.secondary)
                    }
                    ForEach(people, id: \.id) { person in
                        HStack {
                            Text(person.nickname)
                            Spacer()
                            Button("Unblock") { Task { await unblock(person) } }
                                .buttonStyle(.bordered)
                                .disabled(busyId != nil)
                        }
                    }
                } else if error == nil {
                    ProgressView()
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Blocked people")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .task {
                do { people = try await app.api.blockedPeople() } catch { self.error = errorText(error) }
            }
        }
    }

    private func unblock(_ person: BlockedPerson) async {
        busyId = person.id
        error = nil
        do {
            _ = try await app.api.unblock(userId: person.id)
            people = people?.filter { $0.id != person.id }
            app.reloadSchedule()
        } catch {
            self.error = errorText(error)
        }
        busyId = nil
    }
}
