import AppKit
import PICore
import PIDesign

extension PanelController {
    /// A single native sheet keeps keyboard focus, accessibility and Escape
    /// handling separate from the prompt editor's shortcuts.
    func presentQuestionsIfNeeded() {
        guard isPresented, !session.questions.isEmpty, panel.attachedSheet == nil else { return }
        let run = session.state.runID
        let alert = NSAlert()
        alert.messageText = PanelStrings.questionsTitle
        alert.informativeText = PanelStrings.questionsHelp
        alert.addButton(withTitle: PanelStrings.questionsApply)
        alert.addButton(withTitle: PanelStrings.questionsSkip).keyEquivalent = "\u{1b}"
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = EmberDesign.Spacing.s
        let width = SettingsLayout.trailingControlWidth * 2
        let fields = session.questions.map { question in
            let label = NSTextField(wrappingLabelWithString: question)
            label.preferredMaxLayoutWidth = width
            let field = NSTextField(string: "")
            field.setAccessibilityLabel(question)
            for view in [label, field] {
                stack.addArrangedSubview(view)
                view.widthAnchor.constraint(equalToConstant: width).isActive = true
            }
            return field
        }
        stack.frame.size = stack.fittingSize
        alert.accessoryView = stack
        alert.window.initialFirstResponder = fields.first
        alert.beginSheetModal(for: panel) { [weak self] result in
            guard let self, self.session.state.runID == run else { return }
            self.session.resolveQuestions(result == .alertFirstButtonReturn ? fields.map(\.stringValue) : [])
        }
    }
}
