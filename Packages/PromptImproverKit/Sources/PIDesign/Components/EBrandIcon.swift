import AppKit
import SwiftUI

/// Bundled vector artwork. Only known marks can be resolved, never a path from
/// a model, a downloaded catalog or a user's preferences.
public enum EBrandMark: String, CaseIterable, Sendable {
    case anthropic, openai
    case claude = "claude-color"
    case gemini = "gemini-color"
    case codex = "codex-color"
    case claudeCode = "claudecode-color"
    case grok
    case perplexity = "perplexity-color"

    // SVGs use em dimensions for the web. Set a native point size once while
    // retaining NSImage's vector representation at every display scale.
    private static let artwork: [Self: NSImage] = {
        var images: [Self: NSImage] = [:]
        for mark in allCases {
            guard let url = Bundle.module.url(forResource: mark.rawValue, withExtension: "svg", subdirectory: "Marks"),
                  let image = NSImage(contentsOf: url) else { continue }
            image.size = NSSize(width: 24, height: 24)
            images[mark] = image
        }
        return images
    }()

    var image: NSImage? { Self.artwork[self] }
    var isTemplate: Bool { !rawValue.hasSuffix("-color") }
}

/// The surrounding control supplies the accessible name. Template artwork
/// follows the foreground on dark, light and keyboard-selected backgrounds.
public struct EBrandIcon: View {
    private let mark: EBrandMark
    private let size: CGFloat

    public init(_ mark: EBrandMark, size: CGFloat = EmberDesign.Chip.monogramSize) {
        self.mark = mark
        self.size = size
    }

    public var body: some View {
        Group {
            if let image = mark.image {
                Image(nsImage: image)
                    .renderingMode(mark.isTemplate ? .template : .original)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "circle.dotted")
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Read-only indicator of the active engine beside the target control.
/// The full provider name is available on hover and through VoiceOver.
public struct EEngineIndicator: View {
    private let mark: EBrandMark
    private let label: String

    public init(mark: EBrandMark, label: String) {
        self.mark = mark
        self.label = label
    }

    public var body: some View {
        HStack(spacing: EmberDesign.Spacing.xs) {
            EBrandIcon(mark)
            Image(systemName: "arrow.forward")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .fixedSize()
        .help(Text(verbatim: label))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
    }
}
