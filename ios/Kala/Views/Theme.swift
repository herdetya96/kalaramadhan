import SwiftUI

extension Color {
    init(hex: UInt) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    init(_ light: UInt, _ dark: UInt) { self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dark : light)) }) }
}

/// Colors from the web app's index.css (light, dark).
enum K {
    static let surface = Color(0xFFFFFF, 0x151722)
    static let alt = Color(0xF8F8F7, 0x1C1E2B)
    static let text = Color(0x1D293D, 0xE2E4E9)
    static let secondary = Color(0x62748E, 0x8B95A8)
    static let done = Color(0x74859C, 0x7B8494)
    static let border = Color(0xF3EDE6, 0x2A2B35)
    static let track = Color(0xEFEFEF, 0x2A2B35)
    static let accent = Color(0x15A450, 0x4ADE80)
    static let greenBg = Color(0xF0FDF4, 0x0D2818)
    static let greenText = Color(0x166534, 0x4ADE80)
    static let yellowBg = Color(0xFEF3C7, 0x422006)
    static let yellowText = Color(0xB45309, 0xFBBF24)
    static let latin = Color(0x2E7D32, 0x4ADE80)
    static let onMint = Color(hex: 0x314158)

    static let mint = LinearGradient(colors: [Color(hex: 0x7DF8AD), Color(hex: 0xF9FFD2)], startPoint: .top, endPoint: .bottom)
    static let bar = LinearGradient(colors: [Color(hex: 0x3AE886), Color(hex: 0x46C0F1)], startPoint: .leading, endPoint: .trailing)
    static let ring = LinearGradient(colors: [Color(hex: 0x7DF8AD), Color(hex: 0xCAFF7B)], startPoint: .top, endPoint: .bottom)
    static let header = LinearGradient(colors: [Color(0xCCFF3F, 0x1B3C36), surface], startPoint: .top, endPoint: .bottom)
    static let hero = LinearGradient(colors: [Color(0xF9FFD2, 0x161722), Color(0x7DF8AD, 0x1B3C36)], startPoint: .top, endPoint: .bottom)

    static func arabic(_ size: CGFloat) -> Font { .custom("LPMQIsepMisbah", size: size, relativeTo: .title2) }
}

/// Scrolling page with the green glow behind the title.
struct Page<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) { content }.padding(.horizontal, 16).padding(.bottom, 24)
        }
        .background(alignment: .top) { K.header.frame(height: 286).ignoresSafeArea() }
        .background(K.surface)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
    }
}

extension View {
    func card(_ padding: CGFloat = 16, radius: CGFloat = 24, fill: Color = K.surface, stroke: Color = K.border) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(stroke) }
            .shadow(color: Color(hex: 0xDF9637).opacity(0.08), radius: 20, y: 14)
    }
    func pill() -> some View {
        font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 7).background(K.alt, in: .capsule).foregroundStyle(K.text)
    }
}

struct MintButton: ButtonStyle {
    var small = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(small ? .caption.bold() : .headline).foregroundStyle(K.onMint)
            .padding(.horizontal, small ? 14 : 20).padding(.vertical, small ? 8 : 16)
            .frame(maxWidth: small ? nil : .infinity)
            .background(K.mint, in: .capsule).opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct Bar: View {
    let value: Double
    var body: some View {
        Capsule().fill(K.track).frame(height: 8)
            .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(K.bar).frame(width: g.size.width * min(max(value, 0), 1)) } }
            .animation(.smooth, value: value).accessibilityHidden(true)
    }
}

struct Ring: View {
    let value: Double
    var width: CGFloat = 20
    var body: some View {
        ZStack {
            Circle().stroke(K.track, lineWidth: width)
            Circle().trim(from: 0, to: value).stroke(K.ring, style: .init(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .padding(width / 2).animation(.smooth, value: value).accessibilityHidden(true)
    }
}

struct IconDot: View {
    let symbol: String
    var fill: AnyShapeStyle = AnyShapeStyle(K.mint)
    var color: Color = K.onMint
    var body: some View {
        Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(color).frame(width: 40, height: 40).background(fill, in: .circle).accessibilityHidden(true)
    }
}

/// Icon, title, subtitle and chevron: the look of every tappable card.
struct LinkCard: View {
    let symbol, title, subtitle: String
    var chevron = true
    var body: some View {
        HStack(spacing: 12) {
            IconDot(symbol: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(K.text).lineLimit(1).minimumScaleFactor(0.75)
                Text(subtitle).font(.caption).foregroundStyle(K.secondary).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if chevron { Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(K.done) }
        }
        .card().contentShape(.rect)
    }
}

struct CheckRow: View {
    let title: String
    var trailing = ""
    let done: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: "checkmark").font(.body.bold()).foregroundStyle(K.onMint).opacity(done ? 1 : 0).frame(width: 40, height: 40)
                    .background { Circle().fill(K.alt); if done { Circle().fill(K.mint) } }
                Text(title).font(.body.weight(.semibold)).strikethrough(done).foregroundStyle(done ? K.done : K.text)
                Spacer()
                Text(trailing).font(.subheadline.monospacedDigit()).foregroundStyle(K.done)
            }
            .padding(14).background(K.surface, in: .rect(cornerRadius: 16))
            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(K.border) }.contentShape(.rect)
        }
        .buttonStyle(.plain).sensoryFeedback(.success, trigger: done) { !$0 && $1 }
        .accessibilityLabel(trailing.first?.isNumber == true ? "\(title), \(trailing)" : title).accessibilityAddTraits(done ? .isSelected : [])
    }
}

struct ListCard<Extra: View, Rows: View>: View {
    let title: String
    let done, total: Int
    @ViewBuilder let extra: Extra
    @ViewBuilder let rows: Rows
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.title3.bold()).foregroundStyle(K.text)
                Spacer()
                Text("\(done)/\(total)").pill()
                extra
            }
            Bar(value: Double(done) / Double(total))
            VStack(spacing: 8) { rows }
        }.card()
    }
}

struct WeekStrip: View {
    @Environment(AppModel.self) private var model
    @Binding var picked: Date?
    var body: some View {
        let selected = picked ?? model.today
        VStack(spacing: 8) {
            HStack {
                arrow("chevron.left", "Minggu sebelumnya", -7, selected)
                Spacer()
                VStack(spacing: 2) {
                    Text(picked == nil ? "Hari Ini" : Day.text(selected, "EEEE")).font(.headline).foregroundStyle(K.text)
                    Text(Day.text(selected, "dMMMMyyyy")).font(.subheadline).foregroundStyle(K.secondary)
                }
                Spacer()
                arrow("chevron.right", "Minggu berikutnya", 7, selected)
            }
            HStack(spacing: 2) {
                ForEach(Day.week(of: selected), id: \.self) { date in
                    let on = Day.key(date) == Day.key(selected), now = Day.key(date) == Day.key(model.today)
                    Button { choose(date) } label: {
                        VStack(spacing: 4) {
                            Text(Day.text(date, "EEE")).font(.caption2.weight(.medium)).textCase(.uppercase)
                            Text("\(Day.cal.component(.day, from: date))").font(.title3.bold())
                            Circle().fill(now && !on ? K.accent : .clear).frame(width: 5, height: 5)
                        }
                        .foregroundStyle(on ? K.onMint : K.text).frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background { if on { Capsule().fill(K.mint) } }.contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityLabel(Day.text(date, "EEEEdMMMM")).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
    private func choose(_ date: Date) { picked = Day.key(date) == Day.key(model.today) ? nil : date }
    private func arrow(_ symbol: String, _ label: String, _ days: Int, _ from: Date) -> some View {
        Button { choose(Day.add(days, to: from)) } label: { Image(systemName: symbol).font(.body.bold()).foregroundStyle(K.secondary).frame(width: 44, height: 44) }.accessibilityLabel(label)
    }
}

struct StreakCard: View {
    let title, subtitle: String
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline).foregroundStyle(K.text)
                Text(subtitle).font(.caption).foregroundStyle(K.secondary)
            }
            Spacer()
            Text("🔥").font(.title3).frame(width: 40, height: 40)
                .background(LinearGradient(colors: [Color(hex: 0xF87D7D), Color(hex: 0xFFE2D2)], startPoint: .top, endPoint: .bottom), in: .circle).accessibilityHidden(true)
        }.card(20)
    }
}

/// Two or more mint tabs, used for Surah/Juz, doa categories and zakat types.
struct Chips<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options, id: \.0) { value, label in
                    Button(label) { selection = value }.font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == value ? K.onMint : K.secondary).padding(.horizontal, 18).padding(.vertical, 10)
                        .background { Capsule().fill(K.alt); if selection == value { Capsule().fill(K.mint) } }
                        .buttonStyle(.plain).accessibilityAddTraits(selection == value ? .isSelected : [])
                }
            }
        }.scrollIndicators(.hidden)
    }
}
