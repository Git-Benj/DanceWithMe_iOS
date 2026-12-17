import Foundation

/// Values from the build settings (Config/*.xcconfig, secrets in Config/Secrets.xcconfig),
/// written into Info.plist at build time.
enum AppConfig {

    private static func value(_ key: String) -> String {
        let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // an unset build setting stays as "$(NAME)"
        return trimmed.hasPrefix("$(") ? "" : trimmed
    }

    /// The REST service on the Raspberry Pi, the same server as the Android app.
    static var apiBaseURL: String {
        let url = value("DWMApiBaseURL")
        let chosen = url.isEmpty ? "https://maternity-drained-spoken.ngrok-free.dev/api/" : url
        return chosen.hasSuffix("/") ? chosen : chosen + "/"
    }

    /// Invite links always point to the public server, also from debug builds.
    static var inviteServerURL: String {
        let url = value("DWMInviteServerURL")
        return url.isEmpty ? apiBaseURL : url
    }

    static var youTubeApiKey: String { value("DWMYouTubeApiKey") }

    /// Sign in with Google: the iOS OAuth client id; empty = no Google button.
    static var googleClientID: String { value("GIDClientID") }

    /// The "Web application" client id the server checks (same as Android's).
    static var googleServerClientID: String { value("GIDServerClientID") }

    static var deviceName: String {
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        return "Apple \(model)"
    }
}
