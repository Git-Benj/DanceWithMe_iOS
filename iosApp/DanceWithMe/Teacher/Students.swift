import Shared
import SwiftUI

/// All students of the teacher's own courses, each once, with a "paid" tick per course.
struct MyStudentsView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var students: [MyCourses.Student]?
    @State private var error: String?
    @State private var opened: MyCourses.Student?
    @State private var writing = false

    var body: some View {
        NavigationStack {
            List {
                if let students {
                    Section {
                        ForEach(students, id: \.userId) { student in
                            Button {
                                opened = student
                            } label: {
                                HStack(spacing: 12) {
                                    PersonAvatar(userId: student.hasPhoto ? student.userId : nil, name: student.nickname, size: 44)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(student.nickname).foregroundStyle(.primary)
                                        Text(student.courses.map { $0.paid ? "\($0.course) · paid" : $0.course }.joined(separator: ", "))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if student.unpaid > 0 {
                                        Text("\(student.unpaid) not paid")
                                            .font(.caption2)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(Color.orange.opacity(0.2)))
                                    }
                                }
                            }
                        }
                    } footer: {
                        Text(MyCourses.shared.summary(students: students))
                    }
                } else if let error {
                    Text(error).foregroundStyle(.red)
                    Button("Retry") { Task { await load() } }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("My students")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { writing = true } label: { Label("Message all", systemImage: "paperplane") }
                        .disabled(students?.isEmpty ?? true)
                }
            }
            .refreshable { await load() }
            .task { await load() }
            .sheet(item: $opened) { student in
                StudentDetailsSheet(
                    student: student,
                    onPaid: { courseId, paid in await setPaid(userId: student.userId, courseId: courseId, paid: paid) },
                    onBlocked: { Task { await load() } }
                )
            }
            .sheet(isPresented: $writing) {
                SendMessageSheet(courseId: nil, userId: nil, to: "All your students")
            }
        }
    }

    private func load() async {
        do {
            students = try await app.api.myStudents()
            error = nil
        } catch {
            self.error = errorText(error)
        }
    }

    /// returns false when saving failed (the sheet then undoes its tick)
    private func setPaid(userId: Int64, courseId: Int64, paid: Bool) async -> Bool {
        guard let before = students else { return false }
        students = MyCourses.shared.withPaid(students: before, userId: userId, courseId: courseId, paid: paid)
        do {
            _ = try await app.api.setPaid(courseId: courseId, userId: userId, paid: paid)
            return true
        } catch {
            students = before
            app.show(errorText(error))
            return false
        }
    }
}

extension MyCourses.Student: @retroactive Identifiable {
    public var id: Int64 { userId }
}

/// One student: photo, name, e-mail and their courses (tap to tick paid),
/// with a message in the app or an e-mail to this student only.
struct StudentDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State var student: MyCourses.Student
    /// saves the tick; false = it failed
    let onPaid: (Int64, Bool) async -> Bool
    let onBlocked: () -> Void

    @State private var writing = false
    @State private var saving: Int64?

    init(student: MyCourses.Student, onPaid: @escaping (Int64, Bool) async -> Bool, onBlocked: @escaping () -> Void) {
        _student = State(initialValue: student)
        self.onPaid = onPaid
        self.onBlocked = onBlocked
    }

    /// for the course sheet, where saving happens there
    init(student: MyCourses.Student, onPaid: @escaping (Int64, Bool) -> Void, onBlocked: @escaping () -> Void) {
        self.init(student: student, onPaid: { courseId, paid in
            onPaid(courseId, paid)
            return true
        }, onBlocked: onBlocked)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 8) {
                        PersonAvatar(userId: student.hasPhoto ? student.userId : nil, name: student.nickname, size: 96)
                        Text(student.nickname).font(.title2.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                }
                Section("E-mail") {
                    Text(student.email ?? "No e-mail address")
                        .foregroundStyle(student.email == nil ? .secondary : .primary)
                        .textSelection(.enabled)
                }
                Section {
                    ForEach(student.courses, id: \.courseId) { enrolment in
                        Toggle(isOn: Binding(
                            get: { enrolment.paid },
                            set: { paid in Task { await toggle(courseId: enrolment.courseId, paid: paid) } }
                        )) {
                            HStack {
                                CourseBadge(name: enrolment.course, size: 28)
                                Text(enrolment.course)
                            }
                        }
                        .disabled(saving == enrolment.courseId)
                    }
                } header: {
                    Text("Courses")
                } footer: {
                    Text("Switch on when the student has paid.")
                }
                Section {
                    Button { writing = true } label: { Label("Message", systemImage: "paperplane") }
                    if let email = student.email, let url = URL(string: "mailto:\(email)") {
                        Button { openURL(url) } label: { Label("E-mail", systemImage: "envelope") }
                    }
                }
            }
            .navigationTitle(student.nickname)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    PersonMenu(userId: student.userId, name: student.nickname) {
                        dismiss()
                        onBlocked()
                    }
                }
            }
            .sheet(isPresented: $writing) {
                SendMessageSheet(courseId: nil, userId: student.userId, to: student.nickname)
            }
        }
    }

    private func toggle(courseId: Int64, paid: Bool) async {
        let before = student
        student = MyCourses.shared.withPaid(students: [student], userId: student.userId, courseId: courseId, paid: paid).first ?? student
        saving = courseId
        let saved = await onPaid(courseId, paid)
        if !saved { student = before }
        saving = nil
    }
}

/// Write a message to students: one student, those of one course, or all of the teacher's students.
/// They see it in their Profile tab.
struct SendMessageSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let courseId: Int64?
    let userId: Int64?
    /// who gets it, e.g. "All your students" or "Students of Salsa 1"
    let to: String

    @State private var text = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        let sendable = Messages.shared.sendable(text: text)
        NavigationStack {
            Form {
                Section {
                    TextField("e.g. No class next Monday", text: $text, axis: .vertical)
                        .lineLimit(4...12)
                        .onChange(of: text) { _, new in
                            if new.count > 2000 { text = String(new.prefix(2000)) }
                        }
                } header: {
                    Text("To: \(to)")
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(busy ? "Sending…" : "Send") {
                        if let sendable { Task { await send(sendable) } }
                    }
                    .disabled(sendable == nil || busy)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func send(_ message: String) async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            let response = try await app.api.sendMessage(courseId: courseId.kotlin, userId: userId.kotlin, text: message)
            app.show(Messages.shared.sentToast(recipients: response.recipients))
            dismiss()
        } catch {
            self.error = errorText(error)
        }
    }
}
