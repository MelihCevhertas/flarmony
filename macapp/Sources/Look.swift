// Flarmony.app — Look (one of the files in macapp/Sources, built together by build.sh).
import AppKit
import Charts
import Combine
import SwiftUI

// MARK: - Look

enum Theme {
    /// The one accent: something waits for the owner or is being worked on.
    static let amber = Color(red: 0.961, green: 0.647, blue: 0.141)
    static let tile = Color(red: 0.106, green: 0.122, blue: 0.145)
    static let rail = Color(red: 0.549, green: 0.584, blue: 0.631)
    static let radius: CGFloat = 14
    /// Dark mode a little lighter than macOS's default: cards stand out from the page instead of sinking into it.
    static let page = dynamic(dark: 0.17, light: 0.955)
    static let card = dynamic(dark: 0.235, light: 1.0)
    static let line = Color.primary.opacity(0.09)

    static func dynamic(dark: CGFloat, light: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(white: dark, alpha: 1) : NSColor(white: light, alpha: 1)
        })
    }
    /// "Diğer" in the limit bars (claude.ai, cloud reviewers) and "Mac'te diğer" (sessions outside the projects).
    static let other = Color.gray.opacity(0.32)
    static let mac = Color(red: 0.45, green: 0.47, blue: 0.52)
}

/// The logo: a staff of three project lanes, the heavy lock across them as a bar line, the step whose turn it is as a note.
struct LogoMark: View {
    var size: CGFloat = 28

    var body: some View {
        Canvas { ctx, area in
            let k = area.width / 100
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 100 * k, height: 100 * k), cornerRadius: 24 * k),
                     with: .color(Theme.tile))
            let lanes: [CGFloat] = [32, 50, 68]
            for y in lanes {
                var lane = Path()
                lane.move(to: CGPoint(x: 20 * k, y: y * k))
                lane.addLine(to: CGPoint(x: 80 * k, y: y * k))
                ctx.stroke(lane, with: .color(Theme.rail), style: StrokeStyle(lineWidth: 7 * k, lineCap: .round))
            }
            var lock = Path()
            lock.move(to: CGPoint(x: 60 * k, y: 20 * k))
            lock.addLine(to: CGPoint(x: 60 * k, y: 80 * k))
            ctx.stroke(lock, with: .color(Theme.amber), style: StrokeStyle(lineWidth: 6 * k, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: 29 * k, y: 43.5 * k, width: 17 * k, height: 13 * k)), with: .color(Theme.amber))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The logo for the menu bar: one colour, drawn as a template so macOS tints it for light and dark bars.
enum MenuIcon {
    static let image: NSImage = {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let k: CGFloat = 18.0 / 100.0
            NSColor.black.setStroke()
            let lanes: [CGFloat] = [30, 50, 70]
            for y in lanes {
                let lane = NSBezierPath()
                lane.lineWidth = 9 * k
                lane.lineCapStyle = .round
                lane.move(to: NSPoint(x: 14 * k, y: y * k))
                lane.line(to: NSPoint(x: 86 * k, y: y * k))
                lane.stroke()
            }
            let lock = NSBezierPath()
            lock.lineWidth = 9 * k
            lock.lineCapStyle = .round
            lock.move(to: NSPoint(x: 62 * k, y: 12 * k))
            lock.line(to: NSPoint(x: 62 * k, y: 88 * k))
            lock.stroke()
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: 22 * k, y: 41 * k, width: 22 * k, height: 18 * k)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }()
}

// MARK: - Building blocks

/// A rounded surface: every box on every screen.
struct Card<Content: View>: View {
    let tint: Color?
    let content: Content

    init(tint: Color? = nil, @ViewBuilder content: () -> Content) {
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            // the shadow belongs to the card's shape, not to everything in it (3.0.31: a shadow on the whole card
            // was drawn again from all its text while scrolling, and the pages stuttered)
            .background(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(Theme.card)
                    .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(tint ?? Theme.line, lineWidth: tint == nil ? 1 : 1.5)
            )
    }
}

/// A state in words, with its icon and colour: never colour alone.
struct StatusBadge: View {
    let title: String
    let icon: String
    let tone: Tone

    var body: some View {
        Label(title, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundColor(tone.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(tone.color.opacity(0.14)))
            .fixedSize()
    }
}

struct Chip: View {
    let text: String
    var icon: String? = nil
    var color: Color = .secondary

    var body: some View {
        HStack(spacing: 3) {
            if let i = icon {
                Image(systemName: i)
            }
            Text(text)
                .lineLimit(1)
        }
        .font(.caption2.weight(.medium))
        .foregroundColor(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .fixedSize()
    }
}

struct ToneIcon: View {
    let icon: String
    let tone: Tone
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundColor(tone.color)
            .frame(width: size, height: size)
            .background(Circle().fill(tone.color.opacity(0.15)))
    }
}

/// Lays its children out left to right and wraps to the next line (chips, legends).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for v in subviews {
            let size = v.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for v in subviews {
            let size = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// A small ⓘ next to a label: what it means, in a popover.
struct InfoButton: View {
    let title: String
    let text: String
    @State private var shown = false

    var body: some View {
        Button {
            shown.toggle()
        } label: {
            Image(systemName: "info.circle")
                .foregroundColor(.secondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(title + L(": açıklama", ": explanation"))
        .help(title + L(": açıklama", ": explanation"))
        .popover(isPresented: $shown, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.headline)
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)
            .padding(16)
            .frame(width: 360)
        }
    }
}

struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    let trailing: Trailing

    init(_ title: String, subtitle: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.largeTitle.weight(.bold))
                Text(subtitle)
                    .foregroundColor(.secondary)
            }
            Spacer()
            trailing
        }
    }
}

func meterColor(_ v: Double) -> Color { v >= 90 ? .red : (v >= 75 ? .orange : Theme.amber) }

struct QuotaSegment: Identifiable {
    let id: String
    let color: Color
    let value: Double
    let label: String
}

/// A limit's bar: the projects' parts side by side, the rest of the track empty.
struct SegmentBar: View {
    let segments: [QuotaSegment]
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(segments) { seg in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(seg.color)
                        .frame(width: max(2, geo.size.width * CGFloat(min(seg.value, 100) / 100) - 2))
                        .help(L("\(seg.label) %\(pctText(seg.value))", "\(seg.label) \(pctText(seg.value))%"))
                }
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
        }
        .frame(height: height)
    }
}

// MARK: - Settings on cards (3.0.31)

// The project page and the settings page were grouped Forms: macOS draws those as one narrow column in the middle of
// the window, and a wide window was mostly empty on both sides (the owner, 29 Nov). These draw the same rows on cards
// that use the page's whole width, in two columns when the page is wide enough.

/// A titled card of settings rows: a label on the left, its value or control on the right.
struct Panel<Content: View>: View {
    let title: String
    let info: String?
    let content: Content

    init(_ title: String, info: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.info = info
        self.content = content()
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.headline)
                    if let i = info {
                        InfoButton(title: title, text: i)
                    }
                }
                content
            }
            .labeledContentStyle(RowLabeledStyle())
            .toggleStyle(RowToggleStyle())
        }
    }
}

/// LabeledContent on a card: the label on the left, the value on the right (as a grouped Form draws it).
struct RowLabeledStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            configuration.label
            Spacer(minLength: 12)
            configuration.content
                .foregroundColor(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// A Toggle on a card: its words on the left, a switch on the right.
struct RowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            configuration.label
            Spacer(minLength: 12)
            Toggle("", isOn: configuration.$isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }
}

/// A Picker on a card: its name on the left, the menu on the right.
struct PickerRow<Value: Hashable, Items: View>: View {
    let title: String
    let selection: Binding<Value>
    let items: Items

    init(_ title: String, selection: Binding<Value>, @ViewBuilder items: () -> Items) {
        self.title = title
        self.selection = selection
        self.items = items()
    }

    var body: some View {
        LabeledContent(title) {
            Picker(title, selection: selection) { items }
                .labelsHidden()
                .fixedSize()
        }
    }
}

/// A page of cards: two columns when the page is wide enough, one otherwise; the whole page scrolls.
struct ColumnsPage<Left: View, Right: View, Below: View>: View {
    let left: Left
    let right: Right
    let below: Below

    init(@ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right, @ViewBuilder below: () -> Below) {
        self.left = left()
        self.right = right()
        self.below = below()
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if geo.size.width >= 880 {
                        HStack(alignment: .top, spacing: 16) {
                            VStack(alignment: .leading, spacing: 16) { left }
                                .frame(maxWidth: .infinity, alignment: .top)
                            VStack(alignment: .leading, spacing: 16) { right }
                                .frame(maxWidth: .infinity, alignment: .top)
                        }
                    } else {
                        left
                        right
                    }
                    below
                }
                .padding(22)
            }
        }
    }
}

extension ColumnsPage where Below == EmptyView {
    init(@ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right) {
        self.init(left: left, right: right, below: { EmptyView() })
    }
}
