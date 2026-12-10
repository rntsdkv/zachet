import SwiftUI
import SwiftData

struct SectionTitle: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.semibold))
            Spacer()
            if let trailing {
                Text(trailing).font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

struct AgendaRow: View {
    let item: AgendaItem
    var showDate = false
    /// Lists linked works/tasks under the class (the «Сегодня» tab).
    var showTodos = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(item.color.opacity(item.cancelled || item.skipped || item.done ? 0.35 : 1))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: item.icon).font(.caption).foregroundStyle(item.color)
                    Text(timeText).font(.caption.monospacedDigit()).foregroundStyle(Theme.textSecondary)
                    if item.cancelled {
                        Text("отменена").font(.caption2.weight(.semibold)).foregroundStyle(Theme.bad)
                    } else if item.skipped {
                        Text("не пойду").font(.caption2.weight(.semibold)).foregroundStyle(Theme.warn)
                    }
                    if item.moved && !item.cancelled {
                        Text("перенесена").font(.caption2.weight(.semibold)).foregroundStyle(Theme.accent)
                    }
                    if !item.todos.isEmpty && !showTodos {
                        TodoBadge(count: item.todos.count, overdue: item.todos.contains(where: \.isOverdue))
                    }
                }
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .strikethrough(item.cancelled || item.done)
                    .foregroundStyle(item.cancelled || item.skipped || item.done ? Theme.textSecondary : Theme.text)
                    .lineLimit(2)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
                if !item.tags.isEmpty {
                    TagList(tags: item.tags)
                }
                if showTodos {
                    ForEach(item.todos, id: \.self) { todo in
                        HStack(spacing: 4) {
                            Image(systemName: "paperclip")
                                .imageScale(.small)
                            Text(todo.title).fontWeight(.medium).lineLimit(1)
                            Text("· \(todo.hint)").foregroundStyle(Theme.textSecondary).lineLimit(1)
                        }
                        .font(.caption)
                        .foregroundStyle(todo.isOverdue ? Theme.bad : Theme.warn)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
    }

    private var timeText: String {
        let prefix = showDate ? Fmt.date(item.start, "d MMM, ") : ""
        if let end = item.end {
            return prefix + "\(Fmt.time(item.start))–\(Fmt.time(end))"
        }
        return prefix + "дедлайн \(Fmt.time(item.start))"
    }
}

/// Small «📎 2» hint: the class has works or tasks to do before it.
struct TodoBadge: View {
    let count: Int
    let overdue: Bool

    var body: some View {
        HStack(spacing: 1) {
            Image(systemName: "paperclip")
            if count > 1 { Text("\(count)") }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(overdue ? Theme.bad : Theme.warn)
        .accessibilityLabel("Задания к паре: \(count)")
    }
}

struct TagList: View {
    let tags: [EventTag]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tags) { tag in
                HStack(spacing: 4) {
                    Image(systemName: tag.icon)
                        .imageScale(.small)
                    Text(tag.title)
                }
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .background(Theme.warn.opacity(Theme.softFill), in: Capsule())
                    .foregroundStyle(Theme.warn)
            }
        }
    }
}

struct GradeBadge: View {
    let value: Double?
    let target: Double
    let rounding: Rounding

    var body: some View {
        VStack(spacing: 0) {
            Text(value.map { String(rounding.grade($0)) } ?? "—")
                .font(.title2.weight(.bold).monospacedDigit())
            Text(value.map(Fmt.num) ?? "нет оценок")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(minWidth: 52)
        .padding(.vertical, 6)
        .background(Theme.gradeColor(value, target: target).opacity(Theme.softFill), in: RoundedRectangle(cornerRadius: 12))
        .foregroundStyle(Theme.gradeColor(value, target: target))
    }
}

/// Guaranteed → maximum range with markers for the current grade and the target.
struct GradeRangeBar: View {
    let report: ModuleReport
    let target: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let g = min(max(report.guaranteed / 10, 0), 1)
            let m = min(max(report.maximum / 10, 0), 1)
            let t = min(max(report.rounding.rawNeeded(for: target) / 10, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(Theme.good.opacity(Theme.softFill))
                    .frame(width: max(w * m, 8))
                Capsule().fill(Theme.good)
                    .frame(width: max(w * g, report.guaranteed > 0 ? 8 : 0))
                if let c = report.current {
                    Circle().fill(Theme.marker)
                        .frame(width: 10, height: 10)
                        .offset(x: w * min(c / 10, 1) - 5)
                }
                Rectangle().fill(Theme.warn)
                    .frame(width: 2, height: 20)
                    .offset(x: w * t - 1)
            }
        }
        .frame(height: 12)
    }
}

struct NeedText: View {
    let need: Need
    let target: Double

    var body: some View {
        switch need {
        case .achieved:
            Label("\(Fmt.num(target)) уже в кармане", systemImage: "checkmark.seal.fill")
                .foregroundStyle(Theme.good)
        case .onlyBlocking:
            Label("На \(Fmt.num(target)) хватит сдать блоки на порог", systemImage: "lock.open")
                .foregroundStyle(Theme.good)
        case .score(let x):
            Label("На \(Fmt.num(target)): по \(Fmt.need(x)) за оставшееся", systemImage: "target")
                .foregroundStyle(x > 7 ? Theme.bad : x > 5 ? Theme.warn : Theme.text)
        case .impossible(let why):
            Label("\(Fmt.num(target)) недостижимо — \(why.lowercased())", systemImage: "xmark.octagon")
                .foregroundStyle(Theme.bad)
        }
    }
}

struct ModuleReportCard: View {
    let report: ModuleReport
    let subject: Subject

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                GradeBadge(value: report.guaranteed, target: subject.target, rounding: subject.rounding)
                VStack(alignment: .leading, spacing: 4) {
                    stat("Сейчас", report.guaranteed)
                    stat("Максимум", report.maximum)
                    Text("Прошло \(Int((report.gradedWeight * 100).rounded()))% веса оценок")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }

            GradeRangeBar(report: report, target: subject.target)
                .padding(.vertical, 4)

            VStack(alignment: .leading, spacing: 6) {
                NeedText(need: report.need(target: subject.target), target: subject.target)
                    .font(.subheadline.weight(.semibold))
                ForEach(extraTargets, id: \.self) { t in
                    NeedText(need: report.need(target: t), target: t)
                        .font(.caption)
                }
            }

            if let threshold = report.autoThreshold {
                autoLine(threshold)
            }

            if report.isFailed {
                warning("Провален блок: \(report.failedBlocks.compactMap { $0.assignment?.title }.joined(separator: ", "))", color: Theme.bad)
            }
            if let cap = report.semiCap {
                warning("Полублок ниже порога — итог не выше \(Fmt.num(cap))", color: Theme.warn)
            }
            if report.hasWeightWarning {
                warning("Сумма весов \(Fmt.num(report.rawWeightSum)) ≠ 1 — веса нормированы", color: Theme.warn)
            }
        }
        .card()
    }

    private var extraTargets: [Double] {
        [4.0, 6.0, 8.0].filter { $0 != subject.target }
    }

    private func stat(_ title: String, _ value: Double) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
            Text(Fmt.num(value)).font(.caption.weight(.semibold).monospacedDigit())
        }
    }

    @ViewBuilder
    private func autoLine(_ threshold: Double) -> some View {
        switch report.autoState {
        case .achieved:
            Label("Автомат: накоп ≥ \(Fmt.num(threshold)), экзамен не нужен", systemImage: "bolt.fill")
                .font(.caption.weight(.semibold)).foregroundStyle(Theme.good)
        case .possible(let need):
            switch need {
            case .score(let x):
                Label("Автомат (≥ \(Fmt.num(threshold))): по \(Fmt.need(x)) за остальное", systemImage: "bolt")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            default:
                Label("Автомат (≥ \(Fmt.num(threshold))) достижим", systemImage: "bolt")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        case .impossible:
            Label("Автомат уже недостижим", systemImage: "bolt.slash")
                .font(.caption).foregroundStyle(Theme.textSecondary)
        case .examTaken, .notConfigured:
            EmptyView()
        }
    }

    private func warning(_ text: String, color: Color) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(color)
    }
}

struct PalettePicker: View {
    @Binding var hex: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Theme.palette, id: \.self) { c in
                    Circle()
                        .fill(Color(hex: c))
                        .frame(width: 30, height: 30)
                        .overlay(Circle().stroke(Theme.marker, lineWidth: hex == c ? 3 : 0))
                        .onTapGesture { hex = c }
                }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Text field bound to an optional or non-optional Double, accepting comma decimals.
struct NumberField: View {
    let title: String
    @Binding var value: Double?
    @State private var text: String = ""

    init(_ title: String, value: Binding<Double?>) {
        self.title = title
        self._value = value
        self._text = State(initialValue: value.wrappedValue.map(Fmt.num) ?? "")
    }

    var body: some View {
        TextField(title, text: $text)
            .keyboardType(.decimalPad)
            .onChange(of: text) { _, new in value = Fmt.parse(new) }
    }
}

extension Binding where Value == Double {
    var optional: Binding<Double?> {
        Binding<Double?>(get: { wrappedValue }, set: { if let v = $0 { wrappedValue = v } })
    }
}
