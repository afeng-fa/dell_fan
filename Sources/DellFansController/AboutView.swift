import AppKit
import SwiftUI

struct AboutView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 12) {
            appIcon
                .frame(width: 92, height: 92)

            Text("Dell 风扇转速控制器")
                .font(.system(size: 19, weight: .semibold))

            Text("版本 1.0.2（2023）· macOS")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Text("Windows 原版的 macOS 原生移植版，原作者 zzccchen，前身为 cw1997 与 jiafeng5513 的版本。")
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Divider()
                .padding(.vertical, 2)

            VStack(alignment: .leading, spacing: 7) {
                Link(destination: URL(string: "https://github.com/zzccchen/DellEmcFansController")!) {
                    Label("原项目 GitHub 页面", systemImage: "arrow.up.right.square")
                }
                Link(destination: URL(string: "https://zhuanlan.zhihu.com/p/157796567")!) {
                    Label("Dell 服务器风扇控制指南", systemImage: "book")
                }
                Label("内置 ipmitool 1.8.19（BSD 许可证）", systemImage: "terminal")
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 12))
            .frame(maxWidth: .infinity, alignment: .leading)

            Text("Dell、iDRAC 是 Dell 公司的商标。本工具为独立、非官方项目。")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("关闭") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 430)
    }

    @ViewBuilder
    private var appIcon: some View {
        if let icon = NSApplication.shared.applicationIconImage {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
        } else {
            Image(systemName: "fanblades")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
        }
    }
}
