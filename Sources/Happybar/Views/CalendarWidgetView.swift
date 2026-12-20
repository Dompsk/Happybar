import SwiftUI

struct CalendarWidgetView: View {
    @StateObject private var calManager = CalendarManager.shared
    @ObservedObject private var settings = SettingsManager.shared

    private var theme: HappybarTheme { settings.appTheme }

    private final class CreatorVisibility: ObservableObject {
        @Published var show = false
    }
    @StateObject private var creator = CreatorVisibility()

    private let calendar = Calendar.current

    private var daysStrip: [Date] {
        let today = calendar.startOfDay(for: Date())
        return (-3...10).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: today)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Month & Year header + Today button
            HStack(alignment: .firstTextBaseline) {
                Text(monthYearString(for: calManager.selectedDate))
                    .font(theme.font(size: 12.5, weight: .semibold))
                    .foregroundStyle(theme.textPrimary)
                    .onTapGesture {
                        if calManager.isAuthorized { creator.show = true }
                    }
                Spacer()
                if !calendar.isDateInToday(calManager.selectedDate) {
                    Button("Today") {
                        calManager.selectDate(Date())
                    }
                    .buttonStyle(NotchPressButtonStyle())
                    .font(theme.font(size: 10, weight: .medium))
                    .foregroundStyle(theme.accentPrimary)
                }
                if calManager.isAuthorized {
                    Button {
                        creator.show = true
                    } label: {
                        Image(systemName: "plus.circle")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(theme.accentPrimary)
                    }
                    .buttonStyle(NotchPressButtonStyle())
                    .popover(isPresented: $creator.show, arrowEdge: .top) {
                        CalendarEventCreatorView(isPresented: $creator.show, date: calManager.selectedDate)
                    }
                }
            }

            // Horizontal boringNotch-style day strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(daysStrip, id: \.self) { day in
                        let isSelected = calendar.isDate(day, inSameDayAs: calManager.selectedDate)
                        let isToday = calendar.isDateInToday(day)

                        Button {
                            calManager.selectDate(day)
                        } label: {
                            VStack(spacing: 2) {
                                Text(weekdayShort(for: day))
                                    .font(theme.font(size: 8.5, weight: .medium))
                                    .foregroundStyle(isSelected ? (theme.isTerminal ? theme.canvas : .white) : theme.textMuted)
                                Text("\(calendar.component(.day, from: day))")
                                    .font(theme.font(size: 12, weight: isSelected || isToday ? .bold : .medium))
                                    .foregroundStyle(isSelected ? (theme.isTerminal ? theme.canvas : .white) : (isToday ? theme.accentPrimary : theme.textPrimary.opacity(0.88)))
                            }
                            .frame(width: 28, height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? theme.accentPrimary : Color.clear)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(NotchPressButtonStyle())
                    }
                }
            }

            // Events list for selected date
            if !calManager.isAuthorized {
                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.accentPrimary)
                    Text("Connect Calendar")
                        .font(theme.font(size: 10.5, weight: .medium))
                        .foregroundStyle(theme.textPrimary.opacity(0.85))
                    Spacer()
                    Button("Allow") {
                        calManager.requestAccess()
                    }
                    .buttonStyle(NotchPressButtonStyle())
                    .font(theme.font(size: 10, weight: .semibold))
                    .foregroundStyle(theme.isTerminal ? theme.canvas : .white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(theme.accentPrimary))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.clear))
            } else if calManager.events.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.35))
                    Text("No events")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 2)
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 4) {
                        ForEach(calManager.events.prefix(4)) { event in
                            HStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(event.color)
                                    .frame(width: 3, height: 14)
                                Text(event.title)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.9))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                Text(event.isAllDay ? "All day" : timeString(for: event.startDate))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.45))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.clear))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: calManager.selectedDate) { _, _ in
            guard creator.show else { return }
            creator.show = false
            DispatchQueue.main.async {
                creator.show = true
            }
        }
    }

    private static let monthYearFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MMM yyyy"
        return df
    }()

    private static let weekdayFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "EEE"
        return df
    }()

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    private func monthYearString(for date: Date) -> String {
        Self.monthYearFormatter.string(from: date)
    }

    private func weekdayShort(for date: Date) -> String {
        Self.weekdayFormatter.string(from: date)
    }

    private func timeString(for date: Date) -> String {
        Self.timeFormatter.string(from: date)
    }
}
