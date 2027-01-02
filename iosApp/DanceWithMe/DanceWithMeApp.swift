import GoogleSignIn
import Shared
import SwiftUI

@main
struct DanceWithMeApp: App {

    @StateObject private var app = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .tint(Palette.accent)
                .onOpenURL { url in
                    if GIDSignIn.sharedInstance.handle(url) { return }
                    app.open(url: url)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { app.open(url: url) }
                }
                .task { await app.start() }
        }
    }
}

/// Splash while the saved login is checked, then login, the terms of use (once) or the app.
struct RootView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        ZStack(alignment: .bottom) {
            switch app.authState {
            case let loggedIn as AuthState.LoggedIn:
                if loggedIn.session.mustAcceptTerms {
                    TermsView()
                } else {
                    MainTabView()
                        // after logging in as someone else no old data is shown
                        .id(loggedIn.session.userId)
                }
            case let loggedOut as AuthState.LoggedOut:
                LoginView(notice: loggedOut.message)
            default:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if let toast = app.toast {
                ToastView(text: toast)
                    .padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: app.toast)
    }
}

struct MainTabView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        TabView(selection: $app.tab) {
            ScheduleView()
                .tabItem { Label("Schedule", systemImage: "house") }
                .tag(AppModel.Tab.schedule)
            TrainingView()
                .tabItem { Label("Training", systemImage: "figure.dance") }
                .tag(AppModel.Tab.training)
            ProfileView()
                .tabItem { Label("Profile", systemImage: "person") }
                .badge(app.unread)
                .tag(AppModel.Tab.profile)
        }
        .task { await app.refreshUnread() }
        .sheet(item: Binding(
            get: { app.pendingInvite.map(InviteCode.init) },
            set: { if $0 == nil { app.pendingInvite = nil } }
        )) { invite in
            JoinTeacherSheet(code: invite.code)
        }
    }
}

struct InviteCode: Identifiable {
    let code: String
    var id: String { code }
}

struct ToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.black.opacity(0.85)))
            .padding(.horizontal, 24)
    }
}
