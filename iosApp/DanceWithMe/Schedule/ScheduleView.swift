import Shared
import SwiftUI

/// Weekly course timetable and the event calendar.
struct ScheduleView: View {
    @EnvironmentObject private var app: AppModel

    @State private var slots: [ScheduleSlot] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var events: [Event] = []
    @State private var eventsError = false
    @State private var selected: ScheduleSlot?
    @State private var joinTeacher = false
    /// typed in or scanned; offered once the sheet is closed
    @State private var joinCode: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    let layout = WeekGrid.shared.layout(slots: slots)
                    HStack {
                        Text(loaded && layout == nil ? "Join a teacher to see their courses here" : "Tap a course to see details and sign up")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button { joinTeacher = true } label: {
                            Label("Join teacher", systemImage: "person.badge.plus")
                                .font(.subheadline.weight(.semibold))
                                .fixedSize()
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                    }
                    .padding(.horizontal)

                    if let error {
                        VStack {
                            Text("Could not load schedule: \(error)")
                                .foregroundStyle(.red)
                                .multilineTextAlignment(.center)
                            Button("Retry") { Task { await loadSchedule() } }
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                    } else if !loaded {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    } else if let layout {
                        WeekGridView(layout: layout) { selected = $0 }
                            .padding(.trailing, 8)
                    }

                    Text("Event Calendar")
                        .font(.title2.bold())
                        .padding(.horizontal)
                        .padding(.top, 32)
                    if eventsError {
                        HStack {
                            Text("Could not load events").font(.footnote).foregroundStyle(.red)
                            Button("Retry") { Task { await loadEvents() } }.font(.footnote)
                        }
                        .padding(.horizontal)
                    }
                    EventCalendarView(events: events)
                        .padding(.horizontal)
                        .padding(.bottom, 40)
                }
            }
            .navigationTitle("Course Schedule")
            .refreshable {
                await loadSchedule()
                await loadEvents()
            }
            .task(id: app.scheduleVersion) { await loadSchedule() }
            .task { await loadEvents() }
            .sheet(item: $selected) { slot in
                CourseDetailsSheet(slot: currentVersion(of: slot), onChanged: { Task { await loadSchedule() } })
            }
            .sheet(isPresented: $joinTeacher, onDismiss: {
                if let code = joinCode { app.pendingInvite = code }
                joinCode = nil
            }) {
                JoinTeacherCodeSheet { code in
                    joinCode = code
                    joinTeacher = false
                }
            }
        }
    }

    /// after signing up the sheet shows "Sign off": always the latest state of the course
    private func currentVersion(of slot: ScheduleSlot) -> ScheduleSlot {
        slots.first { $0.courseId == slot.courseId && $0.startTime == slot.startTime } ?? slot
    }

    private func loadSchedule() async {
        do {
            slots = try await app.api.schedule()
            error = nil
        } catch {
            if !loaded { self.error = errorText(error) }
        }
        loaded = true
    }

    private func loadEvents() async {
        do {
            events = try await app.api.events()
            eventsError = false
        } catch {
            eventsError = true
        }
    }
}

extension ScheduleSlot: @retroactive Identifiable {
    public var id: String { "\(courseId)-\(dayOfWeek)-\(startTime)" }
}

/// The week as an hour grid: one line per full hour, each course covers exactly its time
/// (17:30–18:30 is half of two hours). Overlapping courses share the day's width.
/// Also used for the teacher's "My courses".
struct WeekGridView: View {
    let layout: WeekGrid.Layout
    let onTap: (ScheduleSlot) -> Void

    private let hourHeight: CGFloat = 56
    private let timeColumn: CGFloat = 44

    var body: some View {
        let days = layout.days.map { Int32(truncating: $0) }
        let hours = Int(layout.hours)
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                Spacer().frame(width: timeColumn)
                ForEach(days, id: \.self) { day in
                    Text(Dates.shared.shortDayName(number: day))
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
            }
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(0..<hours, id: \.self) { offset in
                        Text(WeekGrid.shared.hourLabel(hour: layout.firstHour + Int32(offset)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(width: timeColumn, height: hourHeight, alignment: .topLeading)
                            .padding(.leading, 6)
                    }
                }
                .frame(width: timeColumn)
                ForEach(days, id: \.self) { day in
                    GeometryReader { geo in
                        ForEach(layout.blocksOn(day: day), id: \.self) { block in
                            let width = geo.size.width / CGFloat(block.lanes)
                            let top = hourHeight * CGFloat(Int(block.startMinute) - Int(layout.firstHour) * 60) / 60
                            let height = hourHeight * CGFloat(block.endMinute - block.startMinute) / 60
                            CourseTile(
                                name: block.slot.course,
                                time: Dates.shared.formatTime(isoTime: block.slot.startTime),
                                signedUp: block.slot.signedUp
                            )
                            .padding(1)
                            .frame(width: width, height: height)
                            .offset(x: width * CGFloat(block.lane), y: top)
                            .onTapGesture { onTap(block.slot) }
                            .accessibilityAddTraits(.isButton)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: hourHeight * CGFloat(hours))
            .background(alignment: .top) {
                VStack(spacing: 0) {
                    ForEach(0...hours, id: \.self) { _ in
                        Divider().frame(height: 1)
                        Spacer().frame(height: hourHeight - 1)
                    }
                }
                .frame(height: hourHeight * CGFloat(hours), alignment: .top)
                .clipped()
            }
        }
    }
}
