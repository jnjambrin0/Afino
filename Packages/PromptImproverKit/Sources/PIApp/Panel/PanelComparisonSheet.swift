import AppKit
import PIDesign
import SwiftUI

/// The panel keeps keyboard handling in AppKit while a sheet is attached.
/// Both wells are independent, selectable views of a completed snapshot.
final class PanelComparisonSheet: NSPanel {
    let before = StreamTextView(frame: .zero)
    let after = StreamTextView(frame: .zero)
    private let evidence: [NSRange]

    init(_ comparison: PanelComparison, parent: NSWindow) {
        evidence = comparison.missingRanges
        let size = CGSize(width: EmberDesign.Panel.width, height: EmberDesign.Panel.minUsableHeight)
        super.init(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        title = PanelStrings.compareChanges
        appearance = parent.effectiveAppearance
        isReleasedWhenClosed = false
        isRestorable = false
        before.setText(comparison.before, streaming: false)
        after.setText(comparison.after, streaming: false)
        if let first = comparison.missingRanges.first {
            let view = before.documentTextView
            for range in comparison.missingRanges where NSMaxRange(range) <= view.string.utf16.count {
                view.layoutManager?.addTemporaryAttributes([
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .backgroundColor: NSColor.systemOrange.withAlphaComponent(0.23),
                ], forCharacterRange: range)
            }
            view.scrollRangeToVisible(first)
        }
        before.documentTextView.setAccessibilityIdentifier(PanelAccessibilityID.comparisonBase)
        after.documentTextView.setAccessibilityIdentifier(PanelAccessibilityID.comparisonResult)
        let left = comparison.beforeTitle + " · " + PanelStrings.compareWords(comparison.beforeCount)
        let right = comparison.afterTitle + " · " + PanelStrings.compareWords(comparison.afterCount)
        before.setAccessibilityLabel(left)
        after.setAccessibilityLabel(right)
        contentView = NSHostingView(rootView: ComparisonView(
            before: before, after: after, left: left, right: right, summary: comparison.summary,
            count: evidence.count, select: { [weak self] in self?.selectEvidence(at: $0) },
            close: { [weak self] in self?.performClose(nil) }
        ).frame(width: size.width, height: size.height))
        initialFirstResponder = before.documentTextView
    }

    func selectEvidence(at index: Int) {
        guard evidence.indices.contains(index) else { return }
        let range = evidence[index]
        let document = before.documentTextView
        guard NSMaxRange(range) <= document.string.utf16.count else { return }
        makeFirstResponder(document)
        document.setSelectedRange(range)
        document.scrollRangeToVisible(range)
    }

    override func cancelOperation(_ sender: Any?) { performClose(sender) }
    override func performClose(_ sender: Any?) { sheetParent?.endSheet(self) }
}

private struct ComparisonView: View {
    let before, after: StreamTextView
    let left, right, summary: String
    let count: Int
    let select: (Int) -> Void
    let close: () -> Void
    @State private var next = 0

    var body: some View {
        VStack(spacing: EmberDesign.Spacing.l) {
            HStack(spacing: EmberDesign.Spacing.m) {
                column(left, before)
                column(right, after)
            }
            HStack {
                Text(verbatim: summary).monospacedDigit()
                Spacer()
                if count > 0 {
                    Button {
                        select(next)
                        next = (next + 1) % count
                    } label: {
                        Text(verbatim: PanelStrings.compareJump(next + 1, count)).monospacedDigit()
                    }
                    .buttonStyle(.ember(.secondary, size: .small))
                    .keyboardShortcut("g", modifiers: .command)
                }
                Button(action: close) { Text(verbatim: PanelStrings.compareClose) }
                    .buttonStyle(.ember(.primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(EmberDesign.Spacing.l)
        .onExitCommand(perform: close)
    }

    private func column(_ heading: String, _ view: StreamTextView) -> some View {
        VStack(alignment: .leading, spacing: EmberDesign.Spacing.s) {
            Text(verbatim: heading)
                .font(EmberDesign.Typography.sectionHeader)
                .accessibilityHidden(true) // The text area repeats the heading for VoiceOver.
            EWell {
                HostedView(view: view).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
