#if os(macOS) || os(iOS)
import SwiftUI
import SwiftUIEx
import Testing

@MainActor
struct StyledTextFieldBindingTests {
    private final class Drafts: ObservableObject {
        @Published var first = "A"
        @Published var second = "B"
        @Published var editingSecond = false
        var commits: [String] = []
#if os(iOS)
        weak var field: UITextField?
#else
        weak var field: NSTextField?
#endif
    }

    private struct Editor: View {
        @ObservedObject var drafts: Drafts

        var body: some View {
            let second = drafts.editingSecond
            StyledTextField(
                text: second ? $drafts.second : $drafts.first,
                getValue: { drafts.commits.append((second ? "second " : "first ") + ($0 as? String ?? "")) }
            ) { field in
                drafts.field = field
            }
        }
    }

    @Test
    func editingAfterSelectionChangesUsesTheNewBindingAndCommitHandler() async throws {
        let drafts = Drafts()
        let editor = Editor(drafts: drafts)
#if os(iOS)
        let host = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 60))
        host.rootViewController = UIHostingController(rootView: editor)
        host.isHidden = false
        defer { host.isHidden = true }
        host.layoutIfNeeded()
#else
        let host = NSHostingView(rootView: editor)
        host.frame = CGRect(x: 0, y: 0, width: 300, height: 60)
        host.layoutSubtreeIfNeeded()
#endif
        defer { withExtendedLifetime(host) {} }
        let field = try #require(drafts.field)
        drafts.editingSecond = true
#if os(iOS)
        for _ in 0..<100 where field.text != "B" {
            host.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(field.text == "B")
        let delegate = try #require(field.delegate)
        _ = delegate.textField?(field, shouldChangeCharactersIn: NSRange(location: 1, length: 0), replacementString: "x")
        field.text = "Bx"
        _ = delegate.textFieldShouldReturn?(field)
#else
        for _ in 0..<100 where field.stringValue != "B" {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(field.stringValue == "B")
        let delegate = try #require(field.delegate)
        let fieldEditor = NSTextView()
        fieldEditor.string = "Bx"
        delegate.controlTextDidChange?(.init(
            name: NSControl.textDidChangeNotification, object: field, userInfo: ["NSFieldEditor": fieldEditor]
        ))
        _ = delegate.control?(field, textShouldEndEditing: fieldEditor)
#endif
        #expect(drafts.first == "A")
        #expect(drafts.second == "Bx")
        #expect(drafts.commits == ["second Bx"])
    }
}
#endif
