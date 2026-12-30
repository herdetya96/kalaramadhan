import SwiftUI
import UniformTypeIdentifiers

struct MoreView: View {
    var body: some View {
        Page(title: "Lainnya") {
            NavigationLink { DoaView() } label: { LinkCard(symbol: "hands.and.sparkles.fill", title: "Doa Harian", subtitle: "Doa pilihan untuk keseharian") }
            NavigationLink { QiblaView() } label: { LinkCard(symbol: "location.north.fill", title: "Arah Kiblat", subtitle: "Kompas menuju Ka'bah") }
            NavigationLink { ZakatView() } label: { LinkCard(symbol: "banknote.fill", title: "Kalkulator Zakat", subtitle: "Maal, profesi, dan fitrah") }
            NavigationLink { SettingsView() } label: { LinkCard(symbol: "gearshape.fill", title: "Setelan", subtitle: "Akun, lokasi, notifikasi, dan data") }
        }.buttonStyle(.plain)
    }
}

struct DoaView: View {
    @State private var query = ""
    @State private var category = "Semua"
    @State private var open: Int?
    var body: some View {
        let list = Library.shared.doa.filter { (category == "Semua" || $0.category == category) && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query)) }
        Page(title: "Doa Harian") {
            SearchField(prompt: "Cari doa", text: $query)
            Chips(options: ["Semua", "Harian", "Ibadah", "Ramadan", "Perjalanan", "Alam"].map { ($0, $0) }, selection: $category)
            if list.isEmpty { ContentUnavailableView("Doa tidak ditemukan", systemImage: "magnifyingglass") }
            ForEach(list) { doa in
                VStack(alignment: .leading, spacing: 14) {
                    Button { withAnimation(.snappy) { open = open == doa.id ? nil : doa.id } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) { Text(doa.title).font(.body.weight(.semibold)).foregroundStyle(K.text); Text(doa.category).font(.caption).foregroundStyle(K.secondary) }
                            Spacer()
                            Image(systemName: "chevron.down").rotationEffect(.degrees(open == doa.id ? 180 : 0)).foregroundStyle(K.done)
                        }.contentShape(.rect)
                    }.buttonStyle(.plain).accessibilityValue(open == doa.id ? "Terbuka" : "Tertutup")
                    if open == doa.id {
                        Text(doa.arabic).font(K.arabic(26)).lineSpacing(14).foregroundStyle(K.text).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(doa.latin).font(.subheadline.italic()).foregroundStyle(K.latin)
                        Text(doa.translation).font(.subheadline).foregroundStyle(K.secondary)
                    }
                }.card(16, radius: 16)
            }
        }
    }
}

struct QiblaView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let bearing = model.coords.map(Qibla.bearing), heading = model.location.heading
        let off = bearing.map { b in abs((b - (heading ?? 0) + 540).truncatingRemainder(dividingBy: 360) - 180) }
        let aligned = heading != nil && (off ?? 180) < 5
        Page(title: "Arah Kiblat") {
            if let bearing {
                ZStack {
                    Circle().fill(K.surface).overlay { Circle().strokeBorder(aligned ? K.accent : K.border, lineWidth: aligned ? 4 : 2) }.shadow(color: .black.opacity(0.08), radius: 20, y: 10)
                    ForEach(Array(["U", "T", "S", "B"].enumerated()), id: \.offset) { i, d in Text(d).font(.headline).foregroundStyle(i == 0 ? .red : K.secondary).offset(y: -124).rotationEffect(.degrees(Double(i) * 90)) }
                    VStack(spacing: 2) { Text("🕋").font(.largeTitle); Capsule().fill(K.ring).frame(width: 6, height: 58); Spacer() }.frame(height: 210).rotationEffect(.degrees(bearing))
                    Circle().fill(K.accent).frame(width: 14, height: 14)
                }
                .frame(width: 290, height: 290).rotationEffect(.degrees(-(heading ?? 0))).padding(.vertical, 24).accessibilityHidden(true)
                Text(aligned ? "Sudah menghadap kiblat" : "Kiblat \(Int(bearing.rounded()))° dari utara").font(.title3.bold()).foregroundStyle(aligned ? K.accent : K.text)
                Text(heading == nil ? "Kompas tidak tersedia, jadi arah ditunjukkan dari utara." : "Putar ponselmu sampai Ka'bah ada di atas. Jauhkan dari benda logam dan magnet.").font(.subheadline).foregroundStyle(K.secondary).multilineTextAlignment(.center)
            } else {
                ContentUnavailableView { Label("Lokasi belum ada", systemImage: "location.slash") } description: { Text("Arah kiblat dihitung dari lokasimu.") } actions: { NavigationLink("Atur lokasi") { LocationView() } }
            }
        }
        .sensoryFeedback(.success, trigger: aligned) { !$0 && $1 }
        .onAppear { model.location.startCompass() }.onDisappear { model.location.stopCompass() }
    }
}

struct ZakatView: View {
    @AppStorage("kala_gold_price") private var gold = 1_200_000
    @State private var type = "maal"
    @State private var wealth = 0
    @State private var debt = 0
    @State private var salary = 0
    @State private var people = 1

    var body: some View {
        let nisab = 85 * gold, base = type == "maal" ? wealth - debt : salary
        let due = type == "fitrah" ? people * 35_000 : (type == "maal" ? base : base * 12) >= nisab && base > 0 ? base / 40 : 0
        Page(title: "Kalkulator Zakat") {
            HStack { Chips(options: [("maal", "Maal"), ("profesi", "Profesi"), ("fitrah", "Fitrah")], selection: $type); Spacer() }
            VStack(alignment: .leading, spacing: 16) {
                switch type {
                case "maal": field("Total harta", $wealth); field("Total hutang", $debt)
                case "profesi": field("Penghasilan bulanan", $salary)
                default: Stepper("Jumlah jiwa: \(people)", value: $people, in: 1...100); Text("Rp 35.000 per jiwa, atau setara 2,5 kg beras").font(.caption).foregroundStyle(K.secondary)
                }
                if type != "fitrah" {
                    field("Harga emas per gram", $gold)
                    Text("Nisab: \(rupiah(nisab)) per tahun (85 gram emas). Sesuaikan harga emas dengan harga hari ini.").font(.caption).foregroundStyle(K.secondary)
                }
            }.foregroundStyle(K.text).card()
            VStack(spacing: 6) {
                Text(type == "fitrah" ? "Zakat fitrah" : due > 0 ? "Zakat yang harus dibayar" : "Belum mencapai nisab").font(.subheadline)
                Text(rupiah(due)).font(.largeTitle.bold()).minimumScaleFactor(0.5).lineLimit(1)
                if type == "profesi", due > 0 { Text("per bulan").font(.caption) }
            }.foregroundStyle(K.onMint).padding(24).frame(maxWidth: .infinity).background(K.mint, in: .rect(cornerRadius: 24)).accessibilityElement(children: .combine)
        }
    }
    private func rupiah(_ n: Int) -> String { "Rp " + n.formatted(.number.locale(Locale(identifier: "id_ID"))) }
    private func field(_ label: String, _ value: Binding<Int>) -> some View { MoneyField(label: label, value: value) }
}

/// Rupiah input that groups thousands as you type.
private struct MoneyField: View {
    let label: String
    @Binding var value: Int
    @State private var text = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            HStack { Text("Rp").foregroundStyle(K.secondary); TextField("0", text: $text).keyboardType(.numberPad).accessibilityLabel(label) }.padding(14).background(K.alt, in: .rect(cornerRadius: 14))
        }
        .onAppear { text = grouped(value) }
        .onChange(of: text) {
            value = Int(text.filter { $0.isASCII && $0.isNumber }.prefix(13)) ?? 0 // 13 digits keeps the maths far from overflow
            text = grouped(value)
        }
    }
    private func grouped(_ n: Int) -> String { n == 0 ? "" : n.formatted(.number.locale(Locale(identifier: "id_ID"))) }
}

struct LocationView: View {
    @Environment(AppModel.self) private var model
    @State private var provinces: [String] = []
    @State private var cities: [String] = []
    @State private var provinsi = ""
    var body: some View {
        Form {
            Section {
                Button { Task { if await !model.locate() { model.message = "Lokasi tidak bisa dibaca. Pilih kotamu secara manual, atau izinkan akses lokasi di Pengaturan." } else { provinsi = model.region?.provinsi ?? provinsi } } } label: {
                    HStack { Label("Pakai lokasi saat ini", systemImage: "location.fill"); Spacer(); if model.isLocating { ProgressView() } }
                }.disabled(model.isLocating)
            } footer: { Text(model.placeName.isEmpty ? "Belum ada lokasi." : "Lokasi sekarang: \(model.placeName)") }
            Section("Atau pilih kota") {
                Picker("Provinsi", selection: $provinsi) { Text("Pilih").tag(""); ForEach(provinces, id: \.self) { Text($0) } }.pickerStyle(.navigationLink)
                if !provinsi.isEmpty {
                    Picker("Kabupaten/Kota", selection: Binding(get: { model.region?.provinsi == provinsi ? model.region?.kabkota ?? "" : "" }, set: { new in if !new.isEmpty { Task { await model.choose(Region(provinsi: provinsi, kabkota: new)) } } })) {
                        Text("Pilih").tag(""); ForEach(cities, id: \.self) { Text($0) }
                    }.pickerStyle(.navigationLink)
                }
            }
        }
        .navigationTitle("Lokasi").navigationBarTitleDisplayMode(.inline)
        .task { provinces = (try? await PrayerAPI.provinces()) ?? []; if provinsi.isEmpty { provinsi = model.region?.provinsi ?? "" } }
        .task(id: provinsi) { cities = provinsi.isEmpty ? [] : (try? await PrayerAPI.cities(in: provinsi)) ?? [] }
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var deleting = false
    @State private var importing = false
    @State private var export: URL?

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                if let user = model.user {
                    HStack(spacing: 12) {
                        IconDot(symbol: "person.fill")
                        VStack(alignment: .leading) { Text(model.displayName).font(.headline); Text(user.email ?? "").font(.caption).foregroundStyle(K.secondary) }
                    }
                    Button { Task { await model.syncNow() } } label: { HStack { Label("Sinkronkan sekarang", systemImage: "arrow.triangle.2.circlepath"); Spacer(); if model.isSyncing { ProgressView() } } }
                    Button("Keluar", systemImage: "rectangle.portrait.and.arrow.right") { Task { await model.signOut() } }
                } else { AppleButton().listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            } header: { Text("Akun") } footer: { if model.user == nil { Text("Masuk untuk mencadangkan data ibadahmu dan menyamakannya di perangkat lain.") } }
            Section("Umum") {
                NavigationLink { LocationView() } label: { LabeledContent { Text(model.placeName.isEmpty ? "Belum diatur" : model.placeName) } label: { Label("Lokasi", systemImage: "mappin") } }
                Toggle(isOn: Binding(get: { model.adzanOn }, set: { on in Task { await model.setAdzan(on) } })) { Label("Notifikasi waktu sholat", systemImage: "bell") }
                Picker(selection: $model.theme) { Text("Ikuti sistem").tag("system"); Text("Terang").tag("light"); Text("Gelap").tag("dark") } label: { Label("Tampilan", systemImage: "circle.lefthalf.filled") }
            }
            Section("Data") {
                if let export { ShareLink(item: export) { Label("Export data", systemImage: "square.and.arrow.up") } }
                Button("Import data", systemImage: "square.and.arrow.down") { importing = true }
            }
            Section("Lainnya") {
                Link(destination: URL(string: "https://tally.so/r/q4bW1O")!) { Label("Beri masukan", systemImage: "bubble.left") }
                LabeledContent("Versi", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
            }
            if model.user != nil { Section { Button("Hapus akun", role: .destructive) { deleting = true } } footer: { Text("Menghapus akun dan semua data ibadahmu dari cloud dan iPhone ini.") } }
        }
        .navigationTitle("Setelan").navigationBarTitleDisplayMode(.inline)
        .onAppear { export = model.exportFile() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { if case .success(let url) = $0 { model.importFile(url); export = model.exportFile() } }
        .confirmationDialog("Hapus akun dan semua data? Ini tidak bisa dibatalkan.", isPresented: $deleting, titleVisibility: .visible) { Button("Hapus akun", role: .destructive) { Task { await model.deleteAccount() } } }
    }
}
