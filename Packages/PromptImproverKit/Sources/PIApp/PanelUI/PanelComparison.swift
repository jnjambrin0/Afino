import Foundation
import PICore
import PIPrompts

/// A snapshot made only when the user asks to compare. Version numbers in
/// the sheet refer to the same positions as the panel's version stepper.
struct PanelComparison {
    let before, after: String
    let beforeTitle, afterTitle: String
    let beforeCount, afterCount: Int
    let missingRanges: [NSRange]
    var difference: Int { afterCount - beforeCount }
    var relativeChange: Double? { beforeCount == 0 ? nil : Double(difference) / Double(beforeCount) }

    static func hasReviewableFailure(_ state: SessionState) -> Bool {
        switch state.phase {
        case .failed(.changedSource), .failed(.changedFacts): !state.liveText.isEmpty
        default: false
        }
    }

    init?(_ state: SessionState) {
        let parent: Int?
        if state.phase == .result, let shown = state.shown {
            parent = shown.parentIndex.flatMap { (0..<state.shownVersion).contains($0) ? $0 : nil }
            afterTitle = PanelStrings.compareVersion(state.shownVersion + 1)
        } else if Self.hasReviewableFailure(state) {
            // A rejected rewrite never becomes a version. The version that
            // was being edited is still selected, even on an earlier branch.
            parent = state.shown == nil ? nil : state.shownVersion
            afterTitle = PanelStrings.compareReview
        } else {
            return nil
        }
        if let parent {
            before = state.versions[parent].text
            beforeTitle = PanelStrings.compareVersion(parent + 1)
        } else {
            guard let draft = state.origin else { return nil }
            before = draft
            beforeTitle = PanelStrings.compareOriginal
        }
        after = state.displayedText
        missingRanges = state.phase == .failed(.changedFacts)
            ? RevisionIntegrity.missingRanges(previous: before, shortened: after) : []
        beforeCount = PromptRevision.words(before).count
        afterCount = PromptRevision.words(after).count
    }

    var summary: String {
        let words = PanelStrings.compareWords(difference, signed: true)
        guard let relativeChange else { return words }
        let change = relativeChange.formatted(.percent.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false)))
        return "\(words) · \(change)"
    }
}
