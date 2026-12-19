import AppKit
import SwiftUI

struct ErrorSheet: View {
    let info: AppErrorInfo
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.orange)
                Text(info.title)
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
            }

            Text(info.message)
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)

            if !info.details.isEmpty {
                ScrollView {
                    Text(info.details)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .frame(height: 170)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor))
                )
            }

            HStack {
                Spacer()
                if !info.details.isEmpty {
                    Button("复制详情") {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        pasteboard.setString(info.details, forType: .string)
                    }
                }
                Button("确定") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500)
    }
}
