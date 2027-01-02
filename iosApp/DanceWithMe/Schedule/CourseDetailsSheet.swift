import Shared
import SwiftUI

/// A course of the timetable: time, teacher, assistants; sign up / off.
/// For the course's teachers: who signed up, who has paid, and a message to them.
struct CourseDetailsSheet: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let slot: ScheduleSlot
    var onChanged: () -> Void = {}
    /// set for the teacher's own courses: a pencil opens the course editor
    var onEdit: (() -> Void)?

    @State private var busy = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        CourseBadge(name: slot.course)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(Dates.shared.formatTime(isoTime: slot.startTime)) – \(Dates.shared.formatTime(isoTime: slot.endTime))")
                                .font(.headline)
                                .foregroundStyle(Palette.accent)
                            Text("\(Dates.shared.formatDate(isoDate: slot.startDate)) – \(Dates.shared.formatDate(isoDate: slot.endDate))")
                                .font(.subheadline)
                        }
                    }
                    if slot.signedUp {
                        Label("You are signed up for this course", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(Palette.accent)
                    }
                }

                Section("Teacher") {
                    PersonRow(userId: slot.teacherId?.value, name: slot.teacher ?? "To be announced", onBlocked: closeAfterBlock)
                }

                let assistants = slot.assistantList
                if !assistants.isEmpty {
                    Section(assistants.count == 1 ? "Assistant" : "Assistants") {
                        ForEach(Array(assistants.enumerated()), id: \.offset) { _, person in
                            PersonRow(userId: person.id?.value, name: person.name, onBlocked: closeAfterBlock)
                        }
                    }
                }

                if slot.teaching {
                    CourseStudentsSection(courseId: slot.courseId, courseName: slot.course)
                } else {
                    Section {
                        if slot.signedUp {
                            Button("Sign Off", role: .destructive) { Task { await signOff() } }
                                .disabled(busy)
                        } else {
                            Button {
                                Task { await signUp() }
                            } label: {
                                HStack {
                                    Spacer()
                                    if busy { ProgressView() } else { Text("Sign Up").bold() }
                                    Spacer()
                                }
                            }
                            .disabled(busy)
                        }
                    }
                }
            }
            .navigationTitle(slot.course)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if let onEdit {
                    ToolbarItem(placement: .primaryAction) {
                        Button { onEdit() } label: { Image(systemName: "pencil") }
                            .accessibilityLabel("Edit course")
                    }
                }
            }
        }
    }

    /// the course is gone from the schedule, or has other people now
    private func closeAfterBlock() {
        onChanged()
        dismiss()
    }

    private func signUp() async {
        busy = true
        defer { busy = false }
        do {
            _ = try await app.api.signUp(courseId: slot.courseId)
            app.show("Successfully signed up for \(slot.course)")
            onChanged()
        } catch {
            app.show(errorText(error))
        }
    }

    private func signOff() async {
        busy = true
        defer { busy = false }
        do {
            _ = try await app.api.signOff(courseId: slot.courseId)
            app.show("Signed off from \(slot.course)")
            onChanged()
        } catch {
            app.show(errorText(error))
        }
    }
}

struct PersonRow: View {
    let userId: Int64?
    let name: String
    var onBlocked: () -> Void = {}

    var body: some View {
        HStack(spacing: 12) {
            PersonAvatar(userId: userId, name: name, size: 56)
            Text(name)
            Spacer()
            PersonMenu(userId: userId, name: name, onBlocked: onBlocked)
        }
    }
}

/// Sign-ups of the course with a "Paid" tick per student; saved right away.
struct CourseStudentsSection: View {
    @EnvironmentObject private var app: AppModel

    let courseId: Int64
    let courseName: String

    @State private var students: [CourseStudent]?
    @State private var error: String?
    @State private var saving: Int64?
    @State private var opened: CourseStudent?
    @State private var writing = false

    var body: some View {
        Section {
            if let students {
                ForEach(students, id: \.userId) { student in
                    HStack {
                        Button {
                            opened = student
                        } label: {
                            HStack(spacing: 12) {
                                PersonAvatar(userId: student.hasPhoto ? student.userId : nil, name: student.nickname, size: 44)
                                Text(student.nickname).foregroundStyle(.primary)
                            }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Toggle("Paid", isOn: Binding(
                            get: { student.paid },
                            set: { setPaid(userId: student.userId, paid: $0) }
                        ))
                        .toggleStyle(PaidToggleStyle())
                        .disabled(saving == student.userId)
                    }
                }
                if !students.isEmpty {
                    Button {
                        writing = true
                    } label: {
                        Label("Message these students", systemImage: "paperplane")
                    }
                }
            } else if error == nil {
                ProgressView()
            }
            if let error {
                Text(error).foregroundStyle(.red)
            }
        } header: {
            Text("Students")
        } footer: {
            if let students { Text(CourseStudents.shared.summary(students: students)) }
        }
        .task(id: courseId) {
            do { students = try await app.api.students(courseId: courseId) } catch { self.error = errorText(error) }
        }
        .sheet(item: $opened) { student in
            StudentDetailsSheet(
                student: MyCourses.shared.ofCourse(courseId: courseId, courseName: courseName, student: currentVersion(of: student)),
                onPaid: { _, paid in setPaid(userId: student.userId, paid: paid) },
                onBlocked: { students = students?.filter { $0.userId != student.userId } }
            )
        }
        .sheet(isPresented: $writing) {
            SendMessageSheet(courseId: courseId, userId: nil, to: "Students of \(courseName)")
        }
    }

    private func currentVersion(of student: CourseStudent) -> CourseStudent {
        students?.first { $0.userId == student.userId } ?? student
    }

    /// show the tick at once, undo it if saving fails
    private func setPaid(userId: Int64, paid: Bool) {
        guard let before = students else { return }
        students = CourseStudents.shared.withPaid(students: before, userId: userId, paid: paid)
        saving = userId
        error = nil
        Task {
            do {
                _ = try await app.api.setPaid(courseId: courseId, userId: userId, paid: paid)
            } catch {
                students = before
                self.error = errorText(error)
            }
            saving = nil
        }
    }
}

extension CourseStudent: @retroactive Identifiable {
    public var id: Int64 { userId }
}

/// "Paid" with a tick box, like the Android check box.
struct PaidToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 4) {
                configuration.label.font(.caption)
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(configuration.isOn ? Palette.accent : .secondary)
            }
        }
        .buttonStyle(.plain)
    }
}
