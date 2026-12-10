import SwiftUI

/// Paste a calendar link, see how to get it, check that it works and save it.
/// Used as the last onboarding step and from Settings.
struct ScheduleLinkForm: View {
    /// Called after a checked link is saved.
    let onSaved: () -> Void

    @Environment(ScheduleStore.self) private var schedule
    @Environment(\.openURL) private var openURL
    @State private var link = ""
    @State private var state: CheckState = .idle
    @State private var showHelp = true
    @FocusState private var fieldFocused: Bool

    enum CheckState {
        case idle
        case checking
        case ok(ScheduleLoader.Loaded)
        case failed(String)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            help
            field
            status
            actions
        }
        .onAppear {
            if link.isEmpty { link = schedule.urlString }
        }
    }

    // MARK: Parts

    private var help: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.snappy) { showHelp.toggle() }
            } label: {
                HStack {
                    Label("Как получить ссылку", systemImage: "questionmark.circle")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(showHelp ? 0 : -90))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showHelp {
                VStack(alignment: .leading, spacing: 10) {
                    step(1, "В **HSE App** включи экспорт расписания в календарь iPhone. Выбери календарь в **iCloud** — у календарей «На iPhone» нет ссылки.")
                    step(2, "Открой приложение **«Календарь»** → **«Календари»** внизу → **ⓘ** рядом с календарём расписания.")
                    step(3, "Включи **«Публичный календарь»**, нажми **«Поделиться ссылкой…»** → **«Скопировать»**.")
                    step(4, "Вернись сюда и вставь ссылку. Она начинается с **webcal://**")
                    Button {
                        if let url = URL(string: "calshow://") { openURL(url) }
                    } label: {
                        Label("Открыть «Календарь»", systemImage: "arrow.up.forward.app")
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.top, 2)
                }
                .transition(.opacity)
            }
        }
        .card()
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.caption.weight(.bold).monospacedDigit())
                .frame(width: 22, height: 22)
                .background(Theme.accent.opacity(Theme.selectedFill), in: Circle())
                .foregroundStyle(Theme.accent)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            TextField("webcal://p00-caldav.icloud.com/published/…", text: $link, axis: .vertical)
                .font(.callout.monospaced())
                .lineLimit(1...4)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .focused($fieldFocused)
                .onChange(of: link) { _, _ in
                    if case .checking = state { return }
                    state = .idle
                }
            if link.isEmpty {
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first else { return }
                    Task { @MainActor in
                        link = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        await check()
                    }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.capsule)
            } else {
                Button {
                    link = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Очистить")
            }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var status: some View {
        switch state {
        case .idle:
            EmptyView()
        case .checking:
            HStack(spacing: 10) {
                ProgressView()
                Text("Проверяю ссылку…").foregroundStyle(Theme.textSecondary)
            }
            .font(.subheadline)
        case .failed(let text):
            Label(text, systemImage: "xmark.octagon.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.bad)
        case .ok(let loaded) where loaded.events.isEmpty:
            Label(loaded.totalInFile == 0
                  ? "Календарь работает, но в нём нет событий. Проверь, что HSE App выгружает расписание именно в этот календарь."
                  : "Календарь работает, но занятий в этом учебном году в нём нет.",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.warn)
        case .ok(let loaded):
            VStack(alignment: .leading, spacing: 6) {
                Label("Расписание найдено", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.good)
                Text("\(Plural.ru(loaded.events.count, "занятие", "занятия", "занятий")) · \(Plural.ru(loaded.subjects.count, "предмет", "предмета", "предметов"))")
                    .font(.subheadline)
                    .foregroundStyle(Theme.text)
                if let next = loaded.events.first(where: { $0.start > .now }) {
                    Text("Ближайшее: \(next.subject), \(Fmt.date(next.start, "EE d MMM, HH:mm"))")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                }
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch state {
        case .ok(let loaded):
            primaryButton(loaded.events.isEmpty ? "Сохранить всё равно" : "Подключить") {
                schedule.connect(link, loaded: loaded)
                onSaved()
            }
        case .checking:
            primaryButton("Проверить ссылку") {}
                .disabled(true)
        default:
            primaryButton("Проверить ссылку") {
                Task { await check() }
            }
            .disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 50)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
    }

    // MARK: Checking

    private func check() async {
        fieldFocused = false
        state = .checking
        do {
            state = .ok(try await ScheduleLoader.load(link))
        } catch let failure as ScheduleLoader.Failure {
            state = .failed(failure.errorDescription ?? "Ссылка не работает.")
        } catch {
            state = .failed("Не удалось проверить ссылку: \(error.localizedDescription)")
        }
    }
}

/// Settings entry: change the link with the same checks.
struct ScheduleLinkSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                ScheduleLinkForm { dismiss() }
                    .padding()
            }
            .screenBackground()
            .navigationTitle("Ссылка на расписание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
            }
        }
    }
}
