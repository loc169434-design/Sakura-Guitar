import AVFoundation
import SwiftUI
import UIKit

final class AppOrientationDelegate: NSObject, UIApplicationDelegate {
    private static var supported: UIInterfaceOrientationMask = .portrait

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : Self.supported
    }

    static func update(allowPortrait: Bool) {
        guard UIDevice.current.userInterfaceIdiom != .pad else { return }
        let next: UIInterfaceOrientationMask = allowPortrait && UIDevice.current.userInterfaceIdiom == .phone
            ? [.portrait, .landscape] : .landscape
        let changed = supported != next
        supported = next
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
            if next.contains(.portrait), !windowScene.interfaceOrientation.isPortrait, changed || !UIDevice.current.orientation.isLandscape {
                windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            } else if !next.contains(.portrait), !windowScene.interfaceOrientation.isLandscape {
                windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape))
            }
        }
    }
}

@main
struct SakuraGuitarApp: App {
    @UIApplicationDelegateAdaptor(AppOrientationDelegate.self) private var orientationDelegate

    var body: some Scene {
        WindowGroup { GuitarRoot() }
    }
}

enum GuitarRoute: Hashable {
    case lesson(String)
    case playAlong(String)
    case unit(String)
    case subLesson(String)
    case drill(String)
    case theory(String)
    case chordLibrary
    case placement
    case program
    case session
    case warmup
    case rhythmPractice
    case scaleJam
    case chordTrainer
    case metronome
    case earTrainer
    case imported(UUID)
}

private enum GuitarTab: String, CaseIterable {
    case learn, program, library, studio, tune

    static let topNavTabs: [GuitarTab] = [.learn, .library, .tune, .studio]

    var title: String {
        switch self {
        case .learn: String(localized: "Học")
        case .program: String(localized: "Lộ trình")
        case .library: String(localized: "Bài hát")
        case .studio: String(localized: "Công cụ")
        case .tune: String(localized: "Lên dây")
        }
    }

    var sakuraIcon: SakuraIconName {
        switch self {
        case .learn: .learn
        case .program: .calendarPlan
        case .library: .songs
        case .studio: .studio
        case .tune: .tuner
        }
    }
}

struct GuitarRoot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("guitar.completed.v1") private var storedCompleted = ""
    @AppStorage("guitar.skills.v1") private var storedSkills = Data()
    @AppStorage("guitar.program.v1") private var storedProgram = Data()
    @AppStorage("guitar.placement.v1") private var storedPlacement = Data()
    @AppStorage("guitar.onboardingDismissed.v1") private var onboardingDismissed = false
    @AppStorage(StarProgressStore.storageKey) private var storedSubStars = ""
    @AppStorage(HeartsState.storageKey) private var storedHearts = ""

    @State private var audio = GuitarAudio()
    @State private var importedStore = ImportedTabStore()
    private let tabScanQuota = TabScanQuotaStore()
    @State private var tab: GuitarTab
    @State private var path: [GuitarRoute] = []
    @State private var warmupSummary = WarmupStore.loadSummary()
    @State private var showDailyFlame = false
    @State private var splash: Bool
    @State private var activeSession: ProgramPlan.Session?
    @State private var showProgramSetup: Bool
    @State private var showImport = false
    @State private var showSettings = false
    @State private var showPaywall = false
    @State private var showOnboarding = false
    @State private var setupLevel = 0
    @State private var demoPlanOverride: ProgramPlan?

    private var permitsPortrait: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && tab == .learn && path.isEmpty &&
            !showOnboarding && !showSettings && !showPaywall && !showProgramSetup && !showImport && !showDailyFlame
    }

    init() {
        #if DEBUG
        let defaults = UserDefaults.standard
        let startTabName = defaults.string(forKey: "startTab") ?? ""
        _tab = State(initialValue: GuitarTab(rawValue: startTabName) ?? .learn)
        _splash = State(initialValue: !defaults.bool(forKey: "skipSplash"))
        _showProgramSetup = State(initialValue: defaults.bool(forKey: "openProgramSetup"))

        if defaults.bool(forKey: "zeroHeartsDemo") {
            var empty = HeartsState()
            empty.isSubscriber = false
            empty.hearts = 0
            empty.lastRegenAnchor = Date().timeIntervalSince1970 - 900
            defaults.set(empty.encoded(), forKey: HeartsState.storageKey)
            _showPaywall = State(initialValue: true)
        }

        let hasOpenRoute = defaults.string(forKey: "openRoute") != nil
        let hasStartTab = defaults.string(forKey: "startTab") != nil
        let hasFixture = defaults.string(forKey: "importFixture") != nil
        let hasPlacement = !(defaults.data(forKey: "guitar.placement.v1")?.isEmpty ?? true)
        let dismissed = defaults.bool(forKey: "guitar.onboardingDismissed.v1")
        if defaults.bool(forKey: "showOnboarding") {
            _showOnboarding = State(initialValue: true)
        } else if defaults.bool(forKey: "skipOnboarding") || dismissed || hasOpenRoute || hasStartTab || hasFixture || hasPlacement {
            _showOnboarding = State(initialValue: false)
        } else {
            _showOnboarding = State(initialValue: true)
        }

        if defaults.bool(forKey: "demoProgram") {
            let tenDaysAgo = Calendar.current.date(byAdding: .day, value: -10, to: .now) ?? .now
            var plan = ProgramPlan(length: 90, level: 1, weekdays: [2, 4, 6], minutes: 20, now: tenDaysAgo)
            let doneDays = Array(plan.scheduledDays().filter { $0 < 10 }.prefix(3))
            plan.completedDays = Set(doneDays)
            plan.pointer = doneDays.count * plan.newPerSession
            _demoPlanOverride = State(initialValue: plan)
        } else {
            _demoPlanOverride = State(initialValue: nil)
        }
        #else
        let defaults = UserDefaults.standard
        let hasPlacement = !(defaults.data(forKey: "guitar.placement.v1")?.isEmpty ?? true)
        let dismissed = defaults.bool(forKey: "guitar.onboardingDismissed.v1")
        _tab = State(initialValue: .learn)
        _splash = State(initialValue: true)
        _showProgramSetup = State(initialValue: false)
        _showOnboarding = State(initialValue: !hasPlacement && !dismissed)
        _demoPlanOverride = State(initialValue: nil)
        #endif
    }

    private let curriculum = Curriculum.bundled()

    private var completed: Set<String> {
        Set(storedCompleted.split(separator: "|").map(String.init))
    }

    private var tracker: SkillTracker {
        SkillStore.load(from: storedSkills)
    }

    private var currentPlan: ProgramPlan? {
        if let demoPlanOverride { return demoPlanOverride }
        return try? JSONDecoder().decode(ProgramPlan.self, from: storedProgram)
    }

    private var latestPlacement: PlacementSnapshot? {
        PlacementHistoryStore.loadLatest(from: storedPlacement)
    }

    private var starStore: StarProgressStore {
        StarProgressStore.load(from: storedSubStars)
    }

    private var heartsState: HeartsState {
        var state = HeartsState.load(from: storedHearts)
        state.refreshRegeneration(now: Date().timeIntervalSince1970)
        return state
    }

    private var heartsBinding: Binding<HeartsState> {
        Binding(
            get: { heartsState },
            set: { storedHearts = $0.encoded() }
        )
    }

    private var starStoreBinding: Binding<StarProgressStore> {
        Binding(
            get: { starStore },
            set: { storedSubStars = $0.encoded() }
        )
    }

    var body: some View {
        ZStack {
            topNavLayout
                .tint(GuitarTheme.action)
                .accessibilityHidden(splash || showOnboarding || showDailyFlame)

            if showDailyFlame, !splash, !showOnboarding {
                DailyStreakOverlay(
                    summary: warmupSummary,
                    onPractice: {
                        dismissDailyFlame()
                        openNextLearnHeroRoute()
                    },
                    onDismiss: dismissDailyFlame
                )
                .transition(.opacity)
                .zIndex(1)
            }

            if showOnboarding, !splash, let curriculum {
                PlacementOnboardingView(
                    curriculum: curriculum,
                    audio: audio,
                    onComplete: { level, snapshot, newTracker in
                        stopAllAudio()
                        onboardingDismissed = true
                        if let snapshot {
                            storedPlacement = PlacementHistoryStore.saveLatest(snapshot)
                            PlacementHistoryStore.append(features: snapshot.features, level: snapshot.level)
                        }
                        if let newTracker {
                            storedSkills = SkillStore.save(newTracker)
                        }
                        if currentPlan == nil {
                            let plan = ProgramPlan(length: 90, level: level, weekdays: [2, 4, 6], minutes: 20, now: .now)
                            savePlan(plan)
                        }
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                            showOnboarding = false
                        }
                        let targetTier = DifficultyTier(rawValue: min(3, max(0, level))) ?? .beginner
                        if let target = LearnGuitarView.nextSubLesson(in: curriculum, starStore: starStore, tier: targetTier) {
                            tab = .learn
                            openRoute(.subLesson(target.subLesson.id))
                        }
                    },
                    onSkip: {
                        stopAllAudio()
                        onboardingDismissed = true
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                            showOnboarding = false
                        }
                        presentDailyFlameIfNeeded()
                    }
                )
                .transition(.opacity)
                .zIndex(1.5)
            }

            if splash {
                StudioSplash { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { splash = false } }
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .preferredColorScheme(.light)
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }
        .sheet(isPresented: $showPaywall) {
            paywallSheetContent
        }
        .sheet(isPresented: $showProgramSetup) {
            if let curriculum {
                ProgramSetupView(
                    level: setupLevel,
                    curriculum: curriculum,
                    existingPlan: nil
                ) { newPlan in
                    savePlan(newPlan)
                    tab = .learn
                    path = [.program]
                }
            }
        }
        .sheet(isPresented: $showImport) {
            TabImportView(
                store: importedStore,
                isSubscriber: heartsState.isSubscriber,
                quotaStore: tabScanQuota,
                onOpenPaywall: {
                    showImport = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        showPaywall = true
                    }
                }
            ) { id in
                showImport = false
                tab = .library
                path.append(.imported(id))
            }
        }
        .task {
            StoreKitManager.shared.onEntitlementChange = { planKey in
                syncStoreKitEntitlement(planKey: planKey, allowRevoke: true, isExplicitUpdate: true)
            }
            await StoreKitManager.shared.loadProducts()
            let activePlan = await StoreKitManager.shared.currentActivePlanKey()
            syncStoreKitEntitlement(
                planKey: activePlan,
                allowRevoke: !StoreKitManager.shared.productsByID.isEmpty,
                isExplicitUpdate: false
            )
        }
        .onAppear {
            VoiceTutor.shared.bind(audio: audio)
            AppOrientationDelegate.update(allowPortrait: permitsPortrait)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                AppOrientationDelegate.update(allowPortrait: permitsPortrait)
            }
            ProgramReminders.clearExpired(plan: currentPlan)
            #if DEBUG
            if path.isEmpty {
                if let fixturePath = UserDefaults.standard.string(forKey: "importFixture"),
                   let image = UIImage(contentsOfFile: fixturePath) {
                    Task {
                        if let result = try? await ImportPipeline.run(images: [image], mode: .auto, title: "Fixture") {
                            let saved = importedStore.save(
                                lesson: result.lesson,
                                sourceKind: result.sourceKind,
                                warnings: result.warnings,
                                overlayBoxes: result.overlayBoxes,
                                pageImages: result.pageImages
                            )
                            tab = .library
                            path.append(.imported(saved.id))
                        }
                    }
                } else if let spec = UserDefaults.standard.string(forKey: "openRoute"),
                          let route = parseDebugRoute(spec) {
                    path.append(route)
                } else if UserDefaults.standard.bool(forKey: "openFirstLesson"),
                          let first = curriculum?.lessons.first {
                    path.append(.lesson(first.id))
                }
            }
            #endif
            presentDailyFlameIfNeeded()
        }
        .onChange(of: splash) { _, isSplash in
            if !isSplash {
                presentDailyFlameIfNeeded()
            }
        }
        .onChange(of: path) { oldPath, newPath in
            if newPath.count < oldPath.count {
                VoiceTutor.shared.stop()
            }
            refreshWarmupSummary()
            if newPath.isEmpty {
                presentDailyFlameIfNeeded()
            }
        }
        .onChange(of: showSettings) { _, isPresented in
            if isPresented { stopAllAudio() }
        }
        .onChange(of: showPaywall) { _, isPresented in
            if isPresented { stopAllAudio() }
        }
        .onChange(of: showProgramSetup) { _, isPresented in
            if isPresented { stopAllAudio() }
        }
        .onChange(of: showImport) { _, isPresented in
            if isPresented { stopAllAudio() }
        }
        .onChange(of: storedCompleted) { _, _ in
            refreshWarmupSummary()
        }
        .onChange(of: scenePhase) { _, value in
            // The permission prompt temporarily makes the scene inactive.
            if value == .background || (value == .inactive && audio.mode != .requesting) {
                stopAllAudio()
            }
            if value == .active {
                AppOrientationDelegate.update(allowPortrait: permitsPortrait)
                presentDailyFlameIfNeeded()
                Task {
                    let activePlan = await StoreKitManager.shared.currentActivePlanKey()
                    syncStoreKitEntitlement(
                        planKey: activePlan,
                        allowRevoke: !StoreKitManager.shared.productsByID.isEmpty,
                        isExplicitUpdate: false
                    )
                }
            }
        }
        .onChange(of: permitsPortrait) { _, allowed in
            AppOrientationDelegate.update(allowPortrait: allowed)
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                stopAllAudio()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { notification in
            if notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                stopAllAudio()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.mediaServicesWereResetNotification)) { _ in
            stopAllAudio()
        }
    }

    @ViewBuilder
    private var paywallSheetContent: some View {
        let sheet = SubscriptionPaywallSheet(
            heartsState: heartsState,
            onActivatePro: { plan in
                var updated = heartsState
                updated.activatePro(plan: plan)
                storedHearts = updated.encoded()
            },
            onDeactivateProForTesting: {
                var updated = heartsState
                updated.deactivateProForTesting()
                storedHearts = updated.encoded()
            },
            onRefillHeartsForTesting: {
                var updated = heartsState
                updated.refillFull()
                storedHearts = updated.encoded()
            }
        )
        if #available(iOS 18.0, *) {
            sheet.presentationSizing(.page)
        } else {
            sheet
        }
    }

    @ViewBuilder
    private func routeDestination(_ route: GuitarRoute) -> some View {
        switch route {
        case .lesson(let id):
            if let lesson = lesson(for: id) {
                LessonPracticeView(
                    lesson: lesson,
                    audio: audio,
                    isComplete: completed.contains(lesson.id),
                    onComplete: { markCompleted(lesson.id) },
                    onPlayAlong: { openRoute(.playAlong(lesson.id)) }
                )
            }

        case .playAlong(let id):
            if let lesson = lesson(for: id) {
                PlayAlongView(lesson: lesson, audio: audio, chords: curriculum?.chords ?? []) { result in
                    var nextTracker = tracker
                    let hits = result.perfect + result.good
                    for skill in lesson.skills ?? [] {
                        nextTracker.observe(skill: skill, correct: hits, total: result.total, guess: 0.15)
                    }
                    storedSkills = SkillStore.save(nextTracker)
                    if result.accuracy >= 0.7 {
                        markCompleted(lesson.id)
                    }
                }
            }

        case .unit(let id):
            if let curriculum, let unit = curriculum.unit(id) {
                UnitView(
                    unit: unit,
                    curriculum: curriculum,
                    completed: completed,
                    starStore: starStore,
                    heartsState: heartsState,
                    onOpen: openRoute
                )
            }

        case .subLesson(let id):
            if let curriculum, let sub = CourseProgression.subLesson(id: id, in: curriculum) {
                SubLessonRunnerView(
                    subLesson: sub,
                    curriculum: curriculum,
                    audio: audio,
                    heartsState: heartsBinding,
                    starStore: starStoreBinding,
                    onMarkItemsCompleted: { ids in
                        var earnedPracticeCredit = false
                        for itemID in ids {
                            markCompleted(itemID)
                            if curriculum.drill(itemID) != nil || curriculum.theoryCard(itemID) != nil {
                                earnedPracticeCredit = true
                            }
                        }
                        if earnedPracticeCredit {
                            awardHeartForCompletedPractice()
                        }
                    },
                    onOpenPaywall: {
                        stopAllAudio()
                        showPaywall = true
                    },
                    onOpenNextSubLesson: {
                        let allSubs = CourseProgression.allSubLessons(in: curriculum)
                        if let idx = allSubs.firstIndex(where: { $0.id == sub.id }), idx + 1 < allSubs.count {
                            let nextSub = allSubs[idx + 1]
                            if !path.isEmpty { path.removeLast() }
                            openRoute(.subLesson(nextSub.id))
                        } else if !path.isEmpty {
                            path.removeLast()
                        }
                    }
                )
            }

        case .drill(let id):
            if let curriculum, let drill = curriculum.drill(id) {
                QuizView(drill: drill, chords: curriculum.chords) { correct, total in
                    var nextTracker = tracker
                    nextTracker.observe(skill: drill.skill, correct: correct, total: total, guess: 0.25)
                    storedSkills = SkillStore.save(nextTracker)
                    if Double(correct) / Double(max(1, total)) >= 0.70 {
                        markCompleted(drill.id)
                        awardHeartForCompletedPractice()
                    }
                }
            }

        case .theory(let id):
            if let curriculum, let card = curriculum.theoryCard(id) {
                TheoryCardsView(card: card, chords: curriculum.chords) {
                    markCompleted(card.id)
                    awardHeartForCompletedPractice()
                }
            }

        case .chordLibrary:
            if let curriculum {
                ChordLibraryView(chords: curriculum.chords, audio: audio)
            }

        case .placement:
            if let curriculum {
                PlacementTestView(
                    curriculum: curriculum,
                    audio: audio,
                    onSkipToSetup: {
                        stopAllAudio()
                        setupLevel = 0
                        tab = .learn
                        path = [.program]
                        showProgramSetup = true
                    },
                    onFinish: { level, features, probs, initialTracker in
                        stopAllAudio()
                        let snapshot = PlacementSnapshot(features: features, level: level, probabilities: probs, date: .now)
                        storedPlacement = PlacementHistoryStore.saveLatest(snapshot)
                        PlacementHistoryStore.append(features: features, level: level)
                        storedSkills = SkillStore.save(initialTracker)
                        setupLevel = level
                        tab = .learn
                        path = [.program]
                        showProgramSetup = true
                    }
                )
            }

        case .session:
            if let curriculum,
               let session = activeSession ?? currentPlan?.todaySession(on: .now, tracker: tracker, curriculum: curriculum, makeUp: true) {
                SessionRunnerView(session: session, curriculum: curriculum, audio: audio) { results in
                    completeSession(session, results: results, curriculum: curriculum)
                }
            }

        case .warmup:
            if let curriculum {
                WarmupView(
                    curriculum: curriculum,
                    audio: audio,
                    onAllowContinue: {
                        stopAllAudio()
                        refreshWarmupSummary()
                        if !path.isEmpty { path.removeLast() }
                    },
                    onClose: {
                        stopAllAudio()
                        refreshWarmupSummary()
                        if !path.isEmpty { path.removeLast() }
                    }
                )
            }

        case .rhythmPractice:
            RhythmPracticeView(audio: audio)

        case .scaleJam:
            ScaleJamView(curriculum: curriculum, audio: audio)

        case .chordTrainer:
            ChordTrainerView(curriculum: curriculum, audio: audio)

        case .metronome:
            MetronomeView(audio: audio)

        case .earTrainer:
            EarTrainerView(curriculum: curriculum, audio: audio) { skill, correct, total in
                var nextTracker = tracker
                nextTracker.observe(skill: skill, correct: correct, total: total, guess: 0.25)
                storedSkills = SkillStore.save(nextTracker)
                if Double(correct) / Double(max(1, total)) >= 0.70 {
                    awardHeartForCompletedPractice()
                }
            }

        case .program:
            ProgramView(
                curriculum: curriculum,
                plan: currentPlan,
                tracker: tracker,
                lastSnapshot: latestPlacement,
                audio: audio,
                onOpenPlacement: { openRoute(.placement) },
                onSavePlan: savePlan,
                onUpdateTracker: { storedSkills = SkillStore.save($0) },
                onStartSession: { session in
                    activeSession = session
                    openRoute(.session)
                }
            )

        case .imported(let uuid):
            ImportReviewView(recordID: uuid, store: importedStore, audio: audio, open: openRoute)
        }
    }

    private func lesson(for id: String) -> GuitarLesson? {
        curriculum?.lesson(id) ?? importedStore.lesson(for: id)
    }

    private func completeSession(_ session: ProgramPlan.Session, results: [String: Double], curriculum: Curriculum) {
        var nextTracker = tracker
        var earnedPracticeCredit = false
        for (itemID, score) in results {
            guard let item = curriculum.item(itemID) else { continue }
            switch item {
            case .theory(let card):
                markCompleted(card.id)
                earnedPracticeCredit = true
            case .drill(let drill):
                let correct = Int((score * 8).rounded())
                nextTracker.observe(skill: drill.skill, correct: correct, total: 8, guess: 0.25)
                if score >= 0.7 {
                    markCompleted(drill.id)
                    earnedPracticeCredit = true
                }
            case .lesson(let lesson):
                let total = max(1, lesson.noteCount)
                let hits = Int((score * Double(total)).rounded())
                for skill in lesson.skills ?? [] {
                    nextTracker.observe(skill: skill, correct: hits, total: total, guess: 0.15)
                }
                if score >= 0.7 { markCompleted(lesson.id) }
            }
        }
        if earnedPracticeCredit {
            awardHeartForCompletedPractice()
        }
        storedSkills = SkillStore.save(nextTracker)

        if var plan = currentPlan {
            plan.complete(session: session, results: results, curriculum: curriculum, on: .now)
            savePlan(plan)
            ProgramReminders.sync(plan: plan)
        }
        WarmupStore.recordActivity()
        refreshWarmupSummary()
        activeSession = nil
    }

    private func savePlan(_ plan: ProgramPlan?) {
        demoPlanOverride = nil
        if let plan, let data = try? JSONEncoder().encode(plan) {
            storedProgram = data
        } else {
            storedProgram = Data()
        }
    }

    private func placeholderScreen(title: String) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.system(.title, design: .rounded, weight: .bold))
            Text("Sắp ra mắt")
                .font(.subheadline)
                .foregroundStyle(GuitarTheme.muted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(GuitarTheme.background, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
    }

    private var topNavLayout: some View {
        GeometryReader { layout in
            let phonePortrait = UIDevice.current.userInterfaceIdiom == .phone &&
                layout.size.width < 600 && layout.size.height > layout.size.width
            NavigationStack(path: $path) {
                tabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(GuitarTheme.background.ignoresSafeArea())
                    .safeAreaInset(edge: .top, spacing: 0) {
                        if path.isEmpty {
                            if phonePortrait { phoneHeader } else { topNavigationBar }
                        }
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if path.isEmpty && phonePortrait { phoneNavigation }
                    }
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: GuitarRoute.self) { route in
                        routeDestination(route)
                    }
            }
        }
    }

    private var phoneHeader: some View {
        HStack(spacing: 10) {
            SakuraIcon(.learn, size: 22, color: GuitarTheme.primary)
                .frame(width: 38, height: 38)
                .background(GuitarTheme.mintSoft, in: RoundedRectangle(cornerRadius: 12))
            Text("Sakura Guitar")
                .font(.headline.weight(.bold))
                .foregroundStyle(GuitarTheme.ink)
            Spacer()
            Button {
                stopAllAudio()
                showSettings = true
            } label: {
                SakuraIcon(.settings, size: 19, color: GuitarTheme.ink)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Cài đặt")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(GuitarTheme.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(GuitarTheme.border).frame(height: 1) }
    }

    private var phoneNavigation: some View {
        HStack(spacing: 0) {
            ForEach(GuitarTab.topNavTabs, id: \.self) { item in
                let selected = tab == item
                Button { select(item) } label: {
                    VStack(spacing: 3) {
                        SakuraIcon(item.sakuraIcon, size: 20, color: selected ? GuitarTheme.primary : GuitarTheme.muted)
                        Text(item.title)
                            .font(.caption2.weight(selected ? .bold : .medium))
                            .foregroundStyle(selected ? GuitarTheme.primary : GuitarTheme.muted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .background(GuitarTheme.surface)
        .overlay(alignment: .top) { Rectangle().fill(GuitarTheme.border).frame(height: 1) }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .learn:
            LearnGuitarView(
                curriculum: curriculum,
                completed: completed,
                audio: audio,
                streakSummary: warmupSummary,
                starStore: starStore,
                heartsState: heartsState,
                onOpenStreak: openStreakOverlay,
                onOpenSubscription: {
                    stopAllAudio()
                    showPaywall = true
                },
                open: openRoute
            )
        case .program:
            ProgramView(
                curriculum: curriculum,
                plan: currentPlan,
                tracker: tracker,
                lastSnapshot: latestPlacement,
                audio: audio,
                onOpenPlacement: { openRoute(.placement) },
                onSavePlan: savePlan,
                onUpdateTracker: { storedSkills = SkillStore.save($0) },
                onStartSession: { session in
                    activeSession = session
                    openRoute(.session)
                }
            )
        case .library:
            LibraryView(
                store: importedStore,
                isSubscriber: heartsState.isSubscriber,
                quotaStore: tabScanQuota,
                onOpenPaywall: {
                    stopAllAudio()
                    showPaywall = true
                },
                open: openRoute
            ) {
                stopAllAudio()
                if tabScanQuota.canScan(isPro: heartsState.isSubscriber) {
                    showImport = true
                } else {
                    showPaywall = true
                }
            }
        case .studio:
            StudioHubView(
                curriculum: curriculum,
                completed: completed,
                warmupSummary: warmupSummary,
                open: openRoute
            )
        case .tune:
            TunerView(
                audio: audio,
                isModalPresented: showSettings || showPaywall || showProgramSetup || showImport || showDailyFlame || showOnboarding || splash
            )
        }
    }

    private var isCompactLandscape: Bool {
        verticalSizeClass == .compact
    }

    private var topNavigationBar: some View {
        let barHeight: CGFloat = isCompactLandscape ? 50 : 58
        let earnedStars = curriculum.map { starStore.totalStars(in: $0).earned } ?? 0
        let currentHearts = heartsState

        return HStack(spacing: isCompactLandscape ? 8 : 14) {
            // Left: Streak + Stars + Hearts clean hairline capsules
            HStack(spacing: isCompactLandscape ? 6 : 8) {
                Button(action: openStreakOverlay) {
                    HStack(spacing: 7) {
                        HStack(spacing: 4) {
                            SakuraIcon(
                                .flame,
                                size: isCompactLandscape ? 15 : 17,
                                color: warmupSummary.activeToday ? GuitarTheme.starGold : GuitarTheme.inkSecondary
                            )
                            Text("\(warmupSummary.streakDays)")
                                .font(.system(isCompactLandscape ? .caption : .subheadline, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(warmupSummary.activeToday ? GuitarTheme.ink : GuitarTheme.inkSecondary)
                        }

                        Rectangle()
                            .fill(GuitarTheme.border)
                            .frame(width: 1, height: 14)

                        HStack(spacing: 4) {
                            SakuraIcon(.starFilled, size: isCompactLandscape ? 13 : 14, color: GuitarTheme.starGold)
                            Text("\(earnedStars)")
                                .font(.system(isCompactLandscape ? .caption : .subheadline, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.ink)
                        }
                    }
                    .padding(.horizontal, isCompactLandscape ? 10 : 13)
                    .frame(height: isCompactLandscape ? 34 : 38)
                    .guitarHairlinePill()
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Chuỗi \(warmupSummary.streakDays) ngày, \(earnedStars) sao")

                Button {
                    stopAllAudio()
                    showPaywall = true
                } label: {
                    HStack(spacing: 5) {
                        SakuraIcon(
                            currentHearts.isSubscriber ? .crown : (currentHearts.hearts > 0 ? .heartFilled : .heart),
                            size: isCompactLandscape ? 14 : 15,
                            color: currentHearts.isSubscriber ? GuitarTheme.starGold : GuitarTheme.pink
                        )
                        Text(currentHearts.isSubscriber ? "PRO" : "\(currentHearts.hearts)/\(HeartsState.maxFreeHearts)")
                            .font(.system(isCompactLandscape ? .caption : .subheadline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(
                                currentHearts.isSubscriber
                                    ? GuitarTheme.ink
                                    : (currentHearts.hearts == 0 ? GuitarTheme.pink : GuitarTheme.ink)
                            )
                    }
                    .padding(.horizontal, isCompactLandscape ? 10 : 12)
                    .frame(height: isCompactLandscape ? 34 : 38)
                    .guitarHairlinePill(
                        fill: GuitarTheme.surface,
                        border: currentHearts.hearts == 0 && !currentHearts.isSubscriber
                            ? GuitarTheme.pink.opacity(0.6)
                            : GuitarTheme.border
                    )
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(currentHearts.isSubscriber ? "Sakura Pro mạng vô hạn" : "\(currentHearts.hearts) trên \(HeartsState.maxFreeHearts) mạng")
            }

            Spacer(minLength: 4)

            // Center: Clean US 4-tab pill selector
            HStack(spacing: 3) {
                ForEach(GuitarTab.topNavTabs, id: \.self) { item in
                    let selected = tab == item
                    Button { select(item) } label: {
                        HStack(spacing: 6) {
                            SakuraIcon(
                                item.sakuraIcon,
                                size: isCompactLandscape ? 15 : 17,
                                color: selected ? .white : GuitarTheme.chipInactiveText
                            )
                            Text(item.title)
                                .font(.system(isCompactLandscape ? .caption : .subheadline, design: .rounded, weight: selected ? .bold : .semibold))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, isCompactLandscape ? 12 : 16)
                        .frame(height: isCompactLandscape ? 32 : 36)
                        .foregroundStyle(selected ? GuitarTheme.onMint : GuitarTheme.chipInactiveText)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(GuitarTheme.primary)
                                    .shadow(color: GuitarTheme.primary.opacity(0.22), radius: 5, x: 0, y: 2)
                            }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(3)
            .background(GuitarTheme.surfaceMuted, in: Capsule())
            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))

            Spacer(minLength: 4)

            // Right: Settings hairline pill
            Button {
                stopAllAudio()
                showSettings = true
            } label: {
                HStack(spacing: 6) {
                    SakuraIcon(.settings, size: isCompactLandscape ? 15 : 17, color: GuitarTheme.ink)
                    if !isCompactLandscape {
                        Text("Cài đặt")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .lineLimit(1)
                    }
                }
                .foregroundStyle(GuitarTheme.ink)
                .padding(.horizontal, isCompactLandscape ? 11 : 13)
                .frame(height: isCompactLandscape ? 34 : 38)
                .guitarHairlinePill()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cài đặt")
        }
        .padding(.horizontal, isCompactLandscape ? 16 : 24)
        .frame(maxWidth: .infinity, minHeight: barHeight, maxHeight: barHeight)
        .background(GuitarTheme.surface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(GuitarTheme.border)
                .frame(height: 1)
        }
    }

    private func stopAllAudio() {
        audio.stop()
        VoiceTutor.shared.stop()
    }

    private func syncStoreKitEntitlement(planKey: String?, allowRevoke: Bool, isExplicitUpdate: Bool) {
        var currentHearts = HeartsState.load(from: storedHearts)
        if let planKey {
            if !currentHearts.isSubscriber || currentHearts.subscriptionPlan != planKey {
                currentHearts.activatePro(plan: planKey)
                storedHearts = currentHearts.encoded()
            }
        } else if allowRevoke {
            #if DEBUG
            let shouldRevoke = isExplicitUpdate
            #else
            let shouldRevoke = true
            #endif
            if shouldRevoke, currentHearts.isSubscriber {
                currentHearts.isSubscriber = false
                currentHearts.subscriptionPlan = nil
                storedHearts = currentHearts.encoded()
            }
        }
    }

    private func select(_ item: GuitarTab) {
        guard item != tab else { return }
        stopAllAudio()
        tab = item
        if !path.isEmpty {
            path.removeAll()
        }
        refreshWarmupSummary()
    }

    private func refreshWarmupSummary() {
        warmupSummary = WarmupStore.loadSummary()
    }

    private func presentDailyFlameIfNeeded() {
        refreshWarmupSummary()
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "skipDailyFlame") { return }
        #endif
        guard !splash, !showOnboarding, !showPaywall, path.isEmpty, !showProgramSetup, !showImport, WarmupStore.shouldShowDailyFlame() else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            showDailyFlame = true
        }
    }

    private func openStreakOverlay() {
        stopAllAudio()
        refreshWarmupSummary()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            showDailyFlame = true
        }
    }

    private func dismissDailyFlame() {
        WarmupStore.markDailyFlameShown()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            showDailyFlame = false
        }
        refreshWarmupSummary()
    }

    private func openNextLearnHeroRoute() {
        if let next = LearnGuitarView.nextSubLesson(in: curriculum, starStore: starStore) {
            tab = .learn
            openRoute(.subLesson(next.subLesson.id))
            return
        }
        guard let target = LearnGuitarView.continueTarget(in: curriculum, completed: completed) else { return }
        tab = .learn
        openRoute(LearnGuitarView.route(for: target.item))
    }

    private func openRoute(_ route: GuitarRoute) {
        stopAllAudio()
        if case .subLesson = route, !heartsState.canStartLesson(now: Date().timeIntervalSince1970) {
            showPaywall = true
            return
        }
        path.append(route)
    }

    private func markCompleted(_ id: String) {
        storedCompleted = completed.union([id]).sorted().joined(separator: "|")
        WarmupStore.recordActivity()
        refreshWarmupSummary()
    }

    private func awardHeartForCompletedPractice() {
        var updated = HeartsState.load(from: storedHearts)
        if updated.earnHeart(now: Date().timeIntervalSince1970) {
            storedHearts = updated.encoded()
        }
    }

    #if DEBUG
    private func parseDebugRoute(_ spec: String) -> GuitarRoute? {
        let parts = spec.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let kind = String(parts[0])
        let arg = parts.count > 1 ? String(parts[1]) : ""
        switch kind {
        case "lesson": return .lesson(arg)
        case "playAlong": return .playAlong(arg)
        case "unit": return .unit(arg)
        case "subLesson": return .subLesson(arg)
        case "drill": return .drill(arg)
        case "theory": return .theory(arg)
        case "chordLibrary": return .chordLibrary
        case "placement": return .placement
        case "program": return .program
        case "session": return .session
        case "warmup": return .warmup
        case "scaleJam": return .scaleJam
        case "chordTrainer": return .chordTrainer
        case "metronome": return .metronome
        case "earTrainer": return .earTrainer
        default: return nil
        }
    }
    #endif
}
