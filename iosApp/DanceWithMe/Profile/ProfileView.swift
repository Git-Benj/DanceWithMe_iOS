import PhotosUI
import Shared
import SwiftUI

/// Own photo and name, teacher mode, messages from teachers, own courses, event reminders, log out, delete account.
struct ProfileView: View {
    @EnvironmentObject private var app: AppModel
    @ObservedObject private var reminders = EventReminders.shared

    @State private var courses: [Course]?
    @State private var coursesError: String?
    @State private var messages: [InboxMessage] = []
    @State private var photoItem: PhotosPickerItem?
    @State private var uploading = false
    @State private var hasPhoto = false
    @State private var confirmLogout = false
    @State private var showDeleteAccount = false
    @State private var showBlocked = false
    @State private var signOff: Course?
    @State private var switching = false
    @State private var sheet: TeacherSheet?

    enum TeacherSheet: String, Identifiable {
        case courses, students, invite, training
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 8) {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            ZStack(alignment: .bottomTrailing) {
                                OwnPhoto(hasPhoto: $hasPhoto)
                                Image(systemName: "camera.fill")
                                    .font(.caption)
                                    .foregroundStyle(.white)
                                    .frame(width: 28, height: 28)
                                    .background(Circle().fill(Palette.accent))
                                if uploading { ProgressView().frame(width: 140, height: 140) }
                            }
                        }
                        .disabled(uploading)
                        .accessibilityLabel("Change photo")
                        if hasPhoto {
                            Button("Remove photo") { Task { await removePhoto() } }
                                .font(.footnote)
                        }
                        Text(app.session?.nickname ?? "").font(.title2.bold())
                        Text("Logged in as \(app.session?.email ?? "")")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                .buttonStyle(.plain)

                TeacherModeSection(switching: $switching, onOpen: { sheet = $0 })

                if !messages.isEmpty {
                    Section("Messages") {
                        ForEach(messages) { message in
                            MessageRow(message: message) { Task { await reload() } }
                        }
                    }
                }

                Section("Courses you signed up for") {
                    if let courses {
                        if courses.isEmpty {
                            Text("You have not signed up for any course yet. Find one in the Schedule.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(courses) { course in
                            HStack(spacing: 12) {
                                CourseBadge(name: course.course, size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(course.course).font(.headline)
                                    Text("\(Dates.shared.formatDate(isoDate: course.startDate)) – \(Dates.shared.formatDate(isoDate: course.endDate))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if let teacher = course.teacher {
                                        Text("Teacher: \(teacher)").font(.caption)
                                    }
                                }
                                Spacer()
                                Button("Sign Off") { signOff = course }
                                    .font(.footnote)
                                    .buttonStyle(.bordered)
                            }
                        }
                    } else if let coursesError {
                        HStack {
                            Text("Could not load courses: \(coursesError)").foregroundStyle(.red)
                            Button("Retry") { Task { await loadCourses() } }
                        }
                    } else {
                        ProgressView()
                    }
                }

                let upcoming = reminders.events.compactMap { event in
                    EventTimes.shared.reminderLine(event: event, todayIso: Dates.shared.todayIso()).map { (event, $0) }
                }
                if !upcoming.isEmpty {
                    Section("Reminders") {
                        ForEach(upcoming, id: \.0.id) { event, line in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(event.event).font(.headline)
                                Text(line).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .swipeActions {
                                Button("Remove", role: .destructive) { reminders.remove(event.id) }
                            }
                        }
                    }
                }

                Section {
                    Button("Log out", role: .destructive) { confirmLogout = true }
                }

                Section {
                    Button("Blocked people") { showBlocked = true }
                }

                Section {
                    Button("Delete account", role: .destructive) { showDeleteAccount = true }
                }

                LegalLinksSection()
            }
            .navigationTitle("Profile")
            .refreshable {
                await loadCourses()
                await loadMessages()
            }
            .task { await loadCourses() }
            .task(id: app.scheduleVersion) { await loadMessages() }
            .onChange(of: photoItem) { _, item in
                if let item { Task { await upload(item) } }
            }
            .alert("Log out?", isPresented: $confirmLogout) {
                Button("Log out", role: .destructive) { Task { _ = try? await app.api.logout() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your saved login is deleted from this iPhone. You need your e-mail and password to log in again.")
            }
            .alert("Sign off from \(signOff?.course ?? "")?", isPresented: Binding(
                get: { signOff != nil }, set: { if !$0 { signOff = nil } }
            )) {
                Button("Sign Off", role: .destructive) {
                    if let course = signOff { Task { await signOffFrom(course) } }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You can sign up again any time from the Schedule.")
            }
            .sheet(isPresented: $showDeleteAccount) { DeleteAccountView() }
            .sheet(isPresented: $showBlocked, onDismiss: { Task { await reload() } }) { BlockedPeopleView() }
            .sheet(item: $sheet) { which in
                switch which {
                case .courses: MyCoursesView()
                case .students: MyStudentsView()
                case .invite: InviteView()
                case .training: TrainingEditorView()
                }
            }
        }
    }

    /// after blocking or unblocking someone
    private func reload() async {
        await loadCourses()
        await loadMessages()
    }

    private func loadCourses() async {
        do {
            courses = try await app.api.myCourses()
            coursesError = nil
        } catch {
            if courses == nil { coursesError = errorText(error) }
        }
    }

    /// messages from teachers: fetch new ones when the tab opens; seen = read (badge goes away)
    private func loadMessages() async {
        guard let inbox = try? await app.api.inbox() else { return }
        messages = inbox.messageList
        if inbox.unread > 0 {
            _ = try? await app.api.markMessagesRead()
        }
        app.unread = 0
    }

    private func signOffFrom(_ course: Course) async {
        do {
            _ = try await app.api.signOff(courseId: course.id)
            app.show("Signed off from \(course.course)")
            app.reloadSchedule()
            await loadCourses()
        } catch {
            app.show(errorText(error))
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        defer {
            uploading = false
            photoItem = nil
        }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data),
              let jpeg = image.scaledDown(maxSide: 1024).jpegData(compressionQuality: 0.85) else {
            app.show("Could not read the photo")
            return
        }
        guard let url = URL(string: app.api.ownPhotoUploadUrl()) else { return }
        let boundary = "DanceWithMe-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("true", forHTTPHeaderField: "ngrok-skip-browser-warning")
        if let token = app.api.token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"profile.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
        body.append(jpeg)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        do {
            let (answer, response) = try await URLSession.shared.upload(for: request, from: body)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) {
                app.photoVersion += 1
                app.show("Profile photo updated")
            } else {
                app.show(ApiErrors.shared.message(code: Int32(status), body: String(data: answer, encoding: .utf8)))
            }
        } catch {
            app.show("No connection to the server")
        }
    }

    private func removePhoto() async {
        do {
            _ = try await app.api.deletePhoto()
            app.photoVersion += 1
            app.show("Profile photo removed")
        } catch {
            app.show(errorText(error))
        }
    }
}

private struct OwnPhoto: View {
    @EnvironmentObject private var app: AppModel
    @Binding var hasPhoto: Bool
    @State private var image: UIImage?

    var body: some View {
        let url = app.api.ownPhotoUrl(version: Int32(app.photoVersion))
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 140, height: 140)
        .clipShape(Circle())
        .task(id: url) {
            image = await PhotoLoader.shared.image(url: url, token: app.api.token)
            hasPhoto = image != nil
        }
    }
}

/// A message from a teacher; new ones (unread when the tab opened) stand out.
private struct MessageRow: View {
    let message: InboxMessage
    let onBlocked: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PersonAvatar(userId: message.fromId?.value, name: message.from, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(Messages.shared.fromLabel(message: message)).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(Messages.shared.sentLabel(sentAt: message.sentAt, nowEpochSeconds: nil, zoneId: nil))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(message.text).font(.body)
            }
            PersonMenu(userId: message.fromId?.value, name: message.from, messageId: message.id, onBlocked: onBlocked)
        }
        .listRowBackground(message.read ? nil : Palette.accent.opacity(0.12))
    }
}

/// Switch between student and teacher; in teacher mode: own courses (and the training content for school teachers).
private struct TeacherModeSection: View {
    @EnvironmentObject private var app: AppModel
    @Binding var switching: Bool
    let onOpen: (ProfileView.TeacherSheet) -> Void

    var body: some View {
        let session = app.session
        let teacherMode = session?.teacherModeOn ?? false
        Section {
            Toggle(isOn: Binding(get: { teacherMode }, set: { enabled in Task { await setMode(enabled) } })) {
                Label("Teacher mode", systemImage: "graduationcap")
                    .font(.headline)
            }
            .disabled(switching)
            if teacherMode {
                HStack(spacing: 8) {
                    TeacherButton(title: "My courses", icon: "calendar") { onOpen(.courses) }
                    TeacherButton(title: "My students", icon: "person.3") { onOpen(.students) }
                    TeacherButton(title: "Invite", icon: "qrcode") { onOpen(.invite) }
                }
                if session?.isTeacher == true {
                    TeacherButton(title: "Training", icon: "music.note") { onOpen(.training) }
                }
            }
        }
    }

    private func setMode(_ enabled: Bool) async {
        switching = true
        defer { switching = false }
        do {
            _ = try await app.api.setTeacherMode(enabled: enabled)
            app.reloadSchedule()
            app.show(enabled ? "Teacher mode on" : "Student mode on")
        } catch {
            app.show(errorText(error))
        }
    }
}

private struct TeacherButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
    }
}

extension UIImage {
    /// at most [maxSide] points wide or high, for uploads
    func scaledDown(maxSide: CGFloat) -> UIImage {
        let largest = max(size.width, size.height)
        guard largest > maxSide else { return self }
        let scale = maxSide / largest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
