//
//  StyledTextField.swift
//
//  Created by Ilya Belenkiy on 8/11/23.
//

import SwiftUI
#if os(iOS)
public typealias OSFont = UIFont
#else
public typealias OSFont = NSFont
#endif

#if os(iOS)

public struct StyledTextField: UIViewRepresentable {
    @Binding var text: String
    let configure: (UITextField) -> Void
    let formatter: Formatter?
    let onBeginEditing: () -> Void

    // Returns the value represented by the input string. If the formatter cannot create a value from the input,
    // the callback is called with nil.
    let getValue: ((AnyObject?) -> Void)?

    @Environment(\.foregroundColor) var foregroundColor

    public class Coordinator: NSObject, UITextFieldDelegate {
        var parent: StyledTextField

        init(parent: StyledTextField) {
            self.parent = parent
        }

        public func textFieldDidBeginEditing(_ textField: UITextField) {
            parent.onBeginEditing()
        }

        public func textFieldShouldClear(_ textField: UITextField) -> Bool {
            parent.text.removeAll()
            return true
        }

        public func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            let text = textField.text ?? ""
            guard let strRange = Range(range, in: text) else { return false }
            let newText = text.replacingCharacters(in: strRange, with: string)
            if let formatter = parent.formatter {
                var replacementText: NSString?
                if !formatter.isPartialStringValid(newText, newEditingString: &replacementText, errorDescription: nil) {
                    if let replacementText {
                        textField.text = replacementText as String
                        parent.text = replacementText as String
                    }
                    return false
                }
            }
            parent.text = newText
            return true
        }

        public func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            guard let formatter = parent.formatter else {
                parent.getValue?(textField.text as? NSString)
                return true
            }
            if let text = textField.text, let getValue = parent.getValue {
                var value: AnyObject? = nil
                formatter.getObjectValue(&value, for: text, errorDescription: nil)
                if let value, !(value is NSNull) {
                    getValue(value)
                    return true
                }
                else {
                    getValue(nil)
                    return false
                }
            }
            else {
                return true
            }
        }
    }

    public init(
        text: Binding<String>,
        formatter: Formatter? = nil,
        getValue: ((AnyObject?) -> Void)? = nil,
        onBeginEditing: @escaping () -> Void = {},
        configure: @escaping (UITextField) -> Void
    ) {
        self._text = text
        self.formatter = formatter
        self.getValue = getValue
        self.onBeginEditing = onBeginEditing
        self.configure = configure
    }

    public func makeCoordinator() -> Coordinator {
        .init(parent: self)
    }

    public func makeUIView(context: Context) -> UITextField {
        let textField = UITextField()

        // default settings
        textField.delegate = context.coordinator
        textField.setContentHuggingPriority(.defaultHigh, for: .vertical)
        textField.clearButtonMode = .whileEditing

        configure(textField)

        return textField
    }

    public func updateUIView(_ textField: UITextField, context: Context) {
        context.coordinator.parent = self
        if textField.text != text {
            textField.text = text
        }
        textField.textColor = .init(foregroundColor)
    }
}

#else

public struct StyledTextField: NSViewRepresentable {
    @Binding var text: String
    let configure: (NSTextField) -> Void
    let formatter: Formatter?
    let commitOnEndEditing: Bool
    let onBeginEditing: () -> Void

    // Returns the value represented by the input string. If the formatter cannot create a value from the input,
    // the callback is called with nil.
    let getValue: ((AnyObject?) -> Void)?

    @Environment(\.foregroundColor) var foregroundColor

    public class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: StyledTextField
        private var committedText: String?

        init(parent: StyledTextField) {
            self.parent = parent
        }

        public func controlTextDidBeginEditing(_ obj: Notification) {
            committedText = nil
            parent.onBeginEditing()
        }

        public func controlTextDidChange(_ obj: Notification) {
            guard let fieldEditor = obj.userInfo?["NSFieldEditor"] as? NSTextView else { return }
            committedText = nil
            let text = fieldEditor.string
            if let formatter = parent.formatter, !fieldEditor.hasMarkedText() {
                var replacementText: NSString?
                if !formatter.isPartialStringValid(text, newEditingString: &replacementText, errorDescription: nil) {
                    let replacement = replacementText as String? ?? parent.text
                    if replacement != text {
                        let caret = min(fieldEditor.selectedRange().location, replacement.utf16.count)
                        fieldEditor.string = replacement
                        fieldEditor.setSelectedRange(NSRange(location: caret, length: 0))
                    }
                }
            }
            parent.text = fieldEditor.string
        }

        public func control(_ control: NSControl, textShouldEndEditing fieldEditor: NSText) -> Bool {
            if parent.commitOnEndEditing {
                commit(fieldEditor)
            }
            return true
        }

        @MainActor
        private func commit(_ fieldEditor: NSText) {
            guard let getValue = parent.getValue else { return }

            // Return commits before ending editing. The resulting focus change can ask
            // to end editing again; avoid publishing the same submission twice, even if the callback reenters.
            guard committedText != fieldEditor.string else { return }
            committedText = fieldEditor.string

            if let formatter = parent.formatter {
                var value: AnyObject? = nil
                formatter.getObjectValue(&value, for: fieldEditor.string, errorDescription: nil)
                if let value, !(value is NSNull) {
                    getValue(value)
                }
                else {
                    getValue(nil)
                }
            }
            else {
                getValue(fieldEditor.string as NSString)
            }
        }

        public func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            switch commandSelector {
            case #selector(NSStandardKeyBindingResponding.cancelOperation(_:)):
                if textView.string.isEmpty {
                    control.endEditing(textView)
                }
                else {
                    parent.text = ""
                    textView.string = ""
                }
                return true
            case #selector(NSStandardKeyBindingResponding.insertNewline(_:)):
                // Return is a new submission even when refocusing did not begin a text edit.
                committedText = nil
                commit(textView)
                control.endEditing(textView)
                return true
            default:
                return false
            }
        }
    }

    public init(
        text: Binding<String>,
        formatter: Formatter? = nil,
        getValue: ((AnyObject?) -> Void)? = nil,
        // Return always commits. Disable this for fields that submit actions rather than edit a value.
        commitOnEndEditing: Bool = true,
        onBeginEditing: @escaping () -> Void = {},
        configure: @escaping (NSTextField) -> Void
    ) {
        self._text = text
        self.formatter = formatter
        self.getValue = getValue
        self.commitOnEndEditing = commitOnEndEditing
        self.onBeginEditing = onBeginEditing
        self.configure = configure
    }

    public func makeCoordinator() -> Coordinator {
        .init(parent: self)
    }

    public func makeNSView(context: Context) -> NSTextField {
        let textField = NSTextField()

        // default settings
        textField.delegate = context.coordinator
        textField.setContentHuggingPriority(.defaultHigh, for: .vertical)

        configure(textField)

        return textField
    }

    public func updateNSView(_ textField: NSTextField, context: Context) {
        context.coordinator.parent = self
        if textField.stringValue != text {
            textField.stringValue = text
        }
        textField.textColor = .init(foregroundColor)
    }
}

#endif

#if DEBUG
private struct StyledTextFieldPreview: View {
    @State private var text = "Editable text"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Styled native text field").font(.headline)
            StyledTextField(text: $text) { field in
#if os(iOS)
                field.placeholder = "Enter text"
                field.borderStyle = .roundedRect
#else
                field.placeholderString = "Enter text"
                field.isBezeled = true
#endif
            }
            .environment(\.foregroundColor, .blue)
            .frame(height: 32)
            Text("Value: \(text)").font(.caption)
        }
        .padding()
        .frame(width: 300)
    }
}

@available(iOS 17.0, tvOS 17.0, *)
#Preview("Styled Text Field", traits: .sizeThatFitsLayout) {
    StyledTextFieldPreview()
}
#endif
