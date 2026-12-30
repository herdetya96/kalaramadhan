import SwiftUI

struct ReaderTarget: Hashable { enum Source: Hashable { case surah(Int), juz(Int) }; var source: Source; var ayah: String?; var khatam: String? }
enum QuranRoute: Hashable { case read(ReaderTarget), checkpoints, khatams, khatam(String) }

struct QuranView: View {
    @Environment(AppModel.self) private var model
    @State private var surahs: [Surah] = []
    @State private var failed = false
    @State private var choosing = false

    var body: some View {
        let p = model.progress, active = model.khatams.filter { !$0.completed }
        Page(title: "Al-Quran") {
            let last = LinkCard(symbol: "book.fill", title: "Lanjut Membaca", subtitle: "\(name(p.lastSurah)), Ayat \(p.lastAyah)")
            if active.isEmpty { NavigationLink(value: QuranRoute.read(.init(source: .surah(p.lastSurah), ayah: "\(p.lastSurah):\(p.lastAyah)"))) { last }.buttonStyle(.plain) }
            else {
                Menu {
                    NavigationLink("Bacaan biasa: \(name(p.lastSurah)), Ayat \(p.lastAyah)", value: QuranRoute.read(.init(source: .surah(p.lastSurah), ayah: "\(p.lastSurah):\(p.lastAyah)")))
                    ForEach(active) { k in NavigationLink("Khatam \(k.durationDays) hari: \(k.checkpointSurahName.map { "\($0), Ayat \(k.checkpointAyah ?? 1)" } ?? "mulai dari Al-Fatihah")", value: QuranRoute.read(k.resume)) }
                } label: { last }.buttonStyle(.plain)
            }
            HStack(spacing: 12) {
                NavigationLink(value: QuranRoute.checkpoints) { LinkCard(symbol: "flag.fill", title: "Checkpoint", subtitle: model.bookmarks.isEmpty ? "Belum ada" : "\(model.bookmarks.count) surah", chevron: false) }
                NavigationLink(value: QuranRoute.khatams) { LinkCard(symbol: "trophy.fill", title: "Khatam", subtitle: active.isEmpty ? "Buat target" : "\(active.count) target aktif", chevron: false) }
            }.buttonStyle(.plain)
            QuranIndex(surahs: surahs, failed: failed, khatam: nil)
        }
        .task { await load() }
        .navigationDestination(for: QuranRoute.self) { route in
            switch route {
            case .read(let t): ReaderView(target: t)
            case .checkpoints: CheckpointsView()
            case .khatams: KhatamsView()
            case .khatam(let id): KhatamDetail(id: id, surahs: surahs)
            }
        }
    }
    private func name(_ n: Int) -> String { surahs.first { $0.nomor == n }?.namaLatin ?? "Surah \(n)" }
    private func load() async { do { surahs = try await QuranAPI.surahs(); failed = false } catch { failed = surahs.isEmpty } }
}

extension Khatam {
    var resume: ReaderTarget { .init(source: .surah(checkpointSurah ?? 1), ayah: checkpointSurah.map { "\($0):\(checkpointAyah ?? 1)" }, khatam: id) }
}

/// Searchable surah list and juz list, shared by the Quran home and a khatam target.
struct QuranIndex: View {
    let surahs: [Surah]
    let failed: Bool
    let khatam: Khatam?
    @State private var mode = "surah"
    @State private var query = ""

    var body: some View {
        HStack { Chips(options: [("surah", "Surah"), ("juz", "Juz")], selection: $mode); Spacer() }
        if mode == "surah" {
            SearchField(prompt: "Cari surah", text: $query)
            if failed { ContentUnavailableView("Daftar surah belum bisa dimuat", systemImage: "wifi.slash", description: Text("Cek koneksi internetmu, lalu buka lagi halaman ini.")) }
            else if surahs.isEmpty { ProgressView().padding(40) }
            ForEach(surahs.filter { query.isEmpty || $0.namaLatin.localizedCaseInsensitiveContains(query) || $0.meaning.localizedCaseInsensitiveContains(query) || "\($0.nomor)" == query }) { s in
                NavigationLink(value: QuranRoute.read(.init(source: .surah(s.nomor), khatam: khatam?.id))) {
                    row(s.nomor, s.namaLatin, "\(s.meaning) · \(s.jumlahAyat) ayat", arabic: s.nama, marked: khatam?.checkpointSurah == s.nomor)
                }.buttonStyle(.plain)
            }
        } else {
            ForEach(Library.shared.juz) { j in
                NavigationLink(value: QuranRoute.read(.init(source: .juz(j.number), khatam: khatam?.id))) {
                    row(j.number, "Juz \(j.number)", "\(name(j.startSurah)) \(j.startAyah) – \(name(j.endSurah)) \(j.endAyah)", arabic: "", marked: false)
                }.buttonStyle(.plain)
            }
        }
    }
    private func name(_ n: Int) -> String { surahs.first { $0.nomor == n }?.namaLatin ?? "Surah \(n)" }
    private func row(_ n: Int, _ title: String, _ subtitle: String, arabic: String, marked: Bool) -> some View {
        HStack(spacing: 14) {
            Text("\(n)").font(.footnote.bold()).foregroundStyle(K.greenText).frame(width: 38, height: 38).background(K.greenBg, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) { Text(title).font(.body.weight(.semibold)).foregroundStyle(K.text); if marked { Image(systemName: "mappin").font(.caption).foregroundStyle(K.accent).accessibilityLabel("Checkpoint khatam") } }
                Text(subtitle).font(.caption).foregroundStyle(K.secondary)
            }
            Spacer()
            Text(arabic).font(K.arabic(20)).foregroundStyle(K.text)
        }.card(12, radius: 16).contentShape(.rect)
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(K.done)
            TextField(prompt, text: $text).autocorrectionDisabled()
            if !text.isEmpty { Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(K.done) }.accessibilityLabel("Hapus pencarian") }
        }.padding(14).background(K.alt, in: .rect(cornerRadius: 16)).overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(K.border) }
    }
}

struct ReaderView: View {
    @Environment(AppModel.self) private var model
    @State var target: ReaderTarget
    @State private var ayahs: [Ayah] = []
    @State private var failed = false
    @State private var selected: Ayah?

    private var number: Int { switch target.source { case .surah(let n), .juz(let n): n } }
    private var isJuz: Bool { if case .juz = target.source { true } else { false } }

    var body: some View {
        ScrollViewReader { proxy in
            Page(title: isJuz ? "Juz \(number)" : ayahs.first?.surahName ?? "Surah \(number)") {
                if target.khatam != nil {
                    Label("Membaca untuk khatam. Ketuk ayat untuk checkpoint.", systemImage: "trophy.fill").font(.caption.weight(.medium)).foregroundStyle(K.greenText).card(12, radius: 16, fill: K.greenBg, stroke: .clear)
                }
                if failed { ContentUnavailableView { Label("Surah belum bisa dimuat", systemImage: "wifi.slash") } actions: { Button("Coba lagi") { Task { await load() } } } }
                else if ayahs.isEmpty { ProgressView().padding(60) }
                ForEach(ayahs) { a in
                    if a.number == 1 {
                        if isJuz { Text(a.surahName).font(.title3.bold()).foregroundStyle(K.text) }
                        if a.surah != 1 && a.surah != 9 { Text("بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ").font(K.arabic(26)).foregroundStyle(K.text).padding(.vertical, 8) }
                    }
                    Button { selected = a } label: { verse(a) }.buttonStyle(.plain).id(a.id)
                }
                if !ayahs.isEmpty { neighbours }
            }
            .task(id: target) {
                await load()
                guard let id = target.ayah, ayahs.contains(where: { $0.id == id }), !id.hasSuffix(":1") else { return }
                // Lazy rows settle their height as they appear, so jump twice.
                for _ in 0..<2 { try? await Task.sleep(for: .milliseconds(150)); proxy.scrollTo(id, anchor: .center) }
            }
        }
        .confirmationDialog(selected.map { "\($0.surahName) : \($0.number)" } ?? "", isPresented: Binding(get: { selected != nil }, set: { if !$0 { selected = nil } }), titleVisibility: .visible, presenting: selected, actions: actions)
    }

    private func load() async {
        failed = false
        do { ayahs = isJuz ? try await QuranAPI.ayahs(juz: Library.shared.juz[number - 1]) : try await QuranAPI.ayahs(surah: number) } catch { if !Task.isCancelled { failed = true } }
    }

    private func isLast(_ a: Ayah) -> Bool { model.progress == QuranProgress(lastSurah: a.surah, lastAyah: a.number) }
    private func isSaved(_ a: Ayah) -> Bool { model.bookmarks.contains { $0.surah == a.surah && $0.ayahNumber == a.number } }
    private func isKhatam(_ a: Ayah) -> Bool { model.khatams.contains { $0.id == target.khatam && $0.checkpointSurah == a.surah && $0.checkpointAyah == a.number } }

    private func verse(_ a: Ayah) -> some View {
        let last = isLast(a), saved = isSaved(a), khatam = isKhatam(a)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(a.number)").font(.caption.bold()).foregroundStyle(last ? .white : K.greenText).frame(minWidth: 28, minHeight: 28).background(last ? Color(hex: 0x15803D) : K.greenBg, in: .circle)
                if last { Image(systemName: "book.fill").foregroundStyle(K.accent).accessibilityLabel("Terakhir dibaca") }
                if saved { Image(systemName: "flag.fill").foregroundStyle(K.yellowText).accessibilityLabel("Checkpoint") }
                if khatam { Image(systemName: "mappin").foregroundStyle(K.accent).accessibilityLabel("Checkpoint khatam") }
            }.font(.footnote)
            Text(a.arabic).font(K.arabic(26)).lineSpacing(14).foregroundStyle(K.text).environment(\.layoutDirection, .rightToLeft)
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .trailing)
            Text(a.latin).font(.subheadline.italic()).foregroundStyle(K.latin)
            Text(a.translation).font(.subheadline).foregroundStyle(K.secondary)
        }
        .card(16, radius: 16, fill: last || khatam ? K.greenBg : saved ? K.yellowBg : K.surface).contentShape(.rect)
    }

    @ViewBuilder private func actions(_ a: Ayah) -> some View {
        if let id = target.khatam {
            Button("Set checkpoint khatam") {
                model.khatams = model.khatams.map { k in
                    var k = k
                    if k.id == id { k.checkpointSurah = a.surah; k.checkpointSurahName = a.surahName; k.checkpointAyah = a.number }
                    return k
                }
            }
        } else {
            Button("Tandai terakhir dibaca") { model.progress = QuranProgress(lastSurah: a.surah, lastAyah: a.number) }
            Button(isSaved(a) ? "Hapus checkpoint" : "Simpan checkpoint") {
                let remove = isSaved(a)
                var list = model.bookmarks.filter { $0.surah != a.surah } // one checkpoint per surah
                if !remove { list.append(Bookmark(surah: a.surah, surahName: a.surahName, ayahNumber: a.number, arabicText: a.arabic, translation: a.translation)) }
                model.bookmarks = list
            }
        }
        Button("Salin ayat") { UIPasteboard.general.string = "\(a.arabic)\n\n\(a.translation)\n\n— \(a.surahName) : \(a.number)" }
        Button("Batal", role: .cancel) {}
    }

    private var neighbours: some View {
        HStack(spacing: 12) {
            if number > 1 { Button("Sebelumnya") { go(number - 1) } }
            if number < (isJuz ? 30 : 114) { Button("Selanjutnya") { go(number + 1) } }
        }.buttonStyle(MintButton())
    }
    private func go(_ n: Int) { ayahs = []; target = ReaderTarget(source: isJuz ? .juz(n) : .surah(n), khatam: target.khatam) }
}

struct CheckpointsView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Page(title: "Checkpoint") {
            if model.bookmarks.isEmpty { ContentUnavailableView("Belum ada checkpoint", systemImage: "flag", description: Text("Ketuk sebuah ayat, lalu pilih Simpan checkpoint.")) }
            ForEach(model.bookmarks) { b in
                NavigationLink(value: QuranRoute.read(.init(source: .surah(b.surah), ayah: "\(b.surah):\(b.ayahNumber)"))) {
                    LinkCard(symbol: "flag.fill", title: "\(b.surahName) : \(b.ayahNumber)", subtitle: b.translation).lineLimit(2)
                }.buttonStyle(.plain)
            }
        }
    }
}

struct KhatamsView: View {
    @Environment(AppModel.self) private var model
    @State private var creating = false
    @State private var days = 30

    var body: some View {
        let active = model.khatams.filter { !$0.completed }, finished = model.khatams.filter(\.completed)
        Page(title: "Khatam") {
            Button("Buat Target Khatam Baru", systemImage: "plus") { creating = true }.buttonStyle(MintButton())
            if model.khatams.isEmpty { ContentUnavailableView("Belum ada target khatam", systemImage: "trophy") }
            ForEach(active) { k in NavigationLink(value: QuranRoute.khatam(k.id)) { KhatamCard(khatam: k) }.buttonStyle(.plain) }
            if !finished.isEmpty { Text("Selesai").font(.headline).foregroundStyle(K.text).frame(maxWidth: .infinity, alignment: .leading) }
            ForEach(finished) { k in NavigationLink(value: QuranRoute.khatam(k.id)) { LinkCard(symbol: "checkmark", title: "Khatam \(k.durationDays) Hari", subtitle: "Selesai \(Day.text(Khatam.date(k.completedDate ?? k.targetDate), "dMMMyyyy"))") }.buttonStyle(.plain) }
        }
        .sheet(isPresented: $creating) {
            NavigationStack {
                Form {
                    Section("Durasi") {
                        Picker("Pilihan cepat", selection: $days) { ForEach([30, 45, 60, 90], id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.segmented)
                        Stepper("\(days) hari", value: $days, in: 1...730)
                    }
                    Section { LabeledContent("Target selesai", value: Day.text(Day.add(days, to: .now), "dMMMMyyyy")) }
                }
                .navigationTitle("Target Khatam Baru").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Batal") { creating = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Buat") {
                            let now = Date.now
                            model.khatams.append(Khatam(id: "\(Int(now.timeIntervalSince1970 * 1000))", startDate: Khatam.iso(now), durationDays: days, targetDate: Khatam.iso(Day.add(days, to: now)), completed: false))
                            creating = false
                        }
                    }
                }
            }.presentationDetents([.medium])
        }
    }
}

struct KhatamCard: View {
    let khatam: Khatam
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Target \(khatam.durationDays) Hari", systemImage: "trophy.fill").font(.headline).foregroundStyle(K.text)
                Spacer()
                Text(khatam.daysLeft < 0 ? "\(-khatam.daysLeft) hari terlewat" : "\(khatam.daysLeft) hari lagi").pill()
            }
            Bar(value: khatam.elapsed)
            Text("\(Day.text(Khatam.date(khatam.startDate), "dMMMyyyy")) – \(Day.text(Khatam.date(khatam.targetDate), "dMMMyyyy")) · \(Int(khatam.elapsed * 100))% waktu berlalu").font(.caption).foregroundStyle(K.secondary)
            Label(khatam.checkpointSurahName.map { "\($0), Ayat \(khatam.checkpointAyah ?? 1)" } ?? "Belum ada checkpoint", systemImage: "mappin").font(.caption.weight(.medium)).foregroundStyle(K.greenText)
        }.card().contentShape(.rect)
    }
}

struct KhatamDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let id: String
    let surahs: [Surah]
    @State private var confirming = false
    var body: some View {
        if let k = model.khatams.first(where: { $0.id == id }) {
            Page(title: "Khatam") {
                KhatamCard(khatam: k)
                if !k.completed { NavigationLink(k.checkpointSurah == nil ? "Mulai Baca" : "Lanjut Baca", value: QuranRoute.read(k.resume)).buttonStyle(MintButton()) }
                QuranIndex(surahs: surahs, failed: false, khatam: k)
            }
            .toolbar {
                Menu("Opsi", systemImage: "ellipsis.circle") {
                    if !k.completed { Button("Tandai selesai", systemImage: "checkmark") { model.khatams = model.khatams.map { var x = $0; if x.id == id { x.completed = true; x.completedDate = Khatam.iso(.now) }; return x } } }
                    Button("Hapus khatam", systemImage: "trash", role: .destructive) { confirming = true }
                }
            }
            .confirmationDialog("Hapus target khatam ini?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Hapus", role: .destructive) { dismiss(); model.khatams.removeAll { $0.id == id } }
            }
        }
    }
}
