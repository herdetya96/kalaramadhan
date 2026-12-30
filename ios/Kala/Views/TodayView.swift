import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    let openPuasa: () -> Void
    @State private var picked: Date?
    @State private var schedule: DaySchedule?

    var body: some View {
        let date = picked ?? model.today
        Page(title: "Kala") {
            HeroCard(date: date, isToday: picked == nil, schedule: schedule)
            Button(action: openPuasa) { fastingCard(date) }.buttonStyle(.plain)
            WeekStrip(picked: $picked)
            PrayerList(date: date, schedule: schedule)
            SunnahList(date: date)
            triviaCard(Library.shared.trivia(for: date), date)
        }
        .modifier(LoadSchedule(date: date, schedule: $schedule))
    }

    private func fastingCard(_ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Check-in puasa harian").font(.headline).foregroundStyle(K.text)
                    Text("Tandai sahur, puasa, sedekah, dan tarawihmu").font(.caption).foregroundStyle(K.secondary)
                }
                Spacer()
                IconDot(symbol: "chevron.right")
            }
            HStack(spacing: 6) {
                let s = schedule ?? .estimate
                let minutes = s.prayers[5].minutes - s.prayers[1].minutes
                tag("Durasi puasa", "\(minutes / 60)j \(minutes % 60)m")
                tag("Streak", "\(model.streak { $0.has("puasa") }) hari")
            }
        }.card()
    }

    private func tag(_ label: String, _ value: String) -> some View {
        (Text(label + " ").foregroundStyle(K.secondary) + Text(value).bold().foregroundStyle(K.accent))
            .font(.caption).padding(.horizontal, 12).padding(.vertical, 6).overlay { Capsule().strokeBorder(K.border) }
    }

    private func triviaCard(_ trivia: Trivia, _ date: Date) -> some View {
        let names = ["sejarah": "Sejarah Islam", "kisah": "Kisah Nabi", "fakta": "Fakta Menarik"]
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(trivia.emoji).font(.title3)
                Text(names[trivia.category] ?? "Hikmah").font(.caption2.bold()).textCase(.uppercase).foregroundStyle(K.greenText)
                    .padding(.horizontal, 8).padding(.vertical, 4).background(K.greenBg, in: .capsule)
            }
            Text(trivia.text).font(.subheadline).foregroundStyle(K.text).lineSpacing(4)
            if let day = Hijri.ramadanDay(date) { Text("Trivia Ramadan hari ke-\(day)").font(.caption2).foregroundStyle(K.done) }
        }.card(20)
    }
}

/// Loads the real schedule for a date again whenever the date or place changes.
struct LoadSchedule: ViewModifier {
    @Environment(AppModel.self) private var model
    let date: Date
    @Binding var schedule: DaySchedule?
    private struct Key: Equatable { let day: String; let region: Region?; let coords: Coords? }
    func body(content: Content) -> some View {
        content.task(id: Key(day: Day.key(date), region: model.region, coords: model.coords)) {
            let new = await model.schedule(for: date)
            if !Task.isCancelled { schedule = new }
        }
    }
}

private struct HeroCard: View {
    @Environment(AppModel.self) private var model
    let date: Date
    let isToday: Bool
    let schedule: DaySchedule?

    var body: some View {
        let prayers = (schedule ?? .estimate).prayers
        let ramadan = Hijri.ramadanDay(date)
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text(ramadan != nil ? "Gimana puasamu hari ini?" : "Gimana ibadahmu hari ini?").font(.headline).foregroundStyle(K.text)
                Text(Day.text(date, "EEEEdMMMMyyyy") + (model.placeName.isEmpty ? "" : " · \(model.placeName)"))
                    .font(.subheadline).foregroundStyle(K.text.opacity(0.7)).multilineTextAlignment(.center)
            }
            Text(Hijri.text(date)).font(.subheadline).foregroundStyle(K.accent).padding(.horizontal, 14).padding(.vertical, 6).background(K.surface, in: .capsule)
            if isToday {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if let next = NextPrayer.find(at: context.date, in: prayers) { countdown(next) }
                }
            }
            if schedule == nil { locationNotice }
            if ramadan != nil {
                HStack(spacing: 8) {
                    ForEach(prayers.filter { ["Imsak", "Subuh", "Maghrib", "Isya"].contains($0.name) }) { p in
                        VStack(spacing: 2) {
                            Text(p.name).font(.caption).foregroundStyle(K.secondary)
                            Text(p.time).font(.subheadline.bold().monospacedDigit()).foregroundStyle(K.text)
                        }.frame(maxWidth: .infinity).padding(.vertical, 8).background(K.surface, in: .rect(cornerRadius: 12))
                    }
                }
            }
        }
        .padding(20).frame(maxWidth: .infinity).background(K.hero, in: .rect(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(K.border) }
    }

    private func countdown(_ next: NextPrayer) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                unit(next.seconds / 3600, "jam"); colon
                unit(next.seconds % 3600 / 60, "menit"); colon
                unit(next.seconds % 60, "detik")
            }
            Label("Menuju \(next.name) | Pukul \(next.time)", systemImage: "clock").font(.subheadline.weight(.medium)).foregroundStyle(K.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(next.seconds / 3600) jam \(next.seconds % 3600 / 60) menit menuju \(next.name), pukul \(next.time)")
    }
    private func unit(_ n: Int, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(String(format: "%02d", n)).font(.system(size: 44, weight: .bold)).monospacedDigit().contentTransition(.numericText(countsDown: true))
                .foregroundStyle(LinearGradient(colors: [Color(0x000000, 0x90F7BE), Color(0x246D45, 0x4ADE80)], startPoint: .top, endPoint: .bottom))
            Text(label).font(.caption).foregroundStyle(K.text.opacity(0.7))
        }
    }
    private var colon: some View { Text(":").font(.title.bold()).foregroundStyle(K.text.opacity(0.5)).padding(.bottom, 18) }

    private var locationNotice: some View {
        VStack(spacing: 8) {
            Text("Jam di atas masih perkiraan. Atur lokasi untuk jadwal kotamu.").font(.caption).foregroundStyle(K.text).multilineTextAlignment(.center)
            NavigationLink("Atur lokasi") { LocationView() }.buttonStyle(MintButton(small: true))
        }.padding(12).frame(maxWidth: .infinity).background(K.surface.opacity(0.8), in: .rect(cornerRadius: 16))
    }
}

struct PrayerList: View {
    @Environment(AppModel.self) private var model
    let date: Date
    let schedule: DaySchedule?
    var showCompleteAll = false
    var body: some View {
        let day = model.day(date), prayers = (schedule ?? .estimate).prayers
        ListCard(title: "Sholat Wajib", done: day.prayersDone, total: 5) {
            if showCompleteAll { Button("Semua") { model.update(date) { $0.prayerCompleted = .init(repeating: true, count: 5) } }.buttonStyle(MintButton(small: true)).accessibilityLabel("Selesaikan semua sholat") }
        } rows: {
            ForEach(Array(Habits.prayers.enumerated()), id: \.element) { i, name in
                CheckRow(title: name, trailing: prayers.first { $0.name == name }?.time ?? "", done: day.prayerCompleted[i]) { model.update(date) { $0.prayerCompleted[i].toggle() } }
            }
        }
    }
}

struct SunnahList: View {
    @Environment(AppModel.self) private var model
    let date: Date
    var body: some View {
        let day = model.day(date)
        ListCard(title: "Ibadah Sunnah", done: Habits.sunnah.filter { day.has($0.id) }.count, total: Habits.sunnah.count) {} rows: {
            ForEach(Habits.sunnah) { h in CheckRow(title: h.label, trailing: h.emoji, done: day.has(h.id)) { model.toggle(h.id, on: date) } }
        }
    }
}
