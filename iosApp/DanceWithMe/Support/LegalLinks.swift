import SwiftUI

/// Terms of use, privacy policy and the terms of YouTube. YouTube's rules for apps that use its player and
/// song lists ask for the last two: before someone uses the app (login) and at any time later (Profile).
enum LegalLinks {
    static let termsOfUse = URL(string: "https://git-benj.github.io/DanceWithMe_iOS/terms.html")!
    static let privacyPolicy = URL(string: "https://git-benj.github.io/DanceWithMe_iOS/privacy.html")!
    static let youTubeTerms = URL(string: "https://www.youtube.com/t/terms")!
    static let googlePrivacy = URL(string: "https://policies.google.com/privacy")!
}

/// Under the login and registration forms.
struct LegalConsentSection: View {
    var body: some View {
        Section {
            Link("Privacy Policy", destination: LegalLinks.privacyPolicy)
            Link("YouTube Terms of Service", destination: LegalLinks.youTubeTerms)
        } footer: {
            Text("By continuing you accept the Privacy Policy of 2 Tiempo and the YouTube Terms of Service.")
        }
    }
}

/// At the end of the Profile tab.
struct LegalLinksSection: View {
    var body: some View {
        Section("Legal") {
            Link("Terms of Use", destination: LegalLinks.termsOfUse)
            Link("Privacy Policy", destination: LegalLinks.privacyPolicy)
            Link("YouTube Terms of Service", destination: LegalLinks.youTubeTerms)
            Link("Google Privacy Policy", destination: LegalLinks.googlePrivacy)
        }
    }
}
