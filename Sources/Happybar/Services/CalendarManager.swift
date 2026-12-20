import Combine
import EventKit
import Foundation
import os
import SwiftUI

struct CalendarEventItem: Identifiable, Hashable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let color: Color
}

@MainActor
final class CalendarManager: ObservableObject {
    static let shared = CalendarManager()

    @Published var selectedDate: Date = Date()
    @Published var events: [CalendarEventItem] = []
    @Published var isAuthorized: Bool = false
    @Published var authorizationStatus: EKAuthorizationStatus = .notDetermined

    private let store = EKEventStore()
    private var storeObserver: NSObjectProtocol?
    private var reloadTask: Task<Void, Never>?

    private init() {
        checkStatus()
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged,
            object: store,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleReload()
            }
        }
    }

    private func scheduleReload() {
        reloadTask?.cancel()
        reloadTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled else { return }
            self.loadEvents(for: self.selectedDate)
        }
    }

    func checkStatus() {
        let status = EKEventStore.authorizationStatus(for: .event)
        authorizationStatus = status
        isAuthorized = (status == .fullAccess)
        if isAuthorized {
            loadEvents(for: selectedDate)
        }
    }

    func requestAccess() {
        Task { @MainActor in
            do {
                let granted = try await store.requestFullAccessToEvents()
                isAuthorized = granted
                authorizationStatus = EKEventStore.authorizationStatus(for: .event)
                if granted {
                    loadEvents(for: selectedDate)
                }
            } catch {
                Logger(subsystem: "com.dompsk.happybar", category: "calendar").error("Calendar access error: \(error.localizedDescription)")
            }
        }
    }

    func selectDate(_ date: Date) {
        selectedDate = date
        SettingsManager.shared.performHaptic(.alignment)
        if isAuthorized {
            loadEvents(for: date)
        }
    }

    var writableCalendars: [EKCalendar] {
        store.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var defaultWritableCalendar: EKCalendar? {
        if let def = store.defaultCalendarForNewEvents, def.allowsContentModifications {
            return def
        }
        return writableCalendars.first
    }

    func requestAccessIfNeeded() async -> Bool {
        let status = EKEventStore.authorizationStatus(for: .event)
        authorizationStatus = status
        if status == .fullAccess {
            isAuthorized = true
            loadEvents(for: selectedDate)
            return true
        }
        do {
            let granted = try await store.requestFullAccessToEvents()
            isAuthorized = granted
            authorizationStatus = EKEventStore.authorizationStatus(for: .event)
            if granted {
                loadEvents(for: selectedDate)
            }
            return granted
        } catch {
            Logger(subsystem: "com.dompsk.happybar", category: "calendar").error("Calendar access error: \(error.localizedDescription)")
            return false
        }
    }

    func createEvent(title: String, start: Date, end: Date, isAllDay: Bool, location: String?, notes: String?, calendar: EKCalendar?) async -> Bool {
        guard isAuthorized else { return false }
        let targetCalendar = calendar ?? defaultWritableCalendar
        guard let targetCalendar else { return false }

        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = start
        event.endDate = max(start, end)
        event.isAllDay = isAllDay
        event.location = location
        event.notes = notes
        event.calendar = targetCalendar

        do {
            try store.save(event, span: .thisEvent)
            loadEvents(for: selectedDate)
            return true
        } catch {
            Logger(subsystem: "com.dompsk.happybar", category: "calendar").error("Create event error: \(error.localizedDescription)")
            return false
        }
    }

    func loadEvents(for date: Date) {
        guard isAuthorized else {
            events = []
            return
        }
        let cal = Calendar.current
        let start = cal.startOfDay(for: date)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return }

        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let ekEvents = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }

        let mapped = ekEvents.map { ev in
            let cgColor = ev.calendar?.cgColor
            let color = cgColor.map { Color(cgColor: $0) } ?? .blue
            let baseID = ev.eventIdentifier ?? UUID().uuidString
            let occurrenceID = "\(baseID)-\(ev.startDate.timeIntervalSince1970)"
            return CalendarEventItem(
                id: occurrenceID,
                title: ev.title ?? "Untitled",
                startDate: ev.startDate,
                endDate: ev.endDate,
                isAllDay: ev.isAllDay,
                color: color
            )
        }
        if events != mapped {
            events = mapped
        }
    }
}
