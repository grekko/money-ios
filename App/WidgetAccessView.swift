import MoneyKit
import SwiftUI
import WidgetKit

/// Widget access (spec DW-11, GLOSSARY): the Widget token pasted from the Mac's clipboard into the shared Keychain.
/// Shows whether it is on this device, never its value. `PasteButton` reads the clipboard without iOS's prompt.
struct WidgetAccessView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var present = WidgetKeychain.token() != nil
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Lets the Due soon widget read Money. Copy the token from the Mac, then paste it here.")
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in paste(strings.joined(separator: "\n")) }
                    }
                    .labelStyle(.titleAndIcon)
                    .accessibilityLabel(Text("Paste widget access"))
                }
                Section {
                    // The words carry it; VoiceOver would read the cross as "Close".
                    let status = present ? String(localized: "Widget access is on this device")
                                         : String(localized: "No widget access on this device yet")
                    // One Text with the icon inline: a separate Image stays in the accessibility tree whatever it is
                    // told ("Close", "Selected": `tap "Close"` finds two elements), an inline one doesn't.
                    Text("\(Image(systemName: present ? "checkmark.circle" : "xmark.circle")) \(status)")
                        .accessibilityLabel(status)
                    if let message { Text(message).bold() }
                }
            }
            .navigationTitle(String(localized: "Widget access"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }

    private func paste(_ text: String) {
        let token = WidgetToken.parse(text)
        // Never the value: only how many lines arrived and whether they parsed.
        log.info("Widget access paste: \(text.split(whereSeparator: \.isNewline).count) lines, valid \(token != nil)")
        guard let token else {
            message = String(localized: "Copy the token from the Mac first")
            return
        }
        // The same words for now: new copy for this case needs the Main Operator's approval.
        guard WidgetKeychain.save(token) else {
            log.error("Widget access: the Keychain refused the write")
            message = String(localized: "Copy the token from the Mac first")
            return
        }
        UIPasteboard.general.items = []
        WidgetCenter.shared.reloadAllTimelines()
        present = WidgetKeychain.token() != nil
        message = String(localized: "Saved")
    }
}
