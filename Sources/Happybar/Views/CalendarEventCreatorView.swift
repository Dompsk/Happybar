import EventKit
import SwiftUI

struct CalendarEventCreatorView: View {
    @Binding var isPresented: Bool
    let date: Date

    @StateObject private var calManager = CalendarManager.shared
    @ObservedObject private var settings = SettingsManager.shared

    private var theme: HappybarTheme { settings.appTheme }

    private final class FormState: ObservableObject {
        @Published var title: String = ""
        @Published var isAllDay: Bool = false
        @Published var startDate: Date = Date()
        @Published var endDate: Date = Date()
        @Published var location: String = ""
        @Published var notes: String = ""
        @Published var selectedCalendarID: String? = nil
        @Published var errorMessage: String? = nil
        @Published var isSaving: Bool = false
    }
    @StateObject private var form = FormState()

    private let calendar = Calendar.current

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("New Event")
                .font(theme.font(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)

            // Title
            TextField("Title", text: $form.title)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))

            // Date (read-only)
            HStack {
                Text("Date")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text(dateString(for: date))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white)
            }

            // All-day toggle
            Toggle("All-day", isOn: $form.isAllDay)
                .toggleStyle(.switch)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
                .onChange(of: form.isAllDay) { _, newValue in
                    if newValue {
                        form.startDate = calendar.startOfDay(for: date)
                        form.endDate = calendar.date(byAdding: .day, value: 1, to: form.startDate) ?? form.startDate
                    } else {
                        form.startDate = dateAt(date, hour: 9, minute: 0)
                        form.endDate = dateAt(date, hour: 10, minute: 0)
                    }
                }

            // Times
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Start")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                    DatePicker("", selection: $form.startDate, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .disabled(form.isAllDay)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("End")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                    DatePicker("", selection: $form.endDate, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.compact)
                        .labelsHidden()
                        .disabled(form.isAllDay)
                }
            }
            .onChange(of: form.startDate) { _, newValue in
                guard !form.isAllDay else { return }
                if form.endDate < newValue {
                    form.endDate = newValue.addingTimeInterval(3600)
                }
            }
            .onChange(of: form.endDate) { _, newValue in
                guard !form.isAllDay else { return }
                if newValue < form.startDate {
                    form.endDate = form.startDate.addingTimeInterval(3600)
                }
            }

            // Location
            TextField("Location (optional)", text: $form.location)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))

            // Notes
            TextField("Notes (optional)", text: $form.notes, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .lineLimit(2...4)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))

            // Calendar picker
            if calManager.writableCalendars.isEmpty {
                Text("No writable calendars available")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.red.opacity(0.85))
            } else {
                Picker("Calendar", selection: $form.selectedCalendarID) {
                    ForEach(calManager.writableCalendars, id: \.calendarIdentifier) { cal in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(Color(cgColor: cal.cgColor))
                                .frame(width: 8, height: 8)
                            Text(cal.title)
                        }
                        .tag(Optional(cal.calendarIdentifier))
                    }
                }
                .pickerStyle(.menu)
                .font(.system(size: 11.5))
            }

            if let errorMessage = form.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.red.opacity(0.9))
            }

            // Actions
            HStack {
                Spacer()
                Button("Cancel") {
                    isPresented = false
                }
                .buttonStyle(NotchPressButtonStyle())
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))

                Button {
                    Task { await save() }
                } label: {
                    if form.isSaving {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Save")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                }
                .buttonStyle(NotchPressButtonStyle())
                .foregroundStyle(theme.isTerminal && canSave ? theme.canvas : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Capsule().fill(canSave ? theme.accentPrimary : Color.gray.opacity(0.4)))
                .disabled(!canSave || form.isSaving)
            }
        }
        .padding(12)
        .frame(maxWidth: 290)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.isTerminal ? AnyShapeStyle(theme.surface) : AnyShapeStyle(.ultraThinMaterial))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.isTerminal ? theme.borderStrong : Color.white.opacity(0.1), lineWidth: 1)
        )
        .onAppear {
            form.startDate = dateAt(date, hour: 9, minute: 0)
            form.endDate = dateAt(date, hour: 10, minute: 0)
            if form.selectedCalendarID == nil {
                form.selectedCalendarID = (calManager.defaultWritableCalendar?.calendarIdentifier) ?? calManager.writableCalendars.first?.calendarIdentifier
            }
        }
        .onExitCommand {
            isPresented = false
        }
    }

    private var canSave: Bool {
        !form.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !calManager.writableCalendars.isEmpty
            && (form.isAllDay || form.endDate >= form.startDate)
    }

    private func selectedCalendar() -> EKCalendar? {
        calManager.writableCalendars.first { $0.calendarIdentifier == form.selectedCalendarID }
    }

    private func save() async {
        form.isSaving = true
        form.errorMessage = nil
        let cal = selectedCalendar()
        let start: Date
        let end: Date
        if form.isAllDay {
            start = calendar.startOfDay(for: date)
            end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        } else {
            start = form.startDate
            end = form.endDate
        }
        let ok = await calManager.createEvent(
            title: form.title.trimmingCharacters(in: .whitespacesAndNewlines),
            start: start,
            end: end,
            isAllDay: form.isAllDay,
            location: form.location.isEmpty ? nil : form.location,
            notes: form.notes.isEmpty ? nil : form.notes,
            calendar: cal
        )
        form.isSaving = false
        if ok {
            isPresented = false
        } else {
            form.errorMessage = "Could not save event"
        }
    }

    private func dateString(for d: Date) -> String {
        let df = DateFormatter()
        df.dateStyle = .medium
        return df.string(from: d)
    }

    private func dateAt(_ d: Date, hour: Int, minute: Int) -> Date {
        var comps = calendar.dateComponents([.year, .month, .day], from: d)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps) ?? d
    }
}
