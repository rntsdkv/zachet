import SwiftUI
import SwiftData

enum CalendarMode: String, CaseIterable, Identifiable {
    case upcoming, day, week, month
    var id: String { rawValue }
    var title: String {
        switch self {
        case .upcoming: "Ближайшие"
        case .day: "День"
        case .week: "Неделя"
        case .month: "Месяц"
        }
    }
}

struct CalendarScreen: View {
    @Environment(ScheduleStore.self) private var schedule
    @Environment(\.modelContext) private var context
    @AppStorage("calendarMode") private var mode: CalendarMode = .week
    @State private var date = Date.now
    @State private var selectedItem: AgendaItem?
    @State private var showFilter = false
    @State private var newEvent: CustomEvent?
    private var agenda = AgendaQuery()

    var body: some View {
        let data = agenda.data
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Вид", selection: $mode) {
                    ForEach(CalendarMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                if mode != .upcoming {
                    header
                }

                switch mode {
                case .upcoming:
                    UpcomingList(data: data, onSelect: { selectedItem = $0 })
                case .day:
                    TimelineGrid(days: [date], data: data, hourHeight: 64, onSelect: { selectedItem = $0 }, onDayTap: nil)
                        .gesture(swipe { shift($0) })
                case .week:
                    TimelineGrid(days: weekDays, data: data, hourHeight: 46, onSelect: { selectedItem = $0 },
                                 onDayTap: { date = $0; mode = .day })
                        .gesture(swipe { shift($0) })
                case .month:
                    MonthView(month: date, selected: $date, data: data, onSelect: { selectedItem = $0 })
                        .gesture(swipe { shift($0) })
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Календарь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showFilter = true
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        let slot = PairSlot.all[2].interval(on: date)
                        let e = CustomEvent(title: "Консультация", start: slot.start, end: slot.end)
                        context.insert(e)
                        newEvent = e
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .refreshable { await schedule.refresh() }
            .sheet(item: $selectedItem) { AgendaDetailSheet(item: $0) }
            .sheet(item: $newEvent) { CustomEventEditor(event: $0, isNew: true) }
            .sheet(isPresented: $showFilter) { FilterSheet(subjects: schedule.subjectNames) }
            #if DEBUG
            .onAppear {
                // Debug hook: `-openFirstClass YES` opens the next class card.
                guard UserDefaults.standard.bool(forKey: "openFirstClass") else { return }
                selectedItem = data.items(from: .now, to: .now.addingTimeInterval(14 * 86400)).first { $0.kind != nil }
            }
            #endif
        }
    }

    private var header: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }
            Spacer()
            Text(headerTitle).font(.headline).contentTransition(.numericText())
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right") }
        }
        .overlay(alignment: .trailing) {
            if !Calendar.ru.isDate(date, inSameDayAs: .now) {
                Button("Сегодня") { withAnimation { date = .now } }
                    .font(.caption.weight(.semibold))
                    .padding(.trailing, 36)
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var headerTitle: String {
        switch mode {
        case .day: return Fmt.date(date, "EEEE, d MMMM").capitalizedFirst
        case .week:
            let days = weekDays
            return "\(Fmt.date(days.first!, "d MMM")) – \(Fmt.date(days.last!, "d MMM"))"
        case .month: return Fmt.date(date, "LLLL yyyy").capitalizedFirst
        case .upcoming: return ""
        }
    }

    private var weekDays: [Date] {
        let cal = Calendar.ru
        let start = cal.dateInterval(of: .weekOfYear, for: date)?.start ?? cal.startOfDay(for: date)
        return (0..<7).map { cal.date(byAdding: .day, value: $0, to: start)! }
    }

    private func shift(_ dir: Int) {
        let cal = Calendar.ru
        withAnimation(.snappy) {
            switch mode {
            case .day: date = cal.date(byAdding: .day, value: dir, to: date)!
            case .week: date = cal.date(byAdding: .day, value: 7 * dir, to: date)!
            case .month: date = cal.date(byAdding: .month, value: dir, to: date)!
            case .upcoming: break
            }
        }
    }

    private func swipe(_ action: @escaping (Int) -> Void) -> some Gesture {
        DragGesture(minimumDistance: 40)
            .onEnded { v in
                guard abs(v.translation.width) > abs(v.translation.height) * 1.5 else { return }
                action(v.translation.width < 0 ? 1 : -1)
            }
    }
}

// MARK: - Upcoming

struct UpcomingList: View {
    let data: AgendaData
    let onSelect: (AgendaItem) -> Void

    var body: some View {
        let cal = Calendar.ru
        let today = cal.startOfDay(for: .now)
        let items = data.items(from: today, to: cal.date(byAdding: .day, value: 21, to: today)!)
        let grouped = Dictionary(grouping: items) { cal.startOfDay(for: $0.start) }
        List {
            Group {
                if items.isEmpty {
                    ContentUnavailableView("Ничего не запланировано", systemImage: "calendar")
                }
                ForEach(grouped.keys.sorted(), id: \.self) { day in
                    Section(dayTitle(day)) {
                        ForEach(grouped[day]!) { item in
                            AgendaRow(item: item)
                                .onTapGesture { onSelect(item) }
                                .classActions(item, onReschedule: onSelect)
                        }
                    }
                }
            }
            .listRowBackground(Theme.card)
        }
        .screenBackground()
        .listStyle(.insetGrouped)
    }

    private func dayTitle(_ day: Date) -> String {
        let cal = Calendar.ru
        if cal.isDateInToday(day) { return "Сегодня, " + Fmt.date(day, "d MMMM") }
        if cal.isDateInTomorrow(day) { return "Завтра, " + Fmt.date(day, "d MMMM") }
        return Fmt.date(day, "EEEE, d MMMM").capitalizedFirst
    }
}

// MARK: - Timeline (day & week)

struct TimelineGrid: View {
    let days: [Date]
    let data: AgendaData
    let hourHeight: CGFloat
    let onSelect: (AgendaItem) -> Void
    let onDayTap: ((Date) -> Void)?

    private let labelWidth: CGFloat = 38

    var body: some View {
        let cal = Calendar.ru
        let perDay = days.map { data.items(on: $0) }
        let timed = perDay.map { $0.filter { !$0.isDeadline } }
        let deadlines = perDay.map { $0.filter(\.isDeadline) }
        let allTimed = timed.flatMap { $0 }
        let startHour = min(8, allTimed.map { cal.component(.hour, from: $0.start) }.min() ?? 8)
        let endHour = max(21, (allTimed.compactMap { $0.end.map { cal.component(.hour, from: $0) + 1 } }.max() ?? 21))
        let compact = days.count > 1

        VStack(spacing: 0) {
            if compact {
                HStack(spacing: 0) {
                    Color.clear.frame(width: labelWidth, height: 1)
                    ForEach(days, id: \.self) { day in
                        let isToday = cal.isDateInToday(day)
                        VStack(spacing: 2) {
                            Text(Fmt.date(day, "EE").capitalizedFirst).font(.caption2).foregroundStyle(Theme.textSecondary)
                            Text(Fmt.date(day, "d"))
                                .font(.subheadline.weight(isToday ? .bold : .regular))
                                .frame(width: 26, height: 26)
                                .background(isToday ? Theme.accent : .clear, in: Circle())
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { onDayTap?(day) }
                    }
                }
                .padding(.bottom, 4)
            }

            if deadlines.contains(where: { !$0.isEmpty }) {
                HStack(alignment: .top, spacing: 0) {
                    Image(systemName: "flag.checkered")
                        .font(.caption2).foregroundStyle(Theme.textSecondary)
                        .frame(width: labelWidth)
                    ForEach(Array(days.enumerated()), id: \.offset) { i, _ in
                        VStack(spacing: 2) {
                            ForEach(deadlines[i]) { item in
                                Text(compact ? item.title : "\(Fmt.time(item.start)) · \(item.title)")
                                    .font(.system(size: compact ? 9 : 12, weight: .semibold))
                                    .lineLimit(compact ? 2 : 1)
                                    .strikethrough(item.done)
                                    .padding(.horizontal, 3).padding(.vertical, 2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(item.color.opacity(Theme.eventFill), in: RoundedRectangle(cornerRadius: 4))
                                    .onTapGesture { onSelect(item) }
                            }
                        }
                        .padding(.horizontal, 1)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.bottom, 4)
            }

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(startHour..<endHour, id: \.self) { h in
                                Text(String(format: "%02d", h))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(width: labelWidth, height: hourHeight, alignment: .topTrailing)
                                    .padding(.trailing, 4)
                                    .offset(y: -6)
                                    .id(h)
                            }
                        }
                        .frame(width: labelWidth)

                        ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                            DayColumn(day: day, items: timed[i], startHour: startHour, endHour: endHour,
                                      hourHeight: hourHeight, compact: compact, onSelect: onSelect)
                        }
                    }
                    .padding(.top, 8)
                }
                .frame(maxHeight: .infinity)
                .onAppear {
                    let nowHour = cal.component(.hour, from: .now)
                    let firstEvent = allTimed.map { cal.component(.hour, from: $0.start) }.min()
                    let target = days.contains(where: { cal.isDateInToday($0) }) ? max(nowHour - 1, startHour) : (firstEvent ?? startHour)
                    proxy.scrollTo(min(target, endHour - 1), anchor: .top)
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct DayColumn: View {
    let day: Date
    let items: [AgendaItem]
    let startHour: Int
    let endHour: Int
    let hourHeight: CGFloat
    let compact: Bool
    let onSelect: (AgendaItem) -> Void

    var body: some View {
        let cal = Calendar.ru
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                ForEach(startHour..<endHour, id: \.self) { h in
                    Rectangle().fill(Theme.gridLine)
                        .frame(width: width, height: 0.5)
                        .offset(y: CGFloat(h - startHour) * hourHeight)
                }
                Rectangle().fill(Theme.gridDivider).frame(width: 0.5, height: CGFloat(endHour - startHour) * hourHeight)

                ForEach(Self.layout(items), id: \.item.id) { entry in
                    let y = offset(for: entry.item.start)
                    let h = max(offset(for: entry.item.end ?? entry.item.start) - y, compact ? 18 : 24)
                    let colW = width / CGFloat(entry.columns)
                    EventBlock(item: entry.item, compact: compact)
                        .frame(width: colW - 2, height: h - 1)
                        .offset(x: CGFloat(entry.column) * colW + 1, y: y)
                        .onTapGesture { onSelect(entry.item) }
                }

                if cal.isDateInToday(day) {
                    let y = offset(for: .now)
                    HStack(spacing: 0) {
                        Circle().fill(Theme.bad).frame(width: 6, height: 6)
                        Rectangle().fill(Theme.bad).frame(height: 1.5)
                    }
                    .frame(width: width)
                    .offset(x: -3, y: y - 3)
                }
            }
        }
        .frame(height: CGFloat(endHour - startHour) * hourHeight)
        .frame(maxWidth: .infinity)
    }

    private func offset(for date: Date) -> CGFloat {
        let cal = Calendar.ru
        let start = cal.date(bySettingHour: startHour, minute: 0, second: 0, of: day)!
        return CGFloat(date.timeIntervalSince(start) / 3600) * hourHeight
    }

    struct Entry {
        let item: AgendaItem
        let column: Int
        let columns: Int
    }

    /// Side-by-side columns for overlapping events.
    static func layout(_ items: [AgendaItem]) -> [Entry] {
        let sorted = items.sorted { $0.start < $1.start }
        var result: [Entry] = []
        var cluster: [(item: AgendaItem, col: Int)] = []
        var clusterEnd = Date.distantPast

        func flush() {
            let cols = (cluster.map(\.col).max() ?? 0) + 1
            result += cluster.map { Entry(item: $0.item, column: $0.col, columns: cols) }
            cluster = []
        }

        for item in sorted {
            let end = item.end ?? item.start
            if item.start >= clusterEnd { flush() }
            var col = 0
            while cluster.contains(where: { $0.col == col && ($0.item.end ?? $0.item.start) > item.start }) { col += 1 }
            cluster.append((item, col))
            clusterEnd = max(clusterEnd, end)
        }
        flush()
        return result
    }
}

private struct EventBlock: View {
    let item: AgendaItem
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 2) {
                if !item.tags.isEmpty {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.warn)
                }
                if !item.todos.isEmpty {
                    Image(systemName: "paperclip").foregroundStyle(Theme.warn)
                }
                Text(compact ? shortTitle : item.title)
                    .fontWeight(.semibold)
                    .lineLimit(compact ? 3 : 2)
            }
            
            if !compact {
                Text("\(Fmt.time(item.start))–\(item.end.map(Fmt.time) ?? "") · \(item.subtitle)")
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            } else if let kind = item.kind {
                Text(kind.title).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
        }
        .font(.system(size: compact ? 9 : 12))
        .padding(.horizontal, compact ? 2 : 6)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(item.color.opacity(item.cancelled || item.skipped ? Theme.eventFillMuted : Theme.eventFill), in: RoundedRectangle(cornerRadius: 5))
        .overlay(alignment: .leading) {
            Rectangle().fill(item.color).frame(width: 2.5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .strikethrough(item.cancelled)
        .opacity(item.cancelled || item.skipped ? 0.6 : 1)
    }

    private var shortTitle: String {
        let words = item.title.split(separator: " ")
        if words.count >= 2 {
            return words.prefix(3).map { $0.count > 4 ? String($0.prefix(4)) + "." : String($0) }.joined(separator: " ")
        }
        return item.title.count > 7 ? String(item.title.prefix(6)) + "." : item.title
    }
}

// MARK: - Month

struct MonthView: View {
    let month: Date
    @Binding var selected: Date
    let data: AgendaData
    let onSelect: (AgendaItem) -> Void

    var body: some View {
        let cal = Calendar.ru
        let interval = cal.dateInterval(of: .month, for: month)!
        let gridStart = cal.dateInterval(of: .weekOfYear, for: interval.start)!.start
        let gridEnd = cal.dateInterval(of: .weekOfYear, for: interval.end.addingTimeInterval(-1))!.end
        let dayCount = cal.dateComponents([.day], from: gridStart, to: gridEnd).day ?? 35
        let days = (0..<dayCount).map { cal.date(byAdding: .day, value: $0, to: gridStart)! }
        let all = data.items(from: gridStart, to: gridEnd)
        let byDay = Dictionary(grouping: all) { cal.startOfDay(for: $0.start) }

        VStack(spacing: 0) {
            HStack {
                ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) {
                    Text($0).font(.caption2).foregroundStyle(Theme.textSecondary).frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
                ForEach(days, id: \.self) { day in
                    let items = byDay[day] ?? []
                    let inMonth = cal.isDate(day, equalTo: month, toGranularity: .month)
                    let isSelected = cal.isDate(day, inSameDayAs: selected)
                    let isToday = cal.isDateInToday(day)
                    VStack(spacing: 3) {
                        Text(Fmt.date(day, "d"))
                            .font(.subheadline.weight(isToday ? .bold : .regular).monospacedDigit())
                            .foregroundStyle(inMonth ? (isToday ? Theme.accent : Theme.text) : Theme.textTertiary)
                            .frame(width: 30, height: 30)
                            .background(isSelected ? Theme.selectedDay : .clear, in: Circle())
                        HStack(spacing: 2) {
                            let colors = uniqueColors(items.filter { !$0.isDeadline && !$0.cancelled })
                            ForEach(colors.prefix(4), id: \.self) { hex in
                                Circle().fill(Color(hex: hex)).frame(width: 5, height: 5)
                            }
                            if items.contains(where: { $0.isDeadline && !$0.done }) {
                                Image(systemName: "flag.fill").font(.system(size: 6)).foregroundStyle(Theme.warn)
                            }
                        }
                        .frame(height: 6)
                    }
                    .frame(height: 46)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { selected = day }
                }
            }
            .padding(.horizontal, 8)

            Divider().padding(.top, 6)

            let dayItems = data.items(on: selected)
            List {
                Group {
                    Section(Fmt.date(selected, "EEEE, d MMMM").capitalizedFirst) {
                        if dayItems.isEmpty {
                            Text("Свободный день").foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(dayItems) { item in
                            AgendaRow(item: item)
                                .onTapGesture { onSelect(item) }
                                .classActions(item, onReschedule: onSelect)
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .listStyle(.insetGrouped)
        }
    }

    private func uniqueColors(_ items: [AgendaItem]) -> [String] {
        var seen = Set<String>()
        return items.map(\.colorHex).filter { seen.insert($0).inserted }
    }
}

// MARK: - Filter

struct FilterSheet: View {
    let subjects: [String]
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hiddenSubjects") private var hiddenSubjectsRaw = ""
    @AppStorage("hiddenKinds") private var hiddenKindsRaw = ""
    @AppStorage("showDeadlines") private var showDeadlines = true

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        Toggle("Дедлайны и задачи", isOn: $showDeadlines)
                    }
                    Section("Типы занятий") {
                        ForEach(ClassKind.allCases) { kind in
                            toggleRow(title: kind.title, icon: kind.icon, color: Theme.accent, key: kind.rawValue, raw: $hiddenKindsRaw)
                        }
                    }
                    Section("Предметы") {
                        ForEach(subjects, id: \.self) { name in
                            toggleRow(title: name, icon: "circle.fill", color: Color(hex: Theme.colorHex(for: name)),
                                      key: SubjectName.key(name), raw: $hiddenSubjectsRaw)
                        }
                    }
                    Section {
                        Button("Показать всё") {
                            hiddenKindsRaw = ""
                            hiddenSubjectsRaw = ""
                            showDeadlines = true
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("Фильтр")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
    }

    private func toggleRow(title: String, icon: String, color: Color, key: String, raw: Binding<String>) -> some View {
        let hidden = Set(raw.wrappedValue.split(separator: "\n").map(String.init))
        return Button {
            var set = hidden
            if set.contains(key) { set.remove(key) } else { set.insert(key) }
            raw.wrappedValue = set.sorted().joined(separator: "\n")
        } label: {
            HStack {
                Image(systemName: icon).foregroundStyle(color).font(.caption)
                Text(title).foregroundStyle(Theme.text)
                Spacer()
                Image(systemName: hidden.contains(key) ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(hidden.contains(key) ? Theme.textSecondary : Theme.accent)
            }
        }
    }
}
