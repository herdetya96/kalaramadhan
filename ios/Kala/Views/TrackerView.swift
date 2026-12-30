import SwiftUI

struct TrackerView: View {
    @Environment(AppModel.self) private var model
    @State private var picked: Date?
    @State private var schedule: DaySchedule?

    var body: some View {
        let date = picked ?? model.today
        let done = model.day(date).prayersDone
        let streak = model.streak { $0.prayersDone == 5 }
        Page(title: "Tracker Sholat") {
            WeekStrip(picked: $picked)
            ZStack {
                Ring(value: Double(done) / 5)
                VStack(spacing: 6) {
                    Text("Sholat Wajib").font(.subheadline.weight(.semibold))
                    Text("\(done * 20)%").font(.system(size: 48, weight: .semibold)).contentTransition(.numericText())
                    Text("\(done) dari 5 selesai").font(.caption).foregroundStyle(K.secondary)
                }.foregroundStyle(K.text)
            }.frame(width: 260, height: 260).accessibilityElement(children: .combine)
            StreakCard(title: streak > 0 ? "\(streak) hari beruntun sholat 5 waktu!" : "Mulai streak sholat 5 waktumu!",
                       subtitle: streak > 0 ? "Jangan sampai bolong ya sholatnya!" : "Selesaikan 5 sholat hari ini")
            PrayerList(date: date, schedule: schedule, showCompleteAll: true)
            SunnahList(date: date)
            NavigationLink { ProgressPage() } label: { LinkCard(symbol: "chart.bar.fill", title: "Progress Bulanan", subtitle: "Lihat konsistensi ibadahmu") }.buttonStyle(.plain)
        }
        .modifier(LoadSchedule(date: date, schedule: $schedule))
    }
}

struct ProgressPage: View {
    @Environment(AppModel.self) private var model
    @State private var month = Date.now
    @State private var selected: Date?

    private var days: [Date] {
        let start = Day.cal.dateInterval(of: .month, for: month)!.start
        return Day.cal.range(of: .day, in: .month, for: month)!.map { Day.add($0 - 1, to: start) }
    }
    /// Only the listed sunnah habits; Puasa keeps its own ids in the same record.
    private func sunnah(_ d: DayData) -> Int { Habits.sunnah.filter { d.has($0.id) }.count }

    var body: some View {
        let days = days, today = Day.key(model.today)
        let past = days.filter { Day.key($0) <= today }.map(model.day)
        Page(title: "Progress Bulanan") {
            VStack(spacing: 16) {
                HStack {
                    step("chevron.left", "Bulan sebelumnya", -1)
                    Spacer()
                    Text(Day.text(month, "MMMMyyyy")).font(.headline).foregroundStyle(K.text)
                    Spacer()
                    step("chevron.right", "Bulan berikutnya", 1)
                }
                HStack(spacing: 8) {
                    stat(past.filter { $0.prayersDone == 5 }.count, "Hari Sempurna")
                    stat(past.map(\.prayersDone).reduce(0, +), "Sholat Wajib")
                    stat(past.map(sunnah).reduce(0, +), "Ibadah Sunnah")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(Day.week(of: model.today), id: \.self) { Text(Day.text($0, "EEE")).font(.caption2).foregroundStyle(K.secondary) }
                    ForEach(0..<(Day.cal.component(.weekday, from: days[0]) - 1), id: \.self) { _ in Color.clear }
                    ForEach(days, id: \.self) { cell($0, today) }
                }
                HStack(spacing: 14) { legend(K.alt, "Belum"); legend(Color(hex: 0xFFE2D2), "<50%"); legend(Color(hex: 0xCAFF7B), "50%+"); legend(Color(hex: 0x7DF8AD), "90%+") }
            }.card()
            if let selected { DayDetail(date: selected) }
        }
    }

    private func cell(_ date: Date, _ today: String) -> some View {
        let key = Day.key(date), d = model.day(date), done = d.prayersDone + sunnah(d), future = key > today
        let color = done == 0 ? K.alt : Color(hex: done >= 9 ? 0x7DF8AD : done >= 5 ? 0xCAFF7B : 0xFFE2D2)
        return Button { selected = date } label: {
            Text("\(Day.cal.component(.day, from: date))").font(.caption.weight(.semibold)).foregroundStyle(future ? K.done : done == 0 ? K.text : K.onMint)
                .frame(maxWidth: .infinity, minHeight: 38).background(future ? .clear : color, in: .rect(cornerRadius: 10))
                .overlay { if key == today { RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: 0x3AE886), lineWidth: 2) } }
        }.buttonStyle(.plain).disabled(future).accessibilityLabel("\(Day.text(date, "dMMMM")), \(done) dari 9 ibadah")
    }
    private func stat(_ n: Int, _ label: String) -> some View {
        VStack(spacing: 2) { Text("\(n)").font(.title3.bold()).foregroundStyle(K.text); Text(label).font(.caption2).foregroundStyle(K.secondary) }
            .frame(maxWidth: .infinity).padding(.vertical, 10).background(K.alt, in: .rect(cornerRadius: 14)).accessibilityElement(children: .combine)
    }
    private func legend(_ c: Color, _ label: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 12, height: 12); Text(label).font(.caption2).foregroundStyle(K.secondary) }
    }
    private func step(_ symbol: String, _ label: String, _ n: Int) -> some View {
        Button { month = Day.add(n, to: month, .month); selected = nil } label: { Image(systemName: symbol).foregroundStyle(K.secondary).frame(width: 44, height: 44) }.accessibilityLabel(label)
    }
}

private struct DayDetail: View {
    @Environment(AppModel.self) private var model
    let date: Date
    var body: some View {
        let d = model.day(date)
        VStack(alignment: .leading, spacing: 10) {
            Text(Day.text(date, "EEEEdMMMMyyyy")).font(.headline).foregroundStyle(K.text)
            ForEach(Array(Habits.prayers.enumerated()), id: \.element) { i, name in row(name, d.prayerCompleted[i]) }
            Divider()
            ForEach(Habits.sunnah) { row($0.label, d.has($0.id)) }
        }.card()
    }
    private func row(_ name: String, _ done: Bool) -> some View {
        Label { Text(name).foregroundStyle(done ? K.text : K.secondary) } icon: { Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? K.accent : K.done) }
            .font(.subheadline).accessibilityValue(done ? "Selesai" : "Belum")
    }
}
