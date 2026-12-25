import CoreText
import SwiftUI

extension ClockFace {
    var design: Font.Design {
        switch self {
        case .mono: return .monospaced
        case .rounded: return .rounded
        default: return .default
        }
    }
}

private struct LEDGlyph: View {
    let character: Character
    private static let masks = [0x3f, 0x06, 0x5b, 0x4f, 0x66, 0x6d, 0x7d, 0x07, 0x7f, 0x6f]
    var body: some View {
        Canvas { context, size in
            let u = min(size.width / 6, size.height / 10)
            let mask = Self.masks[character.wholeNumberValue ?? 0]
            let points: [(CGFloat, CGFloat, Bool)] = [
                (3, 0.55, false), (5.42, 2.75, true), (5.42, 7.25, true), (3, 9.45, false),
                (0.58, 7.25, true), (0.58, 2.75, true), (3, 5, false),
            ]
            for (index, segment) in points.enumerated() {
                var ctx = context
                ctx.translateBy(x: size.width / 2 + (segment.0 - 3) * u, y: size.height / 2 + (segment.1 - 5) * u)
                if segment.2 { ctx.rotate(by: .degrees(90)) }
                let a = segment.2 ? 2.05 : 2.20
                var path = Path()
                path.move(to: CGPoint(x: -a * u, y: 0))
                for (x, y) in [(0.52 - a, -0.52), (a - 0.52, -0.52), (a, 0), (a - 0.52, 0.52), (0.52 - a, 0.52)] {
                    path.addLine(to: CGPoint(x: x * u, y: y * u))
                }
                path.closeSubpath()
                ctx.opacity = (mask & (1 << index)) == 0 ? 0.09 : 1
                ctx.fill(path, with: .foreground)
            }
        }
    }
}

private struct OutlineGlyph: View {
    let character: Character
    private static let outlines: [Character: CGPath] = {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 100, weight: .heavy) as CTFont
        var paths: [Character: CGPath] = [:]
        for c in "0123456789" {
            var scalar = String(c).utf16.first!
            var glyph: CGGlyph = 0
            if CTFontGetGlyphsForCharacters(font, &scalar, &glyph, 1) {
                paths[c] = CTFontCreatePathForGlyph(font, glyph, nil)?.normalized()
            }
        }
        return paths
    }()
    var body: some View {
        Canvas { ctx, size in
            guard let path = Self.outlines[character] else { return }
            let box = path.boundingBoxOfPath
            let scale = min(size.height / 80, size.width / 60)
            ctx.translateBy(x: size.width / 2, y: size.height / 2)
            ctx.scaleBy(x: scale, y: -scale)
            ctx.translateBy(x: -box.midX, y: -box.midY)
            ctx.stroke(Path(path), with: .foreground, style: StrokeStyle(lineWidth: 3.8, lineJoin: .round))
        }
    }
}

private struct FlipTile: View {
    let digit: Character
    let height: CGFloat
    let flip: Bool
    private var number: some View {
        Text(verbatim: String(digit)).font(.system(size: height, weight: .bold, design: .rounded))
            .monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                LinearGradient(colors: [Color(white: 0.22), Color(white: 0.09)], startPoint: .top, endPoint: .bottom))
    }
    var body: some View {
        let tile = RoundedRectangle(cornerRadius: height * 0.14, style: .continuous)
        VStack(spacing: 0) {
            ForEach([true, false], id: \.self) { top in
                ZStack {
                    number.frame(height: height).offset(y: top ? height / 4 : -height / 4)
                        .frame(height: height / 2).clipped().id(digit)
                        .transition(
                            flip
                                ? .asymmetric(
                                    insertion: top ? .identity : .hinge(top: false),
                                    removal: top ? .hinge(top: true) : .identity) : .identity
                        )
                        .zIndex(top ? 0 : 1)
                }.background(Color(white: 0.07)).clipped()
            }
        }.clipShape(tile)
            .overlay(tile.strokeBorder(.white.opacity(0.16), lineWidth: 0.6))
            .overlay(Rectangle().fill(.black.opacity(0.7)).frame(height: 1))
            .animation(flip ? .easeInOut(duration: 0.24) : nil, value: digit)
    }
}

private struct Hinge: ViewModifier {
    let angle: Double
    let top: Bool
    func body(content: Content) -> some View {
        content.rotation3DEffect(
            .degrees(angle), axis: (x: 1, y: 0, z: 0), anchor: top ? .bottom : .top, perspective: 0.4)
    }
}

extension AnyTransition {
    fileprivate static func hinge(top: Bool) -> AnyTransition {
        .modifier(active: Hinge(angle: top ? -89 : 89, top: top), identity: Hinge(angle: 0, top: top))
    }
}

struct ClockNumerals: View {
    let face: ClockFace
    let text: String
    let size: CGFloat
    var flip = false

    @ViewBuilder var body: some View {
        switch face {
        case .standard, .rounded, .mono:
            Text(verbatim: text).font(.system(size: size, weight: .semibold, design: face.design)).monospacedDigit()
                .minimumScaleFactor(0.62).lineLimit(1)
                .contentTransition(flip ? .numericText() : .identity)
                .animation(flip ? .easeInOut(duration: 0.22) : nil, value: text)
        case .dot, .pixel:
            DotText(text: text, height: size * 0.86, flip: flip, square: face == .pixel)
        default:
            custom.accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: text))
        }
    }

    private var custom: some View {
        let height = face == .retro ? size * 1.08 : size * 0.86
        let width: CGFloat = face == .retro ? 0.66 : face == .led ? 0.6 : 0.76
        let gap: CGFloat = face == .retro ? 0.068 : 0.10
        let units = text.reduce(CGFloat.zero) { $0 + ($1 == ":" ? 0.18 : width) + gap } - gap
        return GeometryReader { proxy in
            let h = min(height, proxy.size.width / max(units, 1))
            HStack(spacing: h * gap) {
                ForEach(Array(text.enumerated()), id: \.offset) { _, digit in
                    if digit == ":" {
                        VStack(spacing: h * 0.22) {
                            Circle().frame(width: h * 0.13)
                            Circle().frame(width: h * 0.13)
                        }.frame(width: h * 0.18, height: h)
                    } else if face == .retro {
                        FlipTile(digit: digit, height: h, flip: flip).frame(width: width * h, height: h)
                    } else {
                        ZStack {
                            Group {
                                if face == .led { LEDGlyph(character: digit) } else { OutlineGlyph(character: digit) }
                            }.id(digit).transition(flip ? .opacity : .identity)
                        }.frame(width: width * h, height: h)
                            .animation(flip ? .easeOut(duration: 0.15) : nil, value: digit)
                    }
                }
            }.frame(width: proxy.size.width, height: height)
        }.frame(idealWidth: units * height, maxWidth: units * height).frame(height: height)
    }
}

private struct DotText: View {
    let text: String
    let height: CGFloat
    var flip = false
    var square = false

    private func glyph(_ character: Character, pitch: CGFloat) -> some View {
        let width = DotMatrix.width(character)
        return ZStack {
            Canvas { context, _ in
                var dots = Path()
                for (y, row) in (DotMatrix.rows[character] ?? []).enumerated() {
                    for x in 0..<width where row & (1 << (width - 1 - x)) != 0 {
                        let cell = CGRect(x: CGFloat(x) * pitch, y: CGFloat(y) * pitch, width: pitch, height: pitch)
                        if square {
                            dots.addRect(cell.insetBy(dx: -0.02, dy: -0.02))
                        } else {
                            dots.addEllipse(in: cell.insetBy(dx: pitch * 0.085, dy: pitch * 0.085))
                        }
                    }
                }
                context.fill(dots, with: .foreground)
            }
            .id(character)
            .transition(flip ? .push(from: .bottom) : .identity)
        }
        .frame(width: CGFloat(width) * pitch, height: 7 * pitch)
        .clipped()
        .animation(flip ? .easeInOut(duration: 0.2) : nil, value: character)
    }

    var body: some View {
        let columns = CGFloat(DotMatrix.columns(text))
        let width = columns * height / 7
        GeometryReader { proxy in
            let pitch = min(height / 7, proxy.size.width / columns)
            HStack(spacing: pitch) {
                ForEach(Array(text.enumerated()), id: \.offset) { _, character in
                    glyph(character, pitch: pitch)
                }
            }
            .frame(width: proxy.size.width, height: height)
        }
        .frame(idealWidth: width, maxWidth: width).frame(height: height)
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: text))
    }
}

struct DateLabel: View {
    let now: Date
    let format: DateLook
    let inline: Bool
    let face: DateFace
    let size: CGFloat
    let tint: Color

    var body: some View {
        let locale = Localization.shared.locale
        let weekday = now.formatted(.dateTime.weekday(format == .full ? .wide : .abbreviated).locale(locale))
            .capitalized(
                with: locale)
        let day = now.formatted(.dateTime.day().locale(locale))
        let month = now.formatted(.dateTime.day().month(format == .full ? .wide : .abbreviated).locale(locale))
        let numeric = now.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(locale))
        let title = format == .digits ? numeric : month
        let layout =
            inline
            ? AnyLayout(HStackLayout(spacing: 6))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: face == .dot ? 4 : 1))
        Group {
            switch face {
            case .classic:
                layout {
                    if format != .digits { Text(weekday).fontWeight(.semibold) }
                    Text(title).font(.system(size: size - 1, weight: .medium)).opacity(format == .digits ? 1 : 0.76)
                }
            case .badge:
                layout {
                    if format != .digits {
                        Text(weekday.uppercased()).font(.system(size: size - 2, weight: .bold, design: .rounded))
                            .tracking(0.5).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(tint.opacity(0.17), in: Capsule())
                    }
                    Text(title).fontWeight(.medium).foregroundStyle(Color.white.opacity(0.92))
                        .padding(.horizontal, format == .digits ? 7 : 0).padding(.vertical, format == .digits ? 3 : 0)
                        .background(tint.opacity(format == .digits ? 0.17 : 0), in: Capsule())
                }
            case .calendar:
                HStack(spacing: 6) {
                    VStack(spacing: 0) {
                        Rectangle().fill(tint).frame(height: size * 0.43)
                        Text(day).font(.system(size: size + 2, weight: .bold, design: .rounded))
                            .frame(maxHeight: .infinity)
                    }.frame(width: size * 2.15, height: size * 2.15)
                        .background(tint.opacity(0.17)).clipShape(RoundedRectangle(cornerRadius: 6))
                    if format == .digits {
                        Text(numeric).monospacedDigit()
                    } else {
                        layout {
                            Text(weekday).fontWeight(.semibold)
                            Text(
                                now.formatted(.dateTime.month(format == .full ? .wide : .abbreviated).locale(locale))
                                    .capitalized(with: locale)
                            )
                            .font(.system(size: size - 1, weight: .medium)).foregroundStyle(Color.white.opacity(0.8))
                        }
                    }
                }
            case .dot:
                let numbers = numeric.replacingOccurrences(of: "/", with: ".")
                let text = format == .digits ? numbers : String(numbers.prefix(5))
                let height = size * 0.91
                layout {
                    if format != .digits {
                        Text(weekday.uppercased()).font(.system(size: size - 2, weight: .bold, design: .monospaced))
                            .tracking(0.7).foregroundStyle(Color.white.opacity(0.9))
                    }
                    DotText(text: text, height: height).frame(width: CGFloat(DotMatrix.columns(text)) * height / 7)
                }
            }
        }.font(.system(size: size, weight: .medium)).foregroundStyle(tint)
            .lineLimit(1).minimumScaleFactor(0.76)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(format == .digits ? numeric : weekday + ", " + month)
    }
}
