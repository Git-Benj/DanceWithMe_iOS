import Shared
import SwiftUI

/// School teachers and admins: YouTube playlists and TikTok videos per style,
/// and the tempo (BPM, where beat 1 starts) of each song.
struct TrainingEditorView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var style = "BACHATA"
    @State private var content: TrainingContent?
    @State private var songs: [YouTubeTrack] = []
    @State private var songsError: String?
    @State private var playlistInput = ""
    @State private var tiktokInput = ""
    @State private var busy = false
    @State private var error: String?
    @State private var editSong: YouTubeTrack?

    var body: some View {
        let styleContent = content?.forStyle(style: style)
        let styles = Training.shared.stylesOf(content: content)
        let label = styles.first { $0.code == style }?.name ?? style.capitalized
        NavigationStack {
            List {
                Section {
                    Picker("Style", selection: $style) {
                        ForEach(styles, id: \.code) { Text($0.name).tag($0.code) }
                    }
                    .pickerStyle(.menu)
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }

                Section {
                    let playlists = styleContent?.playlistList ?? []
                    if playlists.isEmpty {
                        Text("None yet: the default playlist is used.").foregroundStyle(.secondary)
                    }
                    ForEach(playlists, id: \.id) { playlist in
                        VStack(alignment: .leading) {
                            Text(playlist.title ?? playlist.playlistId)
                            Text(playlist.playlistId).font(.caption).foregroundStyle(.secondary)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                change("Playlist removed") { _ = try await app.api.deletePlaylist(id: playlist.id) }
                            }
                        }
                    }
                    AddRow(placeholder: "https://youtube.com/playlist?list=…", text: $playlistInput, busy: busy) {
                        let value = playlistInput.trimmingCharacters(in: .whitespaces)
                        change("Playlist added", onOk: { playlistInput = "" }) {
                            _ = try await app.api.addPlaylist(style: style, playlist: value, title: nil)
                        }
                    }
                } header: {
                    Text("YouTube playlists")
                } footer: {
                    Text("The songs of these playlists show up under \(label). Swipe to remove.")
                }

                Section {
                    let tiktoks = styleContent?.tiktokList ?? []
                    if tiktoks.isEmpty {
                        Text("None added here yet. Videos of the school account with #\(style.lowercased()) show up anyway.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(tiktoks, id: \.id) { video in
                        VStack(alignment: .leading) {
                            Text(video.title ?? "TikTok video")
                            Text(video.url).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) {
                                change("Video removed") { _ = try await app.api.deleteTikTok(id: video.id) }
                            }
                        }
                    }
                    AddRow(placeholder: "https://vm.tiktok.com/…", text: $tiktokInput, busy: busy) {
                        let value = tiktokInput.trimmingCharacters(in: .whitespaces)
                        change("Video added", onOk: { tiktokInput = "" }) {
                            _ = try await app.api.addTikTok(style: style, url: value, title: nil)
                        }
                    }
                } header: {
                    Text("TikTok videos")
                } footer: {
                    Text("Open the video in TikTok, tap Share › Copy link, paste it here.")
                }

                Section {
                    if let songsError {
                        Text(songsError).foregroundStyle(.red)
                    } else if songs.isEmpty {
                        Text("No songs: add a playlist first.").foregroundStyle(.secondary)
                    }
                    ForEach(songs, id: \.videoId) { song in
                        let tempo = Training.shared.tempoFor(videoId: song.videoId, content: content)
                        Button {
                            editSong = song
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(song.title).foregroundStyle(.primary).lineLimit(2)
                                Text(Tempo.shared.tempoText(tempo: tempo))
                                    .font(.caption)
                                    .foregroundStyle(tempo.setByTeacher ? Palette.accent : .secondary)
                            }
                        }
                    }
                } header: {
                    Text("Songs: tempo and beat 1")
                } footer: {
                    Text("Tap a song to set its BPM and where the first beat starts.")
                }
            }
            .navigationTitle("Training")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .task { await refresh() }
            .task(id: "\(style)-\(styleContent?.playlistList.count ?? -1)") { await loadSongs() }
            .sheet(item: $editSong) { song in
                SongTempoSheet(song: song, tempo: Training.shared.tempoFor(videoId: song.videoId, content: content)) {
                    Task { await refresh() }
                }
            }
        }
    }

    private func refresh() async {
        do {
            content = try await app.api.trainingContent()
            error = nil
            // the selected style may have been removed on the admin page
            let styles = Training.shared.stylesOf(content: content)
            if !styles.contains(where: { $0.code == style }), let first = styles.first { style = first.code }
        } catch {
            self.error = errorText(error)
        }
    }

    private func loadSongs() async {
        guard content != nil else { return }
        do {
            songs = try await app.api.songs(
                playlistIds: Training.shared.playlistIdsFor(style: style, content: content)
            )
            songsError = nil
        } catch {
            songs = []
            songsError = errorText(error)
        }
    }

    private func change(_ done: String, onOk: @escaping () -> Void = {}, _ block: @escaping () async throws -> Void) {
        busy = true
        error = nil
        Task {
            do {
                try await block()
                onOk()
                app.show(done)
                await refresh()
            } catch {
                self.error = errorText(error)
            }
            busy = false
        }
    }
}

private struct AddRow: View {
    let placeholder: String
    @Binding var text: String
    let busy: Bool
    let onAdd: () -> Void

    var body: some View {
        HStack {
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            Button("Add", action: onAdd)
                .disabled(busy || text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }
}

/// BPM and where beat 1 starts: typed in, tapped along, or "Beat 1 is now" while the song plays.
private struct SongTempoSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let song: YouTubeTrack
    let tempo: SongTempo
    let onSaved: () -> Void

    @StateObject private var player = YouTubePlayerModel()
    @State private var bpmText = ""
    @State private var offsetText = ""
    @State private var taps: [Int64] = []
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    YouTubePlayerView(videoId: song.videoId, model: player)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField("BPM", text: $bpmText).keyboardType(.numberPad)
                    Button("Tap along (\(taps.count))") {
                        let now = Int64(Date().timeIntervalSince1970 * 1000)
                        taps.append(now)
                        let bpm = Tempo.shared.bpmFromTaps(tapsMs: taps.map { KotlinLong(value: $0) })
                        if bpm > 0 { bpmText = "\(bpm)" }
                    }
                } header: {
                    Text("Tempo")
                } footer: {
                    Text("Tap at least 4 times on the beat while the song plays.")
                }
                Section {
                    TextField("Beat 1 at (s)", text: $offsetText).keyboardType(.decimalPad)
                    Button("Beat 1 is now") {
                        offsetText = Tempo.shared.formatOffsetSeconds(ms: Int32(player.clock.videoMs()))
                    }
                } header: {
                    Text("Beat 1")
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
                if tempo.setByTeacher {
                    Section {
                        Button("Reset", role: .destructive) { Task { await reset() } }
                    }
                }
            }
            .navigationTitle(song.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(busy)
                }
            }
            .onAppear {
                bpmText = "\(tempo.bpm)"
                offsetText = Tempo.shared.formatOffsetSeconds(ms: tempo.offsetMs)
            }
        }
    }

    private func save() async {
        guard let bpm = Tempo.shared.parseBpm(text: bpmText)?.int32Value else {
            error = "BPM must be a number from 40 to 250"
            return
        }
        guard let offset = Tempo.shared.parseOffsetSeconds(text: offsetText)?.int32Value else {
            error = "Beat 1 must be a number of seconds, e.g. 1.25"
            return
        }
        busy = true
        defer { busy = false }
        do {
            _ = try await app.api.saveTrack(videoId: song.videoId, bpm: bpm, offsetMs: offset)
            app.show("Tempo saved")
            onSaved()
            dismiss()
        } catch {
            self.error = errorText(error)
        }
    }

    private func reset() async {
        busy = true
        defer { busy = false }
        do {
            _ = try await app.api.deleteTrack(videoId: song.videoId)
            app.show("Tempo reset")
            onSaved()
            dismiss()
        } catch {
            self.error = errorText(error)
        }
    }
}
