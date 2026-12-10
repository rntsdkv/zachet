import SwiftUI
import SwiftData

@main
struct ZachetApp: App {
    @State private var schedule = ScheduleStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(schedule)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
        .modelContainer(for: AppSchema.models)
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ScheduleStore.self) private var schedule
    @AppStorage("didSeed") private var didSeed = false
    @AppStorage("onboardingDone") private var onboardingDone = false
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")

    var body: some View {
        TabView(selection: $tab) {
            TodayView()
                .tabItem { Label("Сегодня", systemImage: "sun.max") }
                .tag(0)
            CalendarScreen()
                .tabItem { Label("Календарь", systemImage: "calendar") }
                .tag(1)
            TasksScreen()
                .tabItem { Label("Задачи", systemImage: "checklist") }
                .tag(2)
            SubjectsScreen()
                .tabItem { Label("Предметы", systemImage: "graduationcap") }
                .tag(3)
        }
        .scrollDismissesKeyboard(.interactively)
        .fullScreenCover(isPresented: Binding(get: { !onboardingDone }, set: { _ in })) {
            OnboardingView {
                onboardingDone = true
                Notifier.requestAuthorization()
                Notifier.reschedule(context: context, events: schedule.events)
            }
            .preferredColorScheme(.dark)
        }
        .task {
            KeyboardDismisser.shared.install()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "skipOnboarding") { onboardingDone = true }
            #endif
            if !didSeed {
                SeedData.insert(into: context)
                didSeed = true
                #if DEBUG
                if UserDefaults.standard.bool(forKey: "demoGrades") { SeedData.insertDemo(into: context) }
                #endif
                try? context.save()
            }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "backupSelfTest") { Backup.selfTest(context: context) }
            if UserDefaults.standard.bool(forKey: "scheduleLinkTest") { await ScheduleLoader.selfTest() }
            if UserDefaults.standard.bool(forKey: "deadlineLinkTest") { DeadlineLink.selfTest(context: context, events: schedule.events) }
            #endif
            // On first launch notifications are asked for at the end of onboarding.
            if onboardingDone && !UserDefaults.standard.bool(forKey: "noNotificationPrompt") {
                Notifier.requestAuthorization()
            }
            await schedule.refresh()
            Notifier.reschedule(context: context, events: schedule.events)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                try? context.save()
                Notifier.reschedule(context: context, events: schedule.events)
            } else if phase == .active {
                Task { await schedule.refresh() }
            }
        }
    }
}
