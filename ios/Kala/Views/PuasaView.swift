import SwiftUI

struct PuasaView: View {
    @Environment(AppModel.self) private var model
    @State private var picked: Date?
    @State private var schedule: DaySchedule?

    var body: some View {
        let date = picked ?? model.today, day = model.day(date)
        let done = Habits.puasa.filter { day.has($0.id) }.count
        let streak = model.streak { $0.has("puasa") }
        Page(title: "Tracker Puasa") {
            WeekStrip(picked: $picked)
            summary(date, Double(done) / Double(Habits.puasa.count))
            StreakCard(title: streak > 0 ? "\(streak) hari beruntun puasa!" : "Mulai streak puasamu!",
                       subtitle: streak > 0 ? "Jangan sampai bolong ya puasanya!" : "Tandai puasa untuk memulai")
            ListCard(title: "Puasa Tracker", done: done, total: Habits.puasa.count) {
                Button("Semua") { model.update(date) { d in Habits.puasa.forEach { d.sunnahCompleted[$0.id] = true } } }.buttonStyle(MintButton(small: true)).accessibilityLabel("Selesaikan semua")
            } rows: {
                ForEach(Habits.puasa) { h in CheckRow(title: h.label, done: day.has(h.id)) { model.toggle(h.id, on: date) } }
            }
            NavigationLink { ImsakiyahView() } label: { LinkCard(symbol: "calendar", title: "Jadwal Imsakiyah", subtitle: "Ramadan \(String(Hijri.ramadan(for: model.today).year))H" + (model.region.map { " · \($0.kabkota)" } ?? "")) }.buttonStyle(.plain)
        }
        .modifier(LoadSchedule(date: date, schedule: $schedule))
    }

    private func summary(_ date: Date, _ value: Double) -> some View {
        let ramadan = Hijri.ramadan(for: date), n = Hijri.ramadanDay(date), s = schedule ?? .estimate
        let wait = Day.cal.dateComponents([.day], from: Day.cal.startOfDay(for: date), to: Day.cal.startOfDay(for: ramadan.days[0])).day!
        return VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    Text(n.map { "Puasa Hari ke-\($0)" } ?? "Puasa Sunnah").font(.title3.bold()).foregroundStyle(K.text)
                    Text("Selalu semangat ya!").font(.caption).foregroundStyle(K.secondary)
                    Text(n.map { "\(ramadan.days.count - $0 + 1) hari menuju Lebaran" } ?? "\(wait) hari menuju Ramadan")
                        .font(.caption.bold()).foregroundStyle(K.greenText).padding(.horizontal, 10).padding(.vertical, 6).background(K.greenBg, in: .capsule)
                }
                Spacer()
                Ring(value: value, width: 8).frame(width: 86, height: 86).overlay { Text("\(Int(value * 100))%").font(.headline).foregroundStyle(K.text) }
            }
            HStack(spacing: 12) { time(s.imsak, "Imsak"); time(s.maghrib, "Buka Puasa") }
            if schedule == nil { Text("Jam masih perkiraan karena lokasi belum diatur.").font(.caption).foregroundStyle(K.secondary) }
        }.card()
    }
    private func time(_ t: String, _ label: String) -> some View {
        VStack(spacing: 2) { Text(t).font(.title2.bold().monospacedDigit()).foregroundStyle(K.text); Text(label).font(.caption).foregroundStyle(K.secondary) }
            .frame(maxWidth: .infinity).padding(.vertical, 12).background(K.alt, in: .rect(cornerRadius: 16)).accessibilityElement(children: .combine)
    }
}

struct ImsakiyahView: View {
    @Environment(AppModel.self) private var model
    @State private var rows: [(day: Date, schedule: DaySchedule)] = []
    @State private var loading = true

    var body: some View {
        let ramadan = Hijri.ramadan(for: model.today)
        Page(title: "Imsakiyah \(String(ramadan.year))H") {
            NavigationLink { LocationView() } label: { LinkCard(symbol: "mappin", title: model.region?.kabkota ?? "Pilih kota", subtitle: model.region?.provinsi ?? "Untuk melihat jadwal imsakiyah") }.buttonStyle(.plain)
            if model.region != nil {
                if loading { ProgressView().padding(40) }
                else if rows.isEmpty { ContentUnavailableView("Jadwal belum bisa dimuat", systemImage: "wifi.slash", description: Text("Cek koneksi internetmu, lalu buka lagi halaman ini.")) }
                else { table; Text("Awal Ramadan mengikuti kalender Umm al-Qura dan bisa berbeda sehari dari hasil sidang isbat.").font(.caption).foregroundStyle(K.secondary) }
            }
        }
        .task(id: model.region) {
            loading = true
            var found: [(Date, DaySchedule)] = []
            if let region = model.region {
                for day in ramadan.days { if let s = try? await PrayerAPI.month(region, containing: day).first(where: { $0.tanggal == Day.cal.component(.day, from: day) }) { found.append((day, s)) } else { break } }
            }
            rows = found
            loading = false
        }
    }

    private var table: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 0) {
            line("Hari", "Imsak", "Subuh", "Maghrib").font(.caption.bold()).foregroundStyle(K.secondary)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                Divider()
                line("\(i + 1) · \(Day.text(r.day, "dMMM"))", r.schedule.imsak, r.schedule.subuh, r.schedule.maghrib)
                    .font(.subheadline.monospacedDigit()).fontWeight(Day.key(r.day) == Day.key(model.today) ? .bold : .regular)
                    .foregroundStyle(Day.key(r.day) == Day.key(model.today) ? K.accent : K.text)
            }
        }.card()
    }
    private func line(_ a: String, _ b: String, _ c: String, _ d: String) -> some View {
        GridRow { Text(a).frame(maxWidth: .infinity, alignment: .leading); Text(b); Text(c); Text(d) }.padding(.vertical, 10)
    }
}
