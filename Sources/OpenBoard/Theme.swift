import OpenBoardCore
import SwiftUI

enum Palette {
    static let tokens = ["indigo", "blue", "teal", "green", "yellow", "orange", "red", "pink", "purple", "gray"]

    static func color(_ token: String) -> Color {
        switch token {
        case "indigo": .indigo
        case "blue": .blue
        case "teal": .teal
        case "green": .green
        case "yellow": .yellow
        case "orange": .orange
        case "red": .red
        case "pink": .pink
        case "purple": .purple
        default: .gray
        }
    }
}

enum ProjectIcons {
    static let all = [
        "star.fill", "bookmark.fill", "heart.fill", "flag.fill", "bolt.fill", "triangle.fill", "asterisk", "bell.fill",
        "lightbulb.fill", "square.on.circle.fill", "square.grid.2x2.fill", "circle.grid.3x3.fill",
        "square.stack.3d.up.fill", "cylinder.split.1x2.fill", "tray.fill", "square.on.square.fill",
        "folder.fill", "tray.full.fill", "calendar", "envelope.fill", "checkmark.square.fill", "doc.fill", "book.fill",
        "ellipsis.bubble.fill", "person.2.fill", "apple.terminal.fill", "wrench.and.screwdriver.fill", "square.fill",
        "oval.fill", "circle.fill", "moon.fill", "sun.max.fill", "globe.americas.fill", "leaf.fill", "cloud.fill",
        "pawprint.fill", "basket.fill", "gift.fill", "bed.double.fill", "fork.knife", "dumbbell.fill", "airplane",
        "music.note", "paintpalette.fill", "video.fill", "bandage.fill", "chevron.left.forwardslash.chevron.right",
        "baseball.fill", "house.fill", "briefcase.fill", "cart.fill", "camera.fill", "gamecontroller.fill",
        "graduationcap.fill", "sparkles", "chart.bar.fill", "paintbrush.fill", "building.2.fill", "car.fill",
        "figure.run", "brain.head.profile", "flame.fill", "tag.fill", "key.fill", "lock.fill", "mappin",
        "cup.and.saucer.fill", "scissors", "wand.and.stars", "puzzlepiece.fill", "trophy.fill", "target", "hammer.fill",
        "globe", "laptopcomputer", "iphone", "headphones", "film.fill", "photo.fill", "newspaper.fill",
        "cross.case.fill", "stethoscope", "pills.fill", "dollarsign.circle.fill", "creditcard.fill", "banknote.fill",
        "chart.pie.fill", "link", "server.rack", "cpu.fill", "antenna.radiowaves.left.and.right", "network",
        "shield.fill", "eye.fill", "hand.raised.fill", "atom", "flask.fill", "tree.fill", "mountain.2.fill", "snowflake",
        "drop.fill", "bicycle", "sailboat.fill", "tram.fill", "shippingbox.fill", "list.bullet.clipboard.fill",
        "pencil", "note.text", "bubble.left.and.bubble.right.fill", "phone.fill", "face.smiling.inverse",
    ]

    static func isEmoji(_ icon: String) -> Bool {
        guard let first = icon.unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation || (first.properties.isEmoji && first.value > 0x7F)
    }
}

struct ProjectGlyph: View {
    let icon: String
    var size: CGFloat = 12

    var body: some View {
        if icon.isEmpty {
            Circle().frame(width: size * 0.6, height: size * 0.6)
        } else if ProjectIcons.isEmoji(icon) {
            Text(icon).font(.system(size: size * 1.15))
        } else {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
        }
    }
}

struct ProjectTile: View {
    let icon: String
    var size: CGFloat = 20

    var body: some View {
        Group {
            if ProjectIcons.isEmoji(icon) {
                Text(icon)
                    .font(.system(size: size * 0.7))
            } else {
                Image(systemName: icon.isEmpty ? "folder.fill" : icon)
                    .font(.system(size: size * 0.62, weight: .medium))
                    .foregroundStyle(.primary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension TaskKind {
    static let all: [TaskKind] = [.task, .feature, .improvement, .bug]

    var title: String {
        switch self {
        case .task: "Task"
        case .feature: "Feature"
        case .improvement: "Improvement"
        case .bug: "Bug"
        }
    }

    var symbol: String {
        switch self {
        case .task: "checkmark.square"
        case .feature: "sparkles"
        case .improvement: "arrow.up.forward.square"
        case .bug: "ant"
        }
    }

    var color: Color {
        switch self {
        case .task: .blue
        case .feature: .indigo
        case .improvement: .green
        case .bug: .red
        }
    }
}

struct KindIcon: View {
    let kind: TaskKind
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.system(size: size * 0.62, weight: .semibold))
            .foregroundStyle(kind.color)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(kind.color.opacity(0.14)))
            .help(kind.title)
            .accessibilityLabel(kind.title)
    }
}

extension Priority {
    static let all: [Priority] = [.urgent, .high, .medium, .low, .noPriority]

    var title: String {
        switch self {
        case .urgent: "Urgent"
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        case .noPriority: "No priority"
        }
    }
}

struct PriorityIcon: View {
    let priority: Priority

    var body: some View {
        Group {
            switch priority {
            case .urgent:
                Image(systemName: "exclamationmark.square.fill").foregroundStyle(.red)
            case .high:
                Image(systemName: "cellularbars", variableValue: 1).foregroundStyle(.orange)
            case .medium:
                Image(systemName: "cellularbars", variableValue: 0.67).foregroundStyle(.yellow)
            case .low:
                Image(systemName: "cellularbars", variableValue: 0.34).foregroundStyle(.blue)
            case .noPriority:
                Image(systemName: "minus").foregroundStyle(.tertiary)
            }
        }
        .help(priority.title)
        .accessibilityLabel(priority.title)
    }
}

struct Chip<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 4) { content }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.background.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.separator))
    }
}

struct LabelChip: View {
    let label: TaskLabel

    var body: some View {
        Chip {
            Circle()
                .fill(Palette.color(label.color))
                .frame(width: 7, height: 7)
            Text(label.name)
                .lineLimit(1)
                .foregroundStyle(.secondary)
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width && !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

extension View {
    @ViewBuilder
    func liquidGlass(in shape: some Shape, interactive: Bool = false, tint: Color? = nil) -> some View {
        if #available(macOS 26, *) {
            glassEffect(Glass.regular.tint(tint).interactive(interactive), in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }

    @ViewBuilder
    func glassButton(prominent: Bool = false, circle: Bool = false) -> some View {
        if #available(macOS 26, *) {
            buttonStyle(GlassCapsuleButtonStyle(prominent: prominent, isCircle: circle))
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }

    @ViewBuilder
    func glassMenu(prominent: Bool = false, circle: Bool = false) -> some View {
        if #available(macOS 26, *) {
            menuStyle(.button)
                .buttonStyle(GlassCapsuleButtonStyle(prominent: prominent, isCircle: circle))
                .menuIndicator(.hidden)
                .fixedSize()
        } else {
            menuStyle(.button)
                .buttonStyle(.bordered)
                .menuIndicator(.hidden)
                .fixedSize()
        }
    }
}

struct GlassCapsule<Label: View>: View {
    var prominent = false
    var isPressed = false
    var isCircle = false
    @ViewBuilder let label: () -> Label
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled

    private var height: CGFloat {
        switch controlSize {
        case .mini, .small: 24
        case .large, .extraLarge: 34
        default: 28
        }
    }

    var body: some View {
        label()
            .font((controlSize == .large || controlSize == .extraLarge ? Font.body : .callout).weight(prominent ? .semibold : .medium))
            .lineLimit(1)
            .foregroundStyle(Color.primary)
            .padding(.horizontal, isCircle ? 0 : height * 0.42)
            .frame(minWidth: height, minHeight: height)
            .frame(width: isCircle ? height : nil, height: isCircle ? height : nil)
            .contentShape(Capsule())
            .liquidGlass(in: Capsule(), interactive: true)
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(isPressed ? 0.97 : 1)
    }
}

struct GlassCapsuleButtonStyle: ButtonStyle {
    var prominent = false
    var isCircle = false

    func makeBody(configuration: Configuration) -> some View {
        GlassCapsule(prominent: prominent, isPressed: configuration.isPressed, isCircle: isCircle) { configuration.label }
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct GlassTabs<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    @Namespace private var thumb

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 22)
                        .background {
                            if isSelected {
                                Capsule().fill(Color.accentColor).matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .liquidGlass(in: Capsule(), interactive: true)
        .accessibilityElement(children: .contain)
    }
}

struct GlassDatePicker: View {
    @Binding var day: String?
    @ViewState private var isPicking = false

    var body: some View {
        Button {
            isPicking = true
        } label: {
            HStack(spacing: 5) {
                Text(day.map(Day.label(for:)) ?? "None")
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
        }
        .glassButton()
        .controlSize(.small)
        .accessibilityLabel("Due date")
        .appKitPopover(isPresented: $isPicking, arrowEdge: .leading) {
            VStack(spacing: 10) {
                DatePicker("Due date", selection: date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                HStack {
                    Button("Today") { pick(Day.today) }
                    Spacer()
                    if day != nil {
                        Button("No Due Date") { pick(nil) }
                    }
                }
                .glassButton()
                .controlSize(.small)
            }
            .padding(12)
            .frame(width: 250)
        }
    }

    private var date: Binding<Date> {
        Binding(get: { Day.date(from: day) ?? .now }, set: { day = Day.string(from: $0) })
    }

    private func pick(_ newDay: String?) {
        day = newDay
        isPicking = false
    }
}
