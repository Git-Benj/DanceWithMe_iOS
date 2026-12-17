import Foundation
import Shared
import SwiftUI

/// App-wide state: the server connection, the login, the open tab and short notices.
@MainActor
final class AppModel: ObservableObject {

    enum Tab: Hashable { case schedule, training, profile }

    let api: DanceWithMeApi

    @Published private(set) var authState: AuthState = AuthState.Checking.shared
    @Published var tab: Tab = .schedule
    /// teacher invite from a link or a typed code, shown as "Join Ana?"
    @Published var pendingInvite: String?
    /// short notice at the bottom of the screen (like Android's toast)
    @Published var toast: String?
    /// unread messages from teachers: badge on the Profile tab
    @Published var unread: Int = 0
    /// changes when the schedule should load again (after joining a teacher, switching mode, …)
    @Published private(set) var scheduleVersion = 0
    /// changes after a new profile photo, so the image is loaded again
    @Published var photoVersion = 0

    private var toastTask: Task<Void, Never>?

    init() {
        api = DanceWithMeApi(baseUrl: AppConfig.apiBaseURL, store: KeychainStore(), deviceName: AppConfig.deviceName)
        api.observe { [weak self] state in
            Task { @MainActor in
                self?.authState = state
            }
        }
        MusicBpmConfig.shared.load(json: Self.bundledText("music_bpm", "json"))
    }

    var session: StoredSession? { (authState as? AuthState.LoggedIn)?.session }

    func start() async {
        _ = try? await api.autoLogin()
    }

    func show(_ message: String) {
        toast = message
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if !Task.isCancelled { toast = nil }
        }
    }

    func reloadSchedule() {
        scheduleVersion += 1
    }

    /// dancewithme://join/CODE or https://<server>/join/CODE
    func open(url: URL) {
        if let code = JoinLinks.shared.codeFrom(text: url.absoluteString) {
            pendingInvite = code
            tab = .schedule
        }
    }

    func refreshUnread() async {
        if let inbox = try? await api.inbox() {
            unread = Int(inbox.unread)
        }
    }

    private static func bundledText(_ name: String, _ ext: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "{}" }
        return text
    }
}
