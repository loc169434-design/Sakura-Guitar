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
    @State private var showSetup = false
    @State private var showCheckin = false
    @State private var showDeleteConfirm = false
    @State private var makeUpToday = false
    @State private var skillsExpanded = false
    @State private var containerWidth: CGFloat = 0

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var useTwoColumns: Bool {
        isWide && (containerWidth == 0 || containerWidth >= 560)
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
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: ProgramWidthKey.self, value: proxy.size.width)
                }
            )
            .onPreferenceChange(ProgramWidthKey.self) { width in
                if width > 0 { containerWidth = width }
            }
            .guitarWidePage(isRegular: isWide)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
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
            Text("Lộ trình")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 14) {
                Text("60 – 90 ngày")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.18), in: Capsule())

                Text("Kiểm tra trình độ")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Button {
                    onOpenPlacement()
                } label: {
                    Label("Bắt đầu", systemImage: "play.fill")
                }
                .buttonStyle(GuitarButtonStyle(primary: false))
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GuitarTheme.heroGradient, in: RoundedRectangle(cornerRadius: 28))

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
            Text("Lộ trình")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Spacer()

            Text("Ngày \(dayNum)/\(plan.length)")
                .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(GuitarTheme.surface, in: Capsule())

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

        if useTwoColumns {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    weekStrip(plan: plan)
                    behindChip(plan: plan)
                    checkinCard(plan: plan)
                    todayHero(plan: plan, curriculum: curriculum)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Kỹ năng")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    skillsBars
                }
                .guitarCard()
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }

            stagesSection(plan: plan, curriculum: curriculum, twoColumns: true)
        } else {
            weekStrip(plan: plan)
            behindChip(plan: plan)
            checkinCard(plan: plan)
            todayHero(plan: plan, curriculum: curriculum)
            stagesSection(plan: plan, curriculum: curriculum, twoColumns: false)

            // Skill bars (collapsed by default)
            DisclosureGroup("Kỹ năng", isExpanded: $skillsExpanded) {
                skillsBars
                    .padding(.top, 8)
            }
            .font(.system(.headline, design: .rounded, weight: .bold))
            .guitarCard()
        }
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

    private func stagesSection(plan: ProgramPlan, curriculum: Curriculum, twoColumns: Bool) -> some View {
        let currentStage = plan.currentStageIndex(curriculum: curriculum)
        return VStack(alignment: .leading, spacing: 10) {
            Text("12 chặng")
                .font(.system(.title2, design: .rounded, weight: .bold))

            if twoColumns {
                let half = (curriculum.stages.count + 1) / 2
                let leftStages = Array(curriculum.stages.prefix(half))
                let rightStages = Array(curriculum.stages.dropFirst(half))
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 0) {
                        ForEach(leftStages) { stage in
                            let isSkipped = stage.index < plan.startStage
                            let isDone = !isSkipped && stage.index < currentStage
                            let isCurrent = !isSkipped && stage.index == currentStage
                            stageRow(stage: stage, isSkipped: isSkipped, isDone: isDone, isCurrent: isCurrent)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 0) {
                        ForEach(rightStages) { stage in
                            let isSkipped = stage.index < plan.startStage
                            let isDone = !isSkipped && stage.index < currentStage
                            let isCurrent = !isSkipped && stage.index == currentStage
                            stageRow(stage: stage, isSkipped: isSkipped, isDone: isDone, isCurrent: isCurrent)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .guitarCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(curriculum.stages) { stage in
                        let isSkipped = stage.index < plan.startStage
                        let isDone = !isSkipped && stage.index < currentStage
                        let isCurrent = !isSkipped && stage.index == currentStage
                        stageRow(stage: stage, isSkipped: isSkipped, isDone: isDone, isCurrent: isCurrent)
                    }
                }
            }
        }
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
        let todayWeekday = calendar.component(.weekday, from: .now)
        let todayDone = plan.dayIndex(on: .now).map { plan.completedDays.contains($0) } ?? false

        return HStack(spacing: 6) {
            ForEach(weekdayOrder, id: \.0) { weekday, label in
                let isScheduled = plan.weekdays.contains(weekday)
                let isToday = weekday == todayWeekday
                let isDone = isToday && todayDone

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
                            .foregroundStyle(isToday ? .white : (isScheduled ? .white : GuitarTheme.muted))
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
        let session = plan.todaySession(on: .now, tracker: tracker, curriculum: curriculum, makeUp: makeUpToday)

        return VStack(alignment: .leading, spacing: 14) {
            if let session {
                HStack {
                    Text("Buổi hôm nay")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        onStartSession(session)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .buttonStyle(CircleIconButtonStyle(fill: .white, foreground: GuitarTheme.primaryDeep, size: 58))
                    .accessibilityLabel("Bắt đầu buổi học")
                }

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(session.items, id: \.self) { id in
                        if let item = curriculum.item(id) {
                            HStack(spacing: 10) {
                                Image(systemName: icon(for: item))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(GuitarTheme.mint)
                                    .frame(width: 24, height: 24)
                                    .background(.white.opacity(0.14), in: Circle())
                                Text(item.title)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Hôm nay nghỉ")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                        Text("Giữ sức cho buổi tiếp theo")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                    Button("Tập thêm") {
                        makeUpToday = true
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.primaryDeep)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(.white, in: Capsule())
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GuitarTheme.heroGradient, in: RoundedRectangle(cornerRadius: 28))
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
                .foregroundStyle(isSkipped ? GuitarTheme.muted : .white)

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

private struct ProgramWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}
