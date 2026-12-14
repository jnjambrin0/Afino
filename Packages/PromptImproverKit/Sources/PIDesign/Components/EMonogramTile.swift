import SwiftUI

/// A brand, an SF Symbol or a legacy pack's fallback letters.
public enum EMonogram: Hashable, Sendable {
    case brand(EBrandMark)
    /// Up to two letters, drawn as text.
    case letters(String)
    /// An SF Symbol name.
    case symbol(String)
}

/// Decorative, with a quiet tile only for fallback text and system symbols.
public struct EMonogramTile: View {
    public let monogram: EMonogram

    public init(_ monogram: EMonogram) {
        self.monogram = monogram
    }

    public init(letters: String) {
        self.init(.letters(letters))
    }

    public init(symbol: String) {
        self.init(.symbol(symbol))
    }

    public var body: some View {
        switch monogram {
        case .brand(let mark):
            EBrandIcon(mark)
        case .letters(let letters):
            fallback(Text(verbatim: letters))
        case .symbol(let name):
            fallback(Image(systemName: name).imageScale(.small))
        }
    }

    private func fallback(_ glyph: some View) -> some View {
        glyph
            .font(EmberDesign.Typography.monogram)
            .lineLimit(1)
            .minimumScaleFactor(EmberDesign.Chip.monogramMinimumScale)
            .frame(width: EmberDesign.Chip.monogramSize, height: EmberDesign.Chip.monogramSize)
            .background(
                RoundedRectangle(cornerRadius: EmberDesign.Radius.monogram, style: .continuous)
                    .fill(.fill.tertiary)
            )
            .accessibilityHidden(true)
    }
}
