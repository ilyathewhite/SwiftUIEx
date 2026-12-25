//
//  CopyButton.swift
//
//  Created by Ilya Belenkiy on 9/25/22.
//

import SwiftUI

public protocol TransferableEx: Transferable {
    associatedtype Preview: Transferable
#if os(macOS)
    @MainActor
    var pasteboardItem: NSPasteboardItem { get }
#else
    @MainActor
    var itemProvider: NSItemProvider { get }
#endif
    @MainActor
    var exportPreview: SharePreview<Never, Preview> { get }
}

#if !os(macOS)
extension TransferableEx {
    @MainActor
    public var itemProvider: NSItemProvider {
        let provider = NSItemProvider()
        provider.register(self)
        return provider
    }
}
#endif

struct CopyFeedback {
    private(set) var expires = Date.distantPast

    mutating func show(at date: Date) {
        expires = date.addingTimeInterval(0.75)
    }

    func isVisible(at date: Date) -> Bool { date < expires }
}

public struct CopyButton<T: TransferableEx>: View {
    let value: T?

    // Only the uncontrolled button owns transient feedback for its own pasteboard writes.
    @State private var confirmation = CopyFeedback()
    private var feedback: Bool?
    private var copyAction: (() -> Void)?

    var icon: String {
        (feedback ?? confirmation.isVisible(at: .now)) ? "checkmark" : "square.on.square"
    }

    public init(_ value: T?) {
        self.value = value
    }

    /// A controlled button for features that own clipboard access and feedback lifetime.
    public init(_ value: T?, didCopy: Bool, action: @escaping () -> Void) {
        self.value = value
        self.feedback = didCopy
        self.copyAction = action
    }

    func copy() {
        if let copyAction {
            copyAction()
            return
        }
        guard let value else { return }
#if os(macOS)
        let pboard = NSPasteboard.general
        let item = value.pasteboardItem
        pboard.clearContents()
        guard pboard.writeObjects([item]) else {
            confirmation = CopyFeedback()
            return
        }
#else
        let pboard = UIPasteboard.general
        pboard.setItemProviders([value.itemProvider], localOnly: false, expirationDate: nil)
#endif
        confirmation.show(at: .now)
    }

    public var body: some View {
        Button(action: copy) {
            TimelineView(.explicit([confirmation.expires])) { _ in
                Image(systemName: icon)
                    .padding()
                    .contentShape(Rectangle())
            }
        }
        .disabled(value == nil)
        .buttonStyle(.borderless)
    }
}

#if DEBUG
private struct CopyButtonPreview: View {
    private struct Payload: TransferableEx {
        let text: String

        static var transferRepresentation: some TransferRepresentation {
            ProxyRepresentation(exporting: \.text)
        }

#if os(macOS)
        var pasteboardItem: NSPasteboardItem {
            let item = NSPasteboardItem()
            item.setString(text, forType: .string)
            return item
        }
#endif

        var exportPreview: SharePreview<Never, String> {
            SharePreview("Preview text", icon: text)
        }
    }

    var body: some View {
        HStack(spacing: 24) {
            VStack {
                Text("Copy text")
                CopyButton(Payload(text: "Hello from SwiftUIEx"))
            }
            VStack {
                Text("Unavailable")
                CopyButton<Payload>(nil)
            }
        }
        .padding()
    }
}

@available(iOS 17.0, tvOS 17.0, *)
#Preview("Copy Button", traits: .sizeThatFitsLayout) {
    CopyButtonPreview()
}
#endif
