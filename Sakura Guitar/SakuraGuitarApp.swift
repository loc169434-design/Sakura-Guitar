import AVFoundation
import SwiftUI

@main
struct SakuraGuitarApp: App {
    var body: some Scene {
        WindowGroup { GuitarRoot() }
    }
}

enum GuitarRoute: Hashable {
    case lesson(String)
    case playAlong(String)
    case unit(String)
    case drill(String)
    case theory(String)
    case chordLibrary
    case placement
    case session
    case warmup
    case scaleJam
    case chordTrainer
    case metronome
    case earTrainer
    case imported(UUID)
}

private enum GuitarTab: String, CaseIterable {
    case learn, program, library, studio, tune

    var title: String {
        switch self {
        case .learn: "Học"
        case .program: "Lộ trình"
        case .library: "Bài hát"
        case .studio: "Phòng tập"
        case .tune: "Lên dây"
        }
    }

    var icon: String {
        switch self {
        case .learn: "graduationcap.fill"
        case .program: "map.fill"
        case .library: "music.note.list"
        case .studio: "metronome.fill"
        case .tune: "tuningfork"
        }
    }
}

struct GuitarRoot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("guitar.completed.v1") private var storedCompleted = ""
    @AppStorage("guitar.skills.v1") private var storedSkills = Data()
    @AppStorage("guitar.program.v1") private var storedProgram = Data()
    @AppStorage("guitar.placement.v1") private var storedPlacement = Data()

    @State private var audio = GuitarAudio()
    @State private var importedStore = ImportedTabStore()
    @State private var tab: GuitarTab
    @State private var path: [GuitarRoute] = []
    @State private var warmupSummary = WarmupStore.loadSummary()
    @State private var showDailyFlame = false
    @State private var splash: Bool
    @State private var activeSession: ProgramPlan.Session?
    @State private var showProgramSetup: Bool
    @State private var showImport = false
    @State private var setupLevel = 0
    @State private var demoPlanOverride: ProgramPlan?
    private let forceSidebar: Bool

    init() {
        #if DEBUG
        let defaults = UserDefaults.standard
        let startTabName = defaults.string(forKey: "startTab") ?? ""
        _tab = State(initialValue: GuitarTab(rawValue: startTabName) ?? .learn)
        _splash = State(initialValue: !defaults.bool(forKey: "skipSplash"))
        _showProgramSetup = State(initialValue: defaults.bool(forKey: "openProgramSetup"))
        forceSidebar = defaults.bool(forKey: "forceSidebar")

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
        _tab = State(initialValue: .learn)
        _splash = State(initialValue: true)
        _showProgramSetup = State(initialValue: false)
        _demoPlanOverride = State(initialValue: nil)
        forceSidebar = false
        #endif
    }

    private var useSidebar: Bool {
        GuitarTheme.isWide(horizontalSizeClass) || forceSidebar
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

    var body: some View {
        ZStack {
            Group {
                if useSidebar {
                    iPadLayout
                } else {
                    iPhoneLayout
                }
            }
            .tint(GuitarTheme.action)
            .accessibilityHidden(splash || showDailyFlame)

            if showDailyFlame, !splash {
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

            if splash {
                StudioSplash { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { splash = false } }
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showProgramSetup) {
            if let curriculum {
                ProgramSetupView(
                    level: setupLevel,
                    curriculum: curriculum,
                    existingPlan: nil
                ) { newPlan in
                    savePlan(newPlan)
                    tab = .program
                }
            }
        }
        .sheet(isPresented: $showImport) {
            TabImportView(store: importedStore) { id in
                showImport = false
                tab = .library
                path.append(.imported(id))
            }
        }
        .onAppear {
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
        .onChange(of: path) { _, newPath in
            refreshWarmupSummary()
            if newPath.isEmpty {
                presentDailyFlameIfNeeded()
            }
        }
        .onChange(of: storedCompleted) { _, _ in
            refreshWarmupSummary()
        }
        .onChange(of: scenePhase) { _, value in
            // The permission prompt temporarily makes the scene inactive.
            if value == .background || (value == .inactive && audio.mode != .requesting) { audio.stop() }
            if value == .active { presentDailyFlameIfNeeded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            if notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                audio.stop()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { notification in
            if notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                audio.stop()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.mediaServicesWereResetNotification)) { _ in
            audio.stop()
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
                UnitView(unit: unit, curriculum: curriculum, completed: completed, onOpen: openRoute)
            }

        case .drill(let id):
            if let curriculum, let drill = curriculum.drill(id) {
                QuizView(drill: drill, chords: curriculum.chords) { correct, total in
                    var nextTracker = tracker
                    nextTracker.observe(skill: drill.skill, correct: correct, total: total, guess: 0.25)
                    storedSkills = SkillStore.save(nextTracker)
                    if Double(correct) / Double(max(1, total)) >= 0.70 {
                        markCompleted(drill.id)
                    }
                }
            }

        case .theory(let id):
            if let curriculum, let card = curriculum.theoryCard(id) {
                TheoryCardsView(card: card, chords: curriculum.chords) {
                    markCompleted(card.id)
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
                        setupLevel = 0
                        showProgramSetup = true
                    },
                    onFinish: { level, features, probs, initialTracker in
                        let snapshot = PlacementSnapshot(features: features, level: level, probabilities: probs, date: .now)
                        storedPlacement = PlacementHistoryStore.saveLatest(snapshot)
                        PlacementHistoryStore.append(features: features, level: level)
                        storedSkills = SkillStore.save(initialTracker)
                        setupLevel = level
                        path.removeAll()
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
                        audio.stop()
                        refreshWarmupSummary()
                        if !path.isEmpty { path.removeLast() }
                    },
                    onClose: {
                        audio.stop()
                        refreshWarmupSummary()
                        if !path.isEmpty { path.removeLast() }
                    }
                )
            }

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
            }

        case .imported(let uuid):
            ImportReviewView(recordID: uuid, store: importedStore, audio: audio, open: openRoute)
        }
    }

    private func lesson(for id: String) -> GuitarLesson? {
        curriculum?.lesson(id) ?? importedStore.lesson(for: id)
    }

    private func completeSession(_ session: ProgramPlan.Session, results: [String: Double], curriculum: Curriculum) {
        var nextTracker = tracker
        for (itemID, score) in results {
            guard let item = curriculum.item(itemID) else { continue }
            switch item {
            case .theory(let card):
                markCompleted(card.id)
            case .drill(let drill):
                let correct = Int((score * 8).rounded())
                nextTracker.observe(skill: drill.skill, correct: correct, total: 8, guess: 0.25)
                if score >= 0.7 { markCompleted(drill.id) }
            case .lesson(let lesson):
                let total = max(1, lesson.noteCount)
                let hits = Int((score * Double(total)).rounded())
                for skill in lesson.skills ?? [] {
                    nextTracker.observe(skill: skill, correct: hits, total: total, guess: 0.15)
                }
                if score >= 0.7 { markCompleted(lesson.id) }
            }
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
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private var iPhoneLayout: some View {
        NavigationStack(path: $path) {
            tabContent
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if path.isEmpty { tabBar }
                }
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: GuitarRoute.self) { route in
                    routeDestination(route)
                }
        }
    }

    private var iPadLayout: some View {
        NavigationStack(path: $path) {
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 248)
                Rectangle()
                    .fill(.white.opacity(0.06))
                    .frame(width: 1)
                    .ignoresSafeArea()
                tabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(GuitarTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: GuitarRoute.self) { route in
                routeDestination(route)
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .learn:
            LearnGuitarView(
                curriculum: curriculum,
                completed: completed,
                streakSummary: warmupSummary,
                onOpenStreak: openStreakOverlay,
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
            LibraryView(store: importedStore, open: openRoute) {
                showImport = true
            }
        case .studio:
            StudioHubView(
                curriculum: curriculum,
                completed: completed,
                warmupSummary: warmupSummary,
                open: openRoute
            )
        case .tune:
            TunerView(audio: audio)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: "guitars.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .frame(width: 36, height: 36)
                    .background(GuitarTheme.primary.opacity(0.25), in: RoundedRectangle(cornerRadius: 10))
                Text("Sakura Guitar")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
            }
            .padding(.top, 8)

            warmupChip

            VStack(spacing: 6) {
                ForEach(GuitarTab.allCases, id: \.self) { item in
                    let selected = tab == item
                    Button {
                        selectFromSidebar(item)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.icon)
                                .font(.body.weight(.semibold))
                                .frame(width: 24)
                            Text(item.title)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .foregroundStyle(selected ? .white : GuitarTheme.muted)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(GuitarTheme.primary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            Spacer(minLength: 8)

            sidebarTodayCard
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var warmupChip: some View {
        Button(action: openStreakOverlay) {
            HStack(spacing: 10) {
                StreakFlame(size: 26, lit: warmupSummary.activeToday)
                Text("\(warmupSummary.streakDays)")
                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(warmupSummary.activeToday ? GuitarTheme.gold : GuitarTheme.muted)
                Spacer(minLength: 4)
                Label("\(warmupSummary.points)", systemImage: "star.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(.white.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Chuỗi \(warmupSummary.streakDays) ngày, \(warmupSummary.points) điểm")
    }

    private var sidebarTodayCard: some View {
        let nextTarget = LearnGuitarView.continueTarget(in: curriculum, completed: completed)

        return BentoCard("Hôm nay", icon: "sparkles", tint: GuitarTheme.mint, padding: 12) {
            HStack(spacing: 6) {
                Image(systemName: warmupSummary.passedToday ? "checkmark.circle.fill" : "bolt.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(warmupSummary.passedToday ? GuitarTheme.mint : GuitarTheme.gold)
                Text(warmupSummary.passedToday ? "Đã khởi động" : "Ôn \(warmupSummary.requiredToday) câu")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(warmupSummary.passedToday ? GuitarTheme.mint : GuitarTheme.muted)
                    .lineLimit(1)
            }

            if let plan = currentPlan {
                let dayNum = (plan.dayIndex(on: .now) ?? (plan.length - 1)) + 1
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.teal)
                    Text("Lộ trình · Ngày \(dayNum)/\(plan.length)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }
            }

            if let nextTarget {
                Button {
                    tab = .learn
                    if !path.isEmpty { path.removeAll() }
                    openRoute(LearnGuitarView.route(for: nextTarget.item))
                } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tiếp tục")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(GuitarTheme.mint)
                            Text(nextTarget.item.title)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "play.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.onMint)
                            .frame(width: 28, height: 28)
                            .background(GuitarTheme.mint, in: Circle())
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(GuitarTab.allCases, id: \.self) { item in
                let selected = tab == item
                Button { select(item) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item.icon)
                            .font(.body.weight(.semibold))
                        if selected {
                            Text(item.title)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    .padding(.horizontal, selected ? 14 : 10)
                    .frame(maxWidth: selected ? .infinity : nil, minHeight: 46)
                    .foregroundStyle(selected ? .white : GuitarTheme.muted)
                    .background {
                        if selected {
                            Capsule().fill(GuitarTheme.primary)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(8)
        .background(GuitarTheme.surface, in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.06), lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }

    private func select(_ item: GuitarTab) {
        guard item != tab else { return }
        audio.stop()
        tab = item
    }

    private func selectFromSidebar(_ item: GuitarTab) {
        audio.stop()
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
        guard !splash, path.isEmpty, !showProgramSetup, !showImport, WarmupStore.shouldShowDailyFlame() else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            showDailyFlame = true
        }
    }

    private func openStreakOverlay() {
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
        guard let target = LearnGuitarView.continueTarget(in: curriculum, completed: completed) else { return }
        tab = .learn
        openRoute(LearnGuitarView.route(for: target.item))
    }

    private func openRoute(_ route: GuitarRoute) {
        audio.stop()
        path.append(route)
    }

    private func markCompleted(_ id: String) {
        storedCompleted = completed.union([id]).sorted().joined(separator: "|")
        WarmupStore.recordActivity()
        refreshWarmupSummary()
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
        case "drill": return .drill(arg)
        case "theory": return .theory(arg)
        case "chordLibrary": return .chordLibrary
        case "placement": return .placement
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
