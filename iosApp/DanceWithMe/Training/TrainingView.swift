import Shared
import SwiftUI

/// Dance styles as tiles; a style shows its songs (YouTube playlists a teacher set) and TikTok videos.
struct TrainingView: View {
    @EnvironmentObject private var app: AppModel
    @StateObject private var model = TrainingModel()

    @State private var showMetronome = false

    private let columns = [GridItem(.adaptive(minimum: 160), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Training.shared.styles, id: \.name) { style in
                        NavigationLink(value: style.name) {
                            VStack(alignment: .leading, spacing: 0) {
                                DanceStyleArt(style: style.name, dotSize: 10)
                                    .frame(height: 110)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(style.name).font(.headline).foregroundStyle(.primary)
                                    Text(style.about)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2, reservesSpace: true)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(12)
                            }
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .navigationTitle("Choose your dance style")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { name in
                if let style = Training.shared.styles.first(where: { $0.name == name }) {
                    StyleDetailView(style: style, model: model)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showMetronome = true } label: { Image(systemName: "metronome") }
                        .accessibilityLabel("Metronome")
                }
            }
            .sheet(isPresented: $showMetronome) {
                NavigationStack {
                    MetronomeView(bpm: model.lastBpm)
                        .navigationTitle("Metronome")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) { Button("Close") { showMetronome = false } }
                        }
                }
            }
            // teacher changes show up whenever the Training tab is opened
            .task { await model.refresh(api: app.api) }
        }
    }
}

/// Training content of the server, songs per style and the TikTok videos.
@MainActor
final class TrainingModel: ObservableObject {

    enum Songs {
        case loading
        case loaded([YouTubeTrack])
        case failed(String)
    }

    @Published var content: TrainingContent?
    @Published var songs: [String: Songs] = [:]
    @Published var videos: [TrainingVideo] = []
    @Published var videosLoading = true
    @Published var videoError: String?
    /// BPM of the last song opened, for the metronome
    @Published var lastBpm: Double = 120

    private var loadedPlaylists: [String: [String]] = [:]

    func refresh(api: DanceWithMeApi) async {
        if let fresh = try? await api.trainingContent() { content = fresh }
        if videos.isEmpty {
            videosLoading = true
            do {
                videos = try await api.trainingVideos()
                videoError = nil
            } catch {
                videoError = errorText(error)
            }
            videosLoading = false
        }
    }

    /// Loads the songs of a style; nothing to do if these playlists are already loaded.
    func loadSongs(style: String, api: DanceWithMeApi, force: Bool = false) async {
        let playlists = Training.shared.playlistIdsFor(style: style, content: content)
        if !force, loadedPlaylists[style] == playlists, let current = songs[style], case .loaded = current { return }
        loadedPlaylists[style] = playlists
        songs[style] = .loading
        do {
            let tracks = try await api.youTubeSongs(playlistIds: playlists, apiKey: AppConfig.youTubeApiKey)
            songs[style] = .loaded(tracks)
        } catch {
            songs[style] = .failed(errorText(error))
        }
    }

    func tempo(_ videoId: String) -> SongTempo {
        Training.shared.tempoFor(videoId: videoId, content: content)
    }
}

private struct StyleDetailView: View {
    @EnvironmentObject private var app: AppModel

    let style: DanceStyle
    @ObservedObject var model: TrainingModel

    @State private var song: YouTubeTrack?
    @State private var video: TrainingVideo?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                DanceStyleArt(style: style.name)
                    .frame(height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal)
                Text(style.about)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)

                SectionTitle("Music Playlist")
                switch model.songs[style.name] ?? .loading {
                case .loading:
                    ProgressView().padding(.horizontal)
                case .failed(let message):
                    HStack {
                        Text("Could not load songs: \(message)").foregroundStyle(.red)
                        Button("Retry") { Task { await model.loadSongs(style: style.name, api: app.api, force: true) } }
                    }
                    .padding(.horizontal)
                case .loaded(let tracks):
                    if tracks.isEmpty {
                        Text("No songs for \(style.name) yet.").foregroundStyle(.secondary).padding(.horizontal)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 12) {
                                ForEach(tracks, id: \.videoId) { track in
                                    MusicCard(track: track, bpm: Int(model.tempo(track.videoId).bpm)) {
                                        model.lastBpm = Double(model.tempo(track.videoId).bpm)
                                        song = track
                                    }
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }

                SectionTitle("Videos").padding(.top, 20)
                let shorts = Training.shared.videosOf(style: style.name, videos: model.videos)
                if model.videosLoading {
                    ProgressView().padding(.horizontal)
                } else if let error = model.videoError {
                    Text("Could not load TikTok videos: \(error)").foregroundStyle(.red).padding(.horizontal)
                } else if shorts.isEmpty {
                    Text("No videos found for #\(style.name).").foregroundStyle(.secondary).padding(.horizontal)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        ForEach(shorts, id: \.id) { short in
                            ShortCard(video: short) { video = short }
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 32)
        }
        .navigationTitle(style.name)
        .task(id: model.content) { await model.loadSongs(style: style.name, api: app.api) }
        .sheet(item: $song) { track in
            MusicPlayerSheet(track: track, tempo: model.tempo(track.videoId))
        }
        .sheet(item: $video) { short in
            TikTokPlayerSheet(video: short)
        }
    }
}

extension YouTubeTrack: @retroactive Identifiable {
    public var id: String { videoId }
}

extension TrainingVideo: @retroactive Identifiable {}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.title2.bold()).padding(.horizontal)
    }
}

private struct MusicCard: View {
    let track: YouTubeTrack
    let bpm: Int
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                AsyncImage(url: URL(string: track.thumbnailUrl)) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color(.tertiarySystemFill)
                }
                .frame(width: 180, height: 101)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                Text(track.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.leading)
                Text("\(bpm) BPM").font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 180)
        }
        .buttonStyle(.plain)
    }
}

private struct ShortCard: View {
    let video: TrainingVideo
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: video.coverUrl.flatMap(URL.init(string:))) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    LinearGradient(colors: [Palette.course(video.category), .black], startPoint: .top, endPoint: .bottom)
                }
                .frame(height: 240)
                .frame(maxWidth: .infinity)
                .clipped()
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Image(systemName: "play.circle.fill").font(.title2)
                    Text(video.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                }
                .foregroundStyle(.white)
                .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}
