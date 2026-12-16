import SwiftUI

struct ProgramView: View {
    let curriculum: Curriculum?
    let plan: ProgramPlan?
    let tracker: SkillTracker
    let lastSnapshot: PlacementSnapshot?
    let audio: GuitarAudio
    let onOpenPlacement: () -> Void
    let onSavePlan: (ProgramPlan?) -> Void
    let onUpdateTracker: (SkillTracker) -> Void
    let onStartSession: (ProgramPlan.Session) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.isPresented) private var isPresented
    @AppStorage("guitar.completed.v1") private var storedCompleted = ""
    @AppStorage("studio.bestChordCPM.v1") private var bestChordCPM = 0
    @AppStorage("studio.earBest.v1") private var bestEarPercent = 0
    @State private var warmupSummary = WarmupStore.loadSummary()
    @State private var showSetup = false
    @State private var showCheckin = false
    @State private var showDeleteConfirm = false
    @State private var makeUpToday = false
    @State private var skillsExpanded = false
    @State private var containerWidth: CGFloat = 0

    private var completed: Set<String> {
        Set(storedCompleted.split(separator: "|").map(String.init))
    }

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var useTwoColumns: Bool {
        isWide && (containerWidth == 0 || containerWidth >= 550)
    }

    private let levelNames = ["Mới bắt đầu", "Cơ bản", "Trung cấp", "Khá"]
    private let weekdayOrder: [(Int, String)] = [
        (2, "T2"), (3, "T3"), (4, "T4"), (5, "T5"), (6, "T6"), (7, "T7"), (1, "CN")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let plan, let curriculum {
                    activeProgramBody(plan: plan, curriculum: curriculum)
                } else {
                    emptyProgramBody
                }
            }
            .guitarReadWidth($containerWidth)
            .guitarWidePage(isRegular: isWide)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            warmupSummary = WarmupStore.loadSummary()
        }
        .sheet(isPresented: $showSetup) {
            if let curriculum {
                ProgramSetupView(
                    level: plan?.level ?? 0,
                    curriculum: curriculum,
                    existingPlan: plan
                ) { updated in
                    onSavePlan(updated)
                }
            }
        }
        .sheet(isPresented: $showCheckin) {
            if let plan, let curriculum {
                WeeklyCheckinView(
                    curriculum: curriculum,
                    plan: plan,
                    tracker: tracker,
                    lastSnapshot: lastSnapshot,
                    audio: audio
                ) { newLevel, accuracy, nextTracker, jumpStage in
                    onUpdateTracker(nextTracker)
                    var updated = plan
                    let dayIdx = updated.dayIndex(on: .now) ?? 0
                    updated.checkins.append(ProgramPlan.Checkin(dayIndex: dayIdx, level: newLevel, accuracy: accuracy))
                    if let jumpStage {
                        updated.level = newLevel
                        updated.startStage = jumpStage
                        updated.pointer = 0
                    }
                    onSavePlan(updated)
                }
            }
        }
        .confirmationDialog("Xoá lộ trình?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Xoá lộ trình", role: .destructive) {
                ProgramReminders.sync(plan: nil)
                onSavePlan(nil)
            }
            Button("Huỷ", role: .cancel) {}
        }
    }

    private var emptyProgramBody: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                if isPresented {
                    GuitarBackButton()
                }
                Text("Lộ trình")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .accessibilityAddTraits(.isHeader)
            }

            VStack(alignment: .leading, spacing: 14) {
                Text("60 – 90 ngày")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.mintSoft, in: Capsule())

                Text("Kiểm tra trình độ")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)

                Button {
                    onOpenPlacement()
                } label: {
                    Label("Bắt đầu", systemImage: "play.fill")
                }
                .buttonStyle(GuitarButtonStyle(primary: true))
            }
            .guitarCard(padding: 22, radius: 24, fill: GuitarTheme.surface, border: GuitarTheme.border, lip: GuitarTheme.lip)

            Button("Bỏ qua · bắt đầu từ đầu") {
                showSetup = true
            }
            .buttonStyle(GuitarButtonStyle(primary: false))
        }
        .frame(maxWidth: isWide ? GuitarTheme.readableMaxWidth : .infinity)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func activeProgramBody(plan: ProgramPlan, curriculum: Curriculum) -> some View {
        let dayNum = (plan.dayIndex(on: .now) ?? (plan.length - 1)) + 1
        let levelTitle = levelNames[min(max(0, plan.level), 3)]

        // Header
        HStack(spacing: 10) {
            if isPresented {
                GuitarBackButton()
            }
            Text("Lộ trình")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()

            Text("Ngày \(dayNum)/\(plan.length)")
                .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(GuitarTheme.surface, in: Capsule())
                .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.5))

            Text(levelTitle)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(GuitarTheme.primary, in: Capsule())

            Menu {
                Button("Sửa lịch") { showSetup = true }
                Button("Làm lại kiểm tra") { onOpenPlacement() }
                Button("Xoá lộ trình", role: .destructive) { showDeleteConfirm = true }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.title2)
                    .foregroundStyle(GuitarTheme.muted)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Tuỳ chọn lộ trình")
        }

        if isWide {
            if useTwoColumns {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        weekStrip(plan: plan)
                        behindChip(plan: plan)
                        checkinCard(plan: plan)
                        todayHero(plan: plan, curriculum: curriculum)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    VStack(alignment: .leading, spacing: 14) {
                        planHeatmapCard(plan: plan)
                        BentoCard("Kỹ năng", icon: "gauge.with.dots.needle.67percent", tint: GuitarTheme.mint) {
                            skillsBars
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            } else {
                weekStrip(plan: plan)
                behindChip(plan: plan)
                checkinCard(plan: plan)
                todayHero(plan: plan, curriculum: curriculum)
                planHeatmapCard(plan: plan)
                BentoCard("Kỹ năng", icon: "gauge.with.dots.needle.67percent", tint: GuitarTheme.mint) {
                    skillsBars
                }
            }

            stagesSection(plan: plan, curriculum: curriculum, columnCount: useTwoColumns ? 3 : 2, showRichStages: true)
            achievementsSection(curriculum: curriculum, columnCount: useTwoColumns ? 4 : 2)
        } else {
            weekStrip(plan: plan)
            behindChip(plan: plan)
            checkinCard(plan: plan)
            todayHero(plan: plan, curriculum: curriculum)
            stagesSection(plan: plan, curriculum: curriculum, columnCount: 2, showRichStages: false)

            // Skill bars (collapsed by default)
            DisclosureGroup("Kỹ năng", isExpanded: $skillsExpanded) {
                skillsBars
                    .padding(.top, 8)
            }
            .font(.system(.headline, design: .rounded, weight: .bold))
            .guitarCard()

            achievementsSection(curriculum: curriculum, columnCount: 2)
        }
    }

    private func achievementsSection(curriculum: Curriculum, columnCount: Int) -> some View {
        let badges = AchievementEngine.evaluate(
            completed: completed,
            curriculum: curriculum,
            streakDays: warmupSummary.streakDays,
            longestStreak: warmupSummary.longestStreak,
            bestChordCPM: bestChordCPM,
            bestEarPercent: bestEarPercent
        )
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnCount)
        return AchievementsShelfCard(badges: badges, columns: columns)
    }

    @ViewBuilder
    private func behindChip(plan: ProgramPlan) -> some View {
        let behind = plan.behindCount(on: .now)
        if behind > 0 {
            Label("Chậm \(behind) buổi", systemImage: "clock.badge.exclamationmark")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.gold)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(GuitarTheme.gold.opacity(0.16), in: Capsule())
        }
    }

    @ViewBuilder
    private func checkinCard(plan: ProgramPlan) -> some View {
        if plan.checkinDue(on: .now) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Kiểm tra tuần")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Text("Ước tính lại trình độ")
                        .font(.caption)
                        .foregroundStyle(GuitarTheme.muted)
                }
                Spacer()
                Button("Bắt đầu") { showCheckin = true }
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(GuitarTheme.mint, in: Capsule())
            }
            .guitarCard()
        }
    }

    private func todayItemsCard(plan: ProgramPlan, curriculum: Curriculum) -> some View {
        let session = plan.todaySession(on: .now, tracker: tracker, curriculum: curriculum, makeUp: true)
        let isScheduledToday = plan.todaySession(on: .now, tracker: tracker, curriculum: curriculum, makeUp: makeUpToday) != nil

        return BentoCard("Hôm nay", icon: "list.bullet.circle.fill", tint: GuitarTheme.mint) {
            if let session {
                let items = session.items.compactMap { curriculum.item($0) }
                if items.isEmpty {
                    Text("Hoàn thành tất cả bài học trong lộ trình")
                        .font(.subheadline)
                        .foregroundStyle(GuitarTheme.muted)
                } else {
                    VStack(spacing: 8) {
                        ForEach(items, id: \.id) { item in
                            HStack(spacing: 10) {
                                Image(systemName: icon(for: item))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(GuitarTheme.mint)
                                    .frame(width: 28, height: 28)
                                    .background(GuitarTheme.raised, in: Circle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(GuitarTheme.ink)
                                        .lineLimit(1)
                                    Text(itemKindLabel(item))
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(GuitarTheme.muted)
                                }

                                Spacer(minLength: 4)

                                Text("\(estimatedMinutes(for: item, plan: plan, count: max(1, items.count))) phút")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.lavender)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(GuitarTheme.raised, in: Capsule())
                            }
                            .padding(10)
                            .background(GuitarTheme.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
            }
        } trailing: {
            if let session {
                Button(isScheduledToday ? "Bắt đầu" : "Tập thêm") {
                    onStartSession(session)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.onMint)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(GuitarTheme.mint, in: Capsule())
            }
        }
    }

    private func planHeatmapCard(plan: ProgramPlan) -> some View {
        let calendar = Calendar.current
        let start = calendar.date(from: plan.startDay) ?? .now
        let startRow = (calendar.component(.weekday, from: start) + 5) % 7
        let totalSlots = startRow + plan.length
        let columnCount = (totalSlots + 6) / 7
        let todayIdx = plan.dayIndex(on: .now)
        let scheduledSet = Set(plan.scheduledDays())

        return BentoCard("Lịch \(plan.length) ngày", icon: "calendar", tint: GuitarTheme.teal) {
            HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 4) {
                    ForEach(["T2", "T3", "T4", "T5", "T6", "T7", "CN"], id: \.self) { label in
                        Text(label)
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(GuitarTheme.muted)
                            .frame(height: 14)
                    }
                }

                HStack(spacing: 4) {
                    ForEach(0..<columnCount, id: \.self) { col in
                        VStack(spacing: 4) {
                            ForEach(0..<7, id: \.self) { row in
                                let slot = col * 7 + row
                                let dayIdx = slot - startRow
                                if (0..<plan.length).contains(dayIdx) {
                                    let isDone = plan.completedDays.contains(dayIdx)
                                    let isToday = dayIdx == todayIdx
                                    let isScheduled = scheduledSet.contains(dayIdx)
                                    let isPast = todayIdx.map { dayIdx < $0 } ?? false
                                    let fill: Color = if isDone {
                                        GuitarTheme.mint
                                    } else if isToday {
                                        GuitarTheme.primary
                                    } else if isScheduled && isPast {
                                        GuitarTheme.warning.opacity(0.78)
                                    } else if isScheduled {
                                        GuitarTheme.teal.opacity(0.42)
                                    } else {
                                        GuitarTheme.raised.opacity(0.55)
                                    }
                                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                        .fill(fill)
                                        .overlay {
                                            if isToday {
                                                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                                                    .stroke(GuitarTheme.ink, lineWidth: 1.5)
                                            }
                                        }
                                        .frame(maxWidth: 16, minHeight: 14, maxHeight: 14)
                                } else {
                                    Color.clear
                                        .frame(maxWidth: 16, minHeight: 14, maxHeight: 14)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                heatmapLegend(color: GuitarTheme.mint, label: "Xong")
                heatmapLegend(color: GuitarTheme.primary, label: "Hôm nay")
                heatmapLegend(color: GuitarTheme.warning.opacity(0.78), label: "Đã lỡ")
                heatmapLegend(color: GuitarTheme.teal.opacity(0.42), label: "Lịch")
                Spacer(minLength: 0)
            }
        } trailing: {
            Text("\(plan.completedDays.count)/\(scheduledSet.count) buổi")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(GuitarTheme.raised, in: Capsule())
        }
    }

    private func heatmapLegend(color: Color, label: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(color)
                .frame(width: 10, height: 10)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(GuitarTheme.muted)
        }
    }

    private func stagesSection(plan: ProgramPlan, curriculum: Curriculum, columnCount: Int, showRichStages: Bool) -> some View {
        let currentStage = plan.currentStageIndex(curriculum: curriculum)
        let currentStageObj = curriculum.stages.first(where: { $0.index == currentStage })
        let gridCols = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: max(1, columnCount))

        return VStack(alignment: .leading, spacing: 12) {
            Text("12 chặng")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)

            if showRichStages, let currentStageObj {
                stageTipBanner(stage: currentStageObj)
            }

            LazyVGrid(columns: gridCols, spacing: 12) {
                ForEach(curriculum.stages) { stage in
                    stageGridCard(stage: stage, plan: plan, curriculum: curriculum, currentStage: currentStage, isCompact: !useTwoColumns)
                }
            }
        }
    }

    @ViewBuilder
    private func stageGridCard(
        stage: ProgramStage,
        plan: ProgramPlan,
        curriculum: Curriculum,
        currentStage: Int,
        isCompact: Bool
    ) -> some View {
        let isSkipped = stage.index < plan.startStage
        let isDone = !isSkipped && stage.index < currentStage
        let isCurrent = !isSkipped && stage.index == currentStage
        let total = max(1, stage.items.count)
        let doneCount = (isDone || isSkipped)
            ? total
            : stage.items.filter { completed.contains($0) || plan.history[$0] != nil }.count
        let progress = Double(doneCount) / Double(total)
        let firstItem = stage.items.compactMap { curriculum.item($0) }.first
        let stageCover = firstItem.map { LessonArtwork.coverSpec(forItem: $0) }
            ?? .fretboardNotes(mode: "openStrings")

        VStack(alignment: .leading, spacing: 8) {
            LessonArtView(
                spec: stageCover,
                height: isCompact ? 68 : 92,
                cornerRadius: 12,
                tint: isCurrent ? GuitarTheme.primary : GuitarTheme.teal
            )

            HStack(spacing: 10) {
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(GuitarTheme.mint, in: Circle())
                } else if isCurrent {
                    Text("\(stage.index)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(GuitarTheme.primary, in: Circle())
                } else {
                    Text("\(stage.index)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                        .frame(width: 32, height: 32)
                        .background(GuitarTheme.raised, in: Circle())
                }

                Spacer(minLength: 0)

                if isSkipped {
                    Text("Đã vượt")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(GuitarTheme.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(GuitarTheme.raised, in: Capsule())
                } else {
                    Text("\(doneCount)/\(stage.items.count)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(isDone || isCurrent ? GuitarTheme.mint : GuitarTheme.muted)
                }
            }

            Text(stage.title)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(isSkipped ? GuitarTheme.muted : GuitarTheme.ink)
                .lineLimit(1)

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(GuitarTheme.raised)
                    Capsule()
                        .fill(isDone ? GuitarTheme.mint : (isCurrent ? GuitarTheme.primary : GuitarTheme.lip))
                        .frame(width: proxy.size.width * progress)
                }
            }
            .frame(height: 6)
        }
        .guitarCard(
            padding: 12,
            radius: 18,
            fill: isCurrent ? GuitarTheme.mintSoft.opacity(0.45) : GuitarTheme.surface,
            border: isCurrent ? GuitarTheme.primary : GuitarTheme.border,
            lip: isCurrent ? GuitarTheme.primaryDeep : GuitarTheme.lip
        )
    }

    private func stageTipBanner(stage: ProgramStage) -> some View {
        let skillNames = stage.skills.map(skillLabel).joined(separator: " · ")
        return HStack(spacing: 10) {
            Image(systemName: "lightbulb.fill")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(GuitarTheme.gold)
                .frame(width: 32, height: 32)
                .background(GuitarTheme.gold.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Mẹo chặng \(stage.index) · \(stage.title)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.ink)
                Text(stageSkillTip(for: stage.skills) + (skillNames.isEmpty ? "" : " (\(skillNames))"))
                    .font(.caption2)
                    .foregroundStyle(GuitarTheme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(GuitarTheme.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func richStageRow(stage: ProgramStage, plan: ProgramPlan, currentStage: Int) -> some View {
        let isSkipped = stage.index < plan.startStage
        let isDone = !isSkipped && stage.index < currentStage
        let isCurrent = !isSkipped && stage.index == currentStage
        let total = max(1, stage.items.count)
        let doneCount = isDone || isSkipped
            ? total
            : stage.items.filter { completed.contains($0) || plan.history[$0] != nil }.count
        let progress = Double(doneCount) / Double(total)

        HStack(spacing: 12) {
            stageRow(stage: stage, isSkipped: isSkipped, isDone: isDone, isCurrent: isCurrent)
            if !isSkipped {
                ZStack {
                    Circle()
                        .stroke(GuitarTheme.raised, lineWidth: 3.5)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(isDone ? GuitarTheme.mint : GuitarTheme.primary, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(doneCount)/\(stage.items.count)")
                        .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }
                .frame(width: 34, height: 34)
            }
        }
    }

    private func itemKindLabel(_ item: CurriculumItem) -> String {
        switch item {
        case .lesson: "Thực hành"
        case .drill: "Trắc nghiệm"
        case .theory: "Lý thuyết"
        }
    }

    private func estimatedMinutes(for item: CurriculumItem, plan: ProgramPlan, count: Int) -> Int {
        switch item {
        case .theory: 2
        case .drill: 4
        case .lesson: max(4, plan.minutes / max(1, count))
        }
    }

    private func stageSkillTip(for skills: [String]) -> String {
        if skills.contains("barreChords") {
            return "Giữ ngón trỏ sát phím sắt và xoay nhẹ cổ tay"
        }
        if skills.contains("fingerpicking") {
            return "Ngón p gảy dây bass, i-m-a giữ đều nhịp"
        }
        if skills.contains("strumming") || skills.contains("rhythm") {
            return "Thả lỏng cổ tay và đếm đều phách xuống lên"
        }
        if skills.contains("chordChanges") || skills.contains("openChords") {
            return "Nhìn trước hợp âm kế tiếp trước khi chuyển ngón"
        }
        if skills.contains("sheetReading") || skills.contains("tabReading") {
            return "Đọc chậm từng ô nhịp trước khi tăng tốc"
        }
        return "Tập chậm, giữ tiếng đàn tròn và đều nhịp"
    }

    private var skillsBars: some View {
        VStack(spacing: 10) {
            let keys = ["openStrings", "fretNotes", "tabReading", "sheetReading", "openChords", "strumming", "fingerpicking", "rhythm"]
            ForEach(keys, id: \.self) { key in
                let val = tracker.level(for: key)
                HStack {
                    Text(skillLabel(key))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.muted)
                        .frame(width: 94, alignment: .leading)
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(GuitarTheme.raised)
                            Capsule().fill(GuitarTheme.mint).frame(width: proxy.size.width * val)
                        }
                    }
                    .frame(height: 8)
                    Text("\(Int((val * 100).rounded()))%")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
    }

    private func weekStrip(plan: ProgramPlan) -> some View {
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: .now)
        let todayWeekday = calendar.component(.weekday, from: todayStart)
        let todayMonOffset = (todayWeekday + 5) % 7

        return HStack(spacing: 6) {
            ForEach(weekdayOrder, id: \.0) { weekday, label in
                let isScheduled = plan.weekdays.contains(weekday)
                let isToday = weekday == todayWeekday
                let targetMonOffset = (weekday + 5) % 7
                let deltaDays = targetMonOffset - todayMonOffset
                let cellDate = calendar.date(byAdding: .day, value: deltaDays, to: todayStart) ?? todayStart
                let isDone = plan.dayIndex(on: cellDate, calendar: calendar).map { plan.completedDays.contains($0) } ?? false

                ZStack {
                    Circle()
                        .fill(isDone ? GuitarTheme.mint : (isToday ? GuitarTheme.primary : GuitarTheme.raised))
                    if isScheduled && !isDone && !isToday {
                        Circle()
                            .stroke(GuitarTheme.mint.opacity(0.65), lineWidth: 2)
                    }
                    if isDone {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.onMint)
                    } else {
                        Text(label)
                            .font(.caption.weight(.bold))
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                            .foregroundStyle(isToday ? .white : (isScheduled ? GuitarTheme.ink : GuitarTheme.muted))
                    }
                }
                .frame(maxWidth: 38, maxHeight: 38)
                .aspectRatio(1, contentMode: .fit)
                if weekday != 1 { Spacer(minLength: 2) }
            }
        }
        .guitarCard()
    }

    private func todayHero(plan: ProgramPlan, curriculum: Curriculum) -> some View {
        let todayIdx = plan.dayIndex(on: .now)
        let todayAlreadyDone = todayIdx.map { plan.completedDays.contains($0) } ?? false
        let makeUpCandidate = plan.todaySession(on: .now, tracker: tracker, curriculum: curriculum, makeUp: true)
        let scheduledSession = plan.todaySession(on: .now, tracker: tracker, curriculum: curriculum, makeUp: makeUpToday)
        let activeSession: ProgramPlan.Session? = (!todayAlreadyDone || makeUpToday) ? scheduledSession : nil

        return VStack(alignment: .leading, spacing: 14) {
            if let session = activeSession {
                let items = session.items.compactMap { curriculum.item($0) }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(makeUpToday ? "Buổi tập thêm" : "Buổi hôm nay")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("\(items.count) mục · ~\(plan.minutes) phút")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                    Button {
                        onStartSession(session)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.primary, foreground: .white, size: 58))
                    .accessibilityLabel("Bắt đầu buổi học")
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items, id: \.id) { item in
                        HStack(spacing: 10) {
                            Image(systemName: icon(for: item))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(GuitarTheme.mint)
                                .frame(width: 28, height: 28)
                                .background(GuitarTheme.mintSoft, in: Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .lineLimit(1)
                                Text(itemKindLabel(item))
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(GuitarTheme.muted)
                            }

                            Spacer(minLength: 4)

                            Text("\(estimatedMinutes(for: item, plan: plan, count: max(1, items.count))) phút")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.lavender)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(GuitarTheme.raised, in: Capsule())
                        }
                        .padding(10)
                        .background(GuitarTheme.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            } else if todayIdx == nil || makeUpCandidate == nil {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Hoàn thành lộ trình! 🎉")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text(todayIdx == nil ? "Đã đi trọn lịch \(plan.length) ngày" : "Bạn đã hoàn thành toàn bộ bài trong lộ trình")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                    Button("Lộ trình mới") {
                        showSetup = true
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(GuitarTheme.primary, in: Capsule())
                    .contentShape(Capsule())
                }
            } else if todayAlreadyDone {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Đã xong buổi hôm nay ✓")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.mint)
                        Text("Tuyệt vời! Bạn có thể nghỉ hoặc tập thêm")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                    Button("Tập thêm") {
                        makeUpToday = true
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(GuitarTheme.primary, in: Capsule())
                    .contentShape(Capsule())
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Hôm nay nghỉ")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("Giữ sức cho buổi tiếp theo")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                    Button("Tập thêm") {
                        makeUpToday = true
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(GuitarTheme.primary, in: Capsule())
                    .contentShape(Capsule())
                }
            }
        }
        .guitarCard(padding: 20, radius: 24, fill: GuitarTheme.surface, border: GuitarTheme.border, lip: GuitarTheme.lip)
    }

    private func stageRow(stage: ProgramStage, isSkipped: Bool, isDone: Bool, isCurrent: Bool) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Rectangle()
                    .fill(GuitarTheme.raised)
                    .frame(width: 3)
                    .frame(maxHeight: .infinity)
                    .accessibilityHidden(true)

                Group {
                    if isDone {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.bold))
                            .foregroundStyle(GuitarTheme.onMint)
                            .frame(width: 44, height: 44)
                            .background(GuitarTheme.mint, in: Circle())
                    } else if isCurrent {
                        Text("\(stage.index)")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(GuitarTheme.primary, in: Circle())
                    } else {
                        Text("\(stage.index)")
                            .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                            .frame(width: 44, height: 44)
                            .background(GuitarTheme.raised, in: Circle())
                    }
                }
                .padding(.vertical, 6)
            }
            .frame(width: 44)

            Text(stage.title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(isSkipped ? GuitarTheme.muted : GuitarTheme.ink)

            Spacer()

            if isSkipped {
                Text("Đã vượt")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(GuitarTheme.raised, in: Capsule())
            }
        }
    }

    private func icon(for item: CurriculumItem) -> String {
        switch item {
        case .lesson: "play.fill"
        case .drill: "questionmark"
        case .theory: "book.fill"
        }
    }

    private func skillLabel(_ key: String) -> String {
        switch key {
        case "openStrings": "Dây buông"
        case "fretNotes": "Bấm nốt"
        case "tabReading": "Đọc Tab"
        case "sheetReading": "Đọc Sheet"
        case "openChords": "Hợp âm"
        case "chordChanges": "Đổi hợp âm"
        case "strumming": "Quạt dây"
        case "fingerpicking": "Fingerstyle"
        case "melody": "Giai điệu"
        case "rhythm": "Nhịp"
        case "barreChords": "Hợp âm chặn"
        default: key
        }
    }
}
