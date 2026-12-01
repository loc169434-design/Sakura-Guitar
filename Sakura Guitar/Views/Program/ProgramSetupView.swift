import SwiftUI

struct ProgramSetupView: View {
    let level: Int
    let curriculum: Curriculum
    let existingPlan: ProgramPlan?
    let onSave: (ProgramPlan) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var length: Int
    @State private var weekdays: Set<Int>
    @State private var minutes: Int
    @State private var reminderEnabled: Bool
    @State private var reminderTime: Date

    private let weekdayOrder: [(Int, String)] = [
        (2, "T2"), (3, "T3"), (4, "T4"), (5, "T5"), (6, "T6"), (7, "T7"), (1, "CN")
    ]

    init(level: Int, curriculum: Curriculum, existingPlan: ProgramPlan?, onSave: @escaping (ProgramPlan) -> Void) {
        self.level = level
        self.curriculum = curriculum
        self.existingPlan = existingPlan
        self.onSave = onSave

        let initialLength = existingPlan?.length ?? (level == 0 ? 90 : 60)
        _length = State(initialValue: initialLength)
        _weekdays = State(initialValue: existingPlan?.weekdays ?? (initialLength == 60 ? [2, 3, 4, 5, 6] : [2, 4, 6]))
        _minutes = State(initialValue: existingPlan?.minutes ?? 20)

        let mins = existingPlan?.reminderMinutes
        _reminderEnabled = State(initialValue: mins != nil)
        let defaultHour = (mins ?? 20 * 60) / 60
        let defaultMinute = (mins ?? 20 * 60) % 60
        let date = Calendar.current.date(bySettingHour: defaultHour, minute: defaultMinute, second: 0, of: .now) ?? .now
        _reminderTime = State(initialValue: date)
    }

    private var previewPlan: ProgramPlan {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        let remMins = reminderEnabled ? ((comps.hour ?? 20) * 60 + (comps.minute ?? 0)) : nil
        var plan = existingPlan ?? ProgramPlan(
            length: length,
            level: level,
            weekdays: weekdays,
            minutes: minutes,
            reminderMinutes: remMins
        )
        plan.length = length
        plan.weekdays = weekdays
        plan.minutes = minutes
        plan.reminderMinutes = remMins
        return plan
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                progressDots

                switch step {
                case 0: durationLengthStep
                case 1: weekdaysStep
                case 2: dailyMinutesStep
                case 3: reminderStep
                default: summaryStep
                }

                Spacer()

                HStack(spacing: 12) {
                    if step > 0 {
                        Button("Quay lại") {
                            withAnimation { step -= 1 }
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false))
                    }

                    if step < 4 {
                        Button("Tiếp") {
                            withAnimation { step += 1 }
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true))
                        .disabled(step == 1 && weekdays.count < 3)
                    } else {
                        Button(existingPlan == nil ? "Tạo lộ trình" : "Lưu lịch") {
                            let saved = previewPlan
                            ProgramReminders.sync(plan: saved)
                            onSave(saved)
                            dismiss()
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true))
                    }
                }
            }
            .padding(20)
            .foregroundStyle(GuitarTheme.ink)
            .background(GuitarTheme.background.ignoresSafeArea())
            .navigationTitle("Lập lịch học")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(GuitarTheme.background, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { dismiss() }
                        .foregroundStyle(GuitarTheme.muted)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<5, id: \.self) { idx in
                Capsule()
                    .fill(idx <= step ? GuitarTheme.mint : GuitarTheme.raised)
                    .frame(height: 6)
            }
        }
    }

    private var durationLengthStep: some View {
        let recommended = level == 0 ? 90 : 60
        return VStack(alignment: .leading, spacing: 14) {
            Text("Chọn thời lượng")
                .font(.system(.title2, design: .rounded, weight: .bold))

            ForEach([(60, "60 ngày · Tăng tốc"), (90, "90 ngày · Vững chắc")], id: \.0) { days, label in
                let selected = length == days
                Button {
                    length = days
                    if existingPlan == nil {
                        weekdays = days == 60 ? [2, 3, 4, 5, 6] : [2, 4, 6]
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(label)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)
                            if days == recommended {
                                Text("Gợi ý")
                                    .font(.system(.caption2, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.onMint)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 3)
                                    .background(GuitarTheme.mint, in: Capsule())
                            }
                        }
                        Spacer()
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title2)
                            .foregroundStyle(selected ? GuitarTheme.mint : GuitarTheme.muted)
                    }
                    .padding(18)
                    .background(selected ? GuitarTheme.primary.opacity(0.28) : GuitarTheme.surface,
                                in: RoundedRectangle(cornerRadius: 22))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22)
                            .stroke(selected ? GuitarTheme.mint : .white.opacity(0.08), lineWidth: selected ? 2 : 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var weekdaysStep: some View {
        let recText = length == 60 ? "Gợi ý 5 buổi/tuần" : "Gợi ý 3–4 buổi/tuần"
        return VStack(alignment: .leading, spacing: 16) {
            Text("Ngày tập trong tuần")
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text("\(recText) · Tối thiểu 3 ngày")
                .font(.subheadline)
                .foregroundStyle(GuitarTheme.muted)

            HStack(spacing: 8) {
                ForEach(weekdayOrder, id: \.0) { day, label in
                    let on = weekdays.contains(day)
                    Button {
                        if on {
                            if weekdays.count > 1 { weekdays.remove(day) }
                        } else {
                            weekdays.insert(day)
                        }
                    } label: {
                        Text(label)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(on ? GuitarTheme.onMint : .white)
                            .background(on ? GuitarTheme.mint : GuitarTheme.raised, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .guitarCard()
        }
    }

    private var dailyMinutesStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Mỗi buổi bao lâu?")
                .font(.system(.title2, design: .rounded, weight: .bold))

            HStack(spacing: 10) {
                ForEach([10, 20, 30], id: \.self) { mins in
                    let selected = minutes == mins
                    Button {
                        minutes = mins
                    } label: {
                        VStack(spacing: 4) {
                            Text("\(mins)")
                                .font(.system(.title, design: .rounded, weight: .bold).monospacedDigit())
                            Text("phút")
                                .font(.caption.weight(.bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 90)
                        .foregroundStyle(selected ? GuitarTheme.onMint : .white)
                        .background(selected ? GuitarTheme.mint : GuitarTheme.surface,
                                    in: RoundedRectangle(cornerRadius: 22))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22)
                                .stroke(.white.opacity(selected ? 0 : 0.08), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var reminderStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Nhắc giờ tập")
                .font(.system(.title2, design: .rounded, weight: .bold))

            VStack(spacing: 12) {
                Toggle("Bật nhắc lịch", isOn: $reminderEnabled)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .tint(GuitarTheme.mint)

                if reminderEnabled {
                    DatePicker("Giờ tập", selection: $reminderTime, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                }
            }
            .guitarCard()
        }
    }

    private var summaryStep: some View {
        let plan = previewPlan
        let sessionsCount = plan.scheduledDays().count
        let end = plan.endDate()?.formatted(date: .abbreviated, time: .omitted) ?? ""
        let shortfall = plan.shortfall(curriculum: curriculum)

        return VStack(alignment: .leading, spacing: 14) {
            Text("Tóm tắt lộ trình")
                .font(.system(.title2, design: .rounded, weight: .bold))

            VStack(alignment: .leading, spacing: 12) {
                summaryRow("Thời lượng", "\(plan.length) ngày")
                summaryRow("Số buổi dự kiến", "\(sessionsCount) buổi")
                summaryRow("Mỗi buổi", "\(plan.minutes) phút")
                summaryRow("Kết thúc", end)
            }
            .guitarCard()

            if shortfall > 0 {
                Label("Thiếu \(shortfall) bài so với lịch; có thể tăng ngày hoặc phút.", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GuitarTheme.gold)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(GuitarTheme.gold.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(GuitarTheme.muted)
            Spacer()
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
        }
    }
}
