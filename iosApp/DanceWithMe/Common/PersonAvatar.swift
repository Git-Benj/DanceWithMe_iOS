import Shared
import SwiftUI
import UIKit

/// Loads photos from the server with the login token (the server only gives them to logged-in users).
@MainActor
final class PhotoLoader {
    static let shared = PhotoLoader()

    private let cache = NSCache<NSString, UIImage>()
    /// photos the server does not have, so they are not asked for again and again
    private var missing = Set<String>()

    func image(url: String, token: String?) async -> UIImage? {
        if let cached = cache.object(forKey: url as NSString) { return cached }
        if missing.contains(url) { return nil }
        guard let target = URL(string: url) else { return nil }
        var request = URLRequest(url: target)
        request.setValue("true", forHTTPHeaderField: "ngrok-skip-browser-warning")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return nil }
        guard (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: data) else {
            missing.insert(url)
            return nil
        }
        cache.setObject(image, forKey: url as NSString)
        return image
    }

    func forget(url: String) {
        cache.removeObject(forKey: url as NSString)
        missing.remove(url)
    }
}

/// Round profile photo of an app user; the first letter of the name while loading,
/// when they have no photo, or when there is no user (name only).
struct PersonAvatar: View {
    @EnvironmentObject private var app: AppModel

    let userId: Int64?
    let name: String
    var size: CGFloat = 48
    /// set for the own photo (it changes)
    var url: String?

    @State private var image: UIImage?

    var body: some View {
        let photoUrl = url ?? userId.map { app.api.personPhotoUrl(userId: $0) }
        ZStack {
            Circle().fill(Palette.accent.opacity(0.15))
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased().ifEmpty("?"))
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(Palette.accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityLabel(name)
        .task(id: photoUrl) {
            image = nil
            if let photoUrl {
                image = await PhotoLoader.shared.image(url: photoUrl, token: app.api.token)
            }
        }
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}
