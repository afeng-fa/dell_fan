import SwiftUI

/// A NumericUpDown-style control: editable number plus small increment and
/// decrement arrows. Values are clamped to the supported range.
struct NumberSpinner: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    @State private var text: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12, design: .monospaced))
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .onSubmit { commit() }
                .onChange(of: text) { newText in
                    if let parsed = Int(newText.trimmingCharacters(in: .whitespaces)),
                       range.contains(parsed),
                       parsed != value {
                        value = parsed
                    }
                }
                .onChange(of: isFocused) { focused in
                    if !focused {
                        commit()
                    }
                }

            VStack(spacing: 0) {
                spinnerButton("chevron.up", enabled: value < range.upperBound) {
                    adjust(by: step)
                }
                spinnerButton("chevron.down", enabled: value > range.lowerBound) {
                    adjust(by: -step)
                }
            }
            .frame(width: 15)
        }
        .padding(.leading, 6)
        .padding(.trailing, 2)
        .frame(height: 24)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(
                    isFocused ? Color.accentColor : Color(nsColor: .separatorColor),
                    lineWidth: isFocused ? 1.5 : 1
                )
        )
        .onAppear { text = String(value) }
        .onChange(of: value) { newValue in
            if !isFocused {
                text = String(newValue)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("风扇转速百分比")
    }

    private func spinnerButton(
        _ symbol: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(enabled ? Color.secondary : Color.secondary.opacity(0.3))
                .frame(width: 15, height: 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func adjust(by delta: Int) {
        let newValue = min(max(value + delta, range.lowerBound), range.upperBound)
        value = newValue
        text = String(newValue)
    }

    private func commit() {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if let parsed = Int(trimmed) {
            let clamped = min(max(parsed, range.lowerBound), range.upperBound)
            value = clamped
            text = String(clamped)
        } else {
            text = String(value)
        }
    }
}
