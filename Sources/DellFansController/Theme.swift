import SwiftUI

enum Theme {
    static let contentWidth: CGFloat = 860
    static let cardCornerRadius: CGFloat = 10
    static let controlHeight: CGFloat = 28
    static let rowSpacing: CGFloat = 10
}

/// A macOS take on the original WinForms GroupBox: a titled bordered card with
/// the label sitting on the border.
struct GroupCard<Content: View>: View {
    let title: String
    private let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, 16)
            .padding(.top, 17)
            .padding(.bottom, 13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.9), lineWidth: 1)
            )
            .overlay(alignment: .topLeading) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .offset(x: 11, y: -7)
            }
    }
}

struct ResetButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        Color(red: 0.80, green: 0.36, blue: 0.36)
                            .opacity(configuration.isPressed ? 0.82 : 1)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct ToastView: View {
    let toast: ToastMessage

    private var icon: String {
        switch toast.style {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch toast.style {
        case .success: return .green
        case .info: return .accentColor
        case .error: return .red
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(tint)
            Text(toast.text)
                .font(.system(size: 12.5))
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            Capsule(style: .continuous)
                .fill(.regularMaterial)
                .overlay(Capsule(style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
        )
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
        .padding(.horizontal, 24)
    }
}
