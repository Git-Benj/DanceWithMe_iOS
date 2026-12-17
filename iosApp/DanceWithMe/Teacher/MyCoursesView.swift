import Shared
import SwiftUI

/// The teacher's own running courses in the same week grid as the Schedule; tapping one opens the
/// same course sheet with a pencil to edit. "New course" adds one.
struct MyCoursesView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var courses: [AdminCourse]?
    @State private var error: String?
    @State private var opened: ScheduleSlot?
    @State private var editing: EditTarget?

    struct EditTarget: Identifiable {
        let course: AdminCourse?
        var id: String { course.map { "\($0.id)" } ?? "new" }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let courses {
                        let today = Dates.shared.todayIso()
                        let own = courses.filter { $0.canManage }
                        if let layout = WeekGrid.shared.layout(slots: MyCourses.shared.weeklySlots(courses: own, todayIso: today)) {
                            WeekGridView(layout: layout) { opened = $0 }
                                .padding(.trailing, 8)
                        } else {
                            Text("No running courses yet. Tap \"New course\" to add one.")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                        }
                        let others = MyCourses.shared.notOnGrid(courses: own, todayIso: today)
                        if !others.isEmpty {
                            Text("Ended or without weekly times").font(.headline).padding(.horizontal)
                            ForEach(others) { course in
                                Button {
                                    editing = EditTarget(course: course)
                                } label: {
                                    HStack(spacing: 12) {
                                        CourseBadge(name: course.course, size: 40)
                                        VStack(alignment: .leading) {
                                            Text(course.course).font(.subheadline.weight(.semibold))
                                            Text("\(Dates.shared.formatDate(isoDate: course.startDate)) – \(Dates.shared.formatDate(isoDate: course.endDate))")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "pencil")
                                    }
                                    .padding(.horizontal)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else if let error {
                        VStack {
                            Text(error).foregroundStyle(.red)
                            Button("Retry") { Task { await load() } }
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    }
                }
                .padding(.vertical)
            }
            .navigationTitle("My courses")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = EditTarget(course: nil) } label: { Label("New course", systemImage: "plus") }
                }
            }
            .task { await load() }
            .sheet(item: $opened) { slot in
                CourseDetailsSheet(slot: slot, onEdit: {
                    let course = courses?.first { $0.id == slot.courseId }
                    opened = nil
                    if let course {
                        Task {
                            try? await Task.sleep(nanoseconds: 400_000_000)
                            editing = EditTarget(course: course)
                        }
                    }
                })
            }
            .sheet(item: $editing) { target in
                CourseEditorView(course: target.course) {
                    Task { await load() }
                    app.reloadSchedule()
                }
            }
        }
    }

    private func load() async {
        do {
            courses = try await app.api.adminCourses()
            error = nil
        } catch {
            self.error = errorText(error)
        }
    }
}

/// New course or changes to one: name, teacher, assistants, dates and weekly times.
struct CourseEditorView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.dismiss) private var dismiss

    let course: AdminCourse?
    let onSaved: () -> Void

    @State private var name = ""
    @State private var teacher = PickedPerson()
    @State private var assistants: [PickedPerson] = []
    @State private var startDate = Date()
    @State private var endDate = Date().addingTimeInterval(90 * 24 * 3600)
    @State private var slots: [EditableSlot] = []
    @State private var originalSlots: [SlotInput] = []
    @State private var busy = false
    @State private var formError: String?
    @State private var confirmDelete = false
    @State private var loaded = false

    private var isNew: Bool { course == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Course name", text: $name)
                    PersonField(label: "Teacher", person: $teacher)
                    ForEach($assistants) { $person in
                        HStack {
                            PersonField(label: "Assistant", person: $person)
                            Button(role: .destructive) {
                                assistants.removeAll { $0.id == person.id }
                            } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Remove assistant")
                        }
                    }
                    Button(assistants.isEmpty ? "Add assistant" : "Add another assistant", systemImage: "plus") {
                        assistants.append(PickedPerson())
                    }
                }
                Section {
                    DatePicker("Start date", selection: $startDate, displayedComponents: .date)
                    DatePicker("End date", selection: $endDate, in: startDate..., displayedComponents: .date)
                }
                Section {
                    ForEach($slots) { $slot in
                        HStack {
                            Picker("Day", selection: $slot.day) {
                                ForEach(1...7, id: \.self) { Text(Dates.shared.shortDayName(number: Int32($0))).tag($0) }
                            }
                            .labelsHidden()
                            TextField("19:30", text: $slot.start)
                                .keyboardType(.numbersAndPunctuation)
                                .frame(width: 64)
                            Text("–")
                            TextField("20:30", text: $slot.end)
                                .keyboardType(.numbersAndPunctuation)
                                .frame(width: 64)
                            Spacer()
                            Button(role: .destructive) {
                                slots.removeAll { $0.id == slot.id }
                            } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless)
                        }
                    }
                    Button("Add weekly time", systemImage: "plus") {
                        slots.append(EditableSlot(day: 1, start: "", end: ""))
                    }
                } header: {
                    Text("Weekly times")
                } footer: {
                    if !isNew { Text("Changing the weekly times creates all future dates again.") }
                }
                if let formError {
                    Section { Text(formError).foregroundStyle(.red) }
                }
                if !isNew {
                    Section {
                        Button("Delete course", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "New course" : "Edit course")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    if busy { ProgressView() } else { Button("Save") { Task { await save() } } }
                }
            }
            .alert("Delete \(course?.course ?? "")?", isPresented: $confirmDelete) {
                Button("Delete", role: .destructive) { Task { await delete() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("All dates and sign-ups of this course are deleted.")
            }
            .onAppear(perform: fill)
        }
    }

    private func fill() {
        guard !loaded else { return }
        loaded = true
        guard let course else { return }
        name = course.course
        teacher = PickedPerson(personId: course.teacherId?.value, name: course.teacher ?? "")
        assistants = course.assistantList.map { PickedPerson(personId: $0.id?.value, name: $0.name) }
        startDate = Self.date(course.startDate) ?? startDate
        endDate = Self.date(course.endDate) ?? endDate
        originalSlots = ScheduleForm.shared.toInputs(slots: course.slotList)
        slots = originalSlots.map { EditableSlot(day: Int($0.day), start: $0.start, end: $0.end) }
    }

    private func save() async {
        let inputs = slots.map { SlotInput(day: Int32($0.day), start: $0.start, end: $0.end) }
        let input = CourseInput(
            name: name,
            teacher: teacher.name,
            startDate: Self.iso(startDate),
            endDate: Self.iso(endDate),
            slots: inputs,
            teacherId: teacher.personId.kotlin,
            assistants: assistants.map { PersonRef(id: $0.personId.kotlin, name: $0.name) }
        )
        let result = ScheduleForm.shared.validate(input: input, sendSlots: inputs != originalSlots, isNew: isNew)
        guard let request = result.request else {
            formError = result.error
            return
        }
        busy = true
        formError = nil
        defer { busy = false }
        do {
            if let course {
                _ = try await app.api.updateCourse(id: course.id, request: request)
            } else {
                _ = try await app.api.createCourse(request: request)
            }
            app.show(isNew ? "Course created" : "Course saved")
            onSaved()
            dismiss()
        } catch {
            formError = errorText(error)
        }
    }

    private func delete() async {
        guard let course else { return }
        busy = true
        defer { busy = false }
        do {
            _ = try await app.api.deleteCourse(id: course.id)
            app.show("Course deleted")
            onSaved()
            dismiss()
        } catch {
            formError = errorText(error)
        }
    }

    private static let isoFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func iso(_ date: Date) -> String { isoFormatter.string(from: date) }
    static func date(_ iso: String) -> Date? { isoFormatter.date(from: String(iso.prefix(10))) }
}

struct EditableSlot: Identifiable {
    let id = UUID()
    var day: Int
    var start: String
    var end: String
}

/// Teacher or assistant: an app user picked from the list, or just a typed name.
struct PickedPerson: Identifiable {
    let id = UUID()
    var personId: Int64?
    var name: String = ""
}

/// Name field with suggestions of app users; picking one links their photo.
struct PersonField: View {
    @EnvironmentObject private var app: AppModel

    let label: String
    @Binding var person: PickedPerson

    @State private var suggestions: [Person] = []
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                PersonAvatar(userId: person.personId, name: person.name.ifEmpty("?"), size: 28)
                TextField(label, text: Binding(
                    get: { person.name },
                    set: { text in
                        // typing again: only a name until someone is picked
                        if text != person.name { person.personId = nil }
                        person.name = text
                    }
                ))
                .focused($focused)
            }
            if focused && !suggestions.isEmpty {
                ForEach(suggestions.prefix(5)) { candidate in
                    Button {
                        person.personId = candidate.id
                        person.name = candidate.nickname
                        suggestions = []
                        focused = false
                    } label: {
                        HStack {
                            PersonAvatar(userId: candidate.hasPhoto ? candidate.id : nil, name: candidate.nickname, size: 24)
                            Text(candidate.nickname)
                        }
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
        .task(id: focused ? person.name : nil) {
            guard focused, person.personId == nil else {
                suggestions = []
                return
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
            suggestions = (try? await app.api.people(query: person.name)) ?? []
        }
    }
}
