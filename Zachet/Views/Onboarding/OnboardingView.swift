import SwiftUI

/// First launch: what the app does, then connecting the schedule.
struct OnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0

    private struct Feature: Identifiable {
        let icon: String
        let text: String
        var id: String { text }
    }

    private struct Intro {
        let icon: String
        let title: String
        let subtitle: String
        let features: [Feature]
    }

    private let intros: [Intro] = [
        Intro(icon: "graduationcap.fill", title: "Зачёт",
              subtitle: "Расписание, дедлайны и оценки в одном месте — чтобы спокойно закрыть каждый предмет.",
              features: [
                Feature(icon: "calendar", text: "Расписание из HSE App"),
                Feature(icon: "function", text: "Оценки и прогноз по формуле курса"),
                Feature(icon: "checklist", text: "Дедлайны, задачи и напоминания"),
                Feature(icon: "lock.iphone", text: "Всё хранится только на телефоне"),
              ]),
        Intro(icon: "calendar", title: "Расписание под рукой",
              subtitle: "Подтягивается из HSE App и обновляется само.",
              features: [
                Feature(icon: "rectangle.split.3x1", text: "Ближайшие пары, день, неделя и месяц"),
                Feature(icon: "exclamationmark.circle", text: "Пометки: контрольная, квиз, обязательно прийти"),
                Feature(icon: "hand.draw", text: "Свайп по паре: не пойду, отменена, перенесена"),
                Feature(icon: "line.3.horizontal.decrease.circle", text: "Фильтр по предметам и типам занятий"),
              ]),
        Intro(icon: "target", title: "Сколько нужно на 4",
              subtitle: "Заведи формулу оценивания — приложение посчитает, что осталось сделать.",
              features: [
                Feature(icon: "function", text: "Формула по каждой аттестации: веса, группы, экзамен"),
                Feature(icon: "chart.bar.fill", text: "Гарантированная оценка и максимум"),
                Feature(icon: "scope", text: "Сколько набрать за оставшееся на 4, 6 или 8"),
                Feature(icon: "lock", text: "Блоки, полублоки, автомат и сдача после дедлайна"),
              ]),
        Intro(icon: "bell.badge.fill", title: "Ничего не забыть",
              subtitle: "Главный экран сам соберёт, что горит сегодня и на неделе.",
              features: [
                Feature(icon: "paperclip", text: "Дедлайн к паре — на паре или накануне, сдвигается вместе с парой"),
                Feature(icon: "checklist", text: "Задачи с подзадачами, связанные с работами"),
                Feature(icon: "bell", text: "Напоминания о дедлайнах и важных парах"),
                Feature(icon: "exclamationmark.triangle", text: "Риски по предметам — пока не поздно"),
              ]),
    ]

    private var linkPage: Int { intros.count }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if page == linkPage {
                    Button {
                        withAnimation { page = linkPage - 1 }
                    } label: {
                        Image(systemName: "chevron.left").font(.body.weight(.semibold))
                    }
                }
                Spacer()
                if page < linkPage {
                    Button("Пропустить") { withAnimation { page = linkPage } }
                        .font(.subheadline.weight(.medium))
                }
            }
            .frame(height: 44)
            .padding(.horizontal)

            TabView(selection: $page) {
                ForEach(Array(intros.enumerated()), id: \.offset) { index, intro in
                    introPage(intro).tag(index)
                }
                linkStep.tag(linkPage)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            if page < linkPage {
                VStack(spacing: 18) {
                    dots
                    Button {
                        withAnimation { page += 1 }
                    } label: {
                        Text("Далее")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        #if DEBUG
        .onAppear {
            let start = UserDefaults.standard.integer(forKey: "onboardingPage")
            if (0...linkPage).contains(start) { page = start }
        }
        #endif
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(0...linkPage, id: \.self) { i in
                Capsule()
                    .fill(i == page ? Theme.accent : Theme.textTertiary)
                    .frame(width: i == page ? 20 : 8, height: 8)
            }
        }
        .animation(.snappy, value: page)
    }

    private func introPage(_ intro: Intro) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Image(systemName: intro.icon)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 88, height: 88)
                    .background(Theme.accent.opacity(Theme.softFill), in: RoundedRectangle(cornerRadius: 24, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    Text(intro.title)
                        .font(.largeTitle.weight(.bold))
                    Text(intro.subtitle)
                        .font(.title3)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 18) {
                    ForEach(intro.features) { f in
                        HStack(spacing: 14) {
                            Image(systemName: f.icon)
                                .font(.title3)
                                .foregroundStyle(Theme.accent)
                                .frame(width: 32)
                            Text(f.text)
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var linkStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Подключи расписание")
                        .font(.largeTitle.weight(.bold))
                    Text("Приложение подписывается на календарь из HSE App — пары будут обновляться сами.")
                        .font(.body)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ScheduleLinkForm(onSaved: onFinish)

                Button("Настрою позже", action: onFinish)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
