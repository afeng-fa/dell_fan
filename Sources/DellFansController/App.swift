import AppKit
import DellFanCore
import SwiftUI

@main
@MainActor
struct DellFansControllerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("Dell 风扇转速控制器（版本 1.0.2 · 2023）", id: "main") {
            ContentView()
                .environmentObject(model)
        }
        .defaultSize(width: 940, height: 1080)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("关于 Dell 风扇转速控制器") {
                    model.openAbout()
                }
            }

            CommandMenu("服务器") {
                Button("刷新传感器") {
                    model.refreshSensors()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.isFetching)

                Button("设置全部风扇") {
                    model.applyAll()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(model.isApplying)

                Button("恢复自动模式") {
                    model.resetToAuto()
                }
                .disabled(model.isApplying)

                Divider()

                Button("打开 iDRAC 网页控制台") {
                    model.openIDRAC()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Divider()

                Button("在访达中显示配置文件") {
                    model.revealConfig()
                }

                Button("在访达中显示日志文件") {
                    model.revealLog()
                }

                Button("打开原项目主页") {
                    model.openProject()
                }
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let options = LaunchOptions()
        switch options.appearance {
        case "light":
            NSApp.appearance = NSAppearance(named: .aqua)
        case "dark":
            NSApp.appearance = NSAppearance(named: .darkAqua)
        default:
            break
        }
        FileLogger(url: options.appPaths.logFile).log(
            "应用启动完成 参数=\(CommandLine.arguments.joined(separator: " ")) 窗口数=\(NSApp.windows.count)"
        )

        // Development helper: render the window to a PNG without requiring
        // Screen Recording permission. Used by the visual regression check.
        if let path = options.snapshotPath ?? ProcessInfo.processInfo.environment["DFC_SNAPSHOT"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                var debug = "windows=\(NSApp.windows.count)\n"
                for window in NSApp.windows {
                    debug += "  window=\(window.className) title=\(window.title) visible=\(window.isVisible) frame=\(window.frame) content=\(String(describing: window.contentView?.bounds))\n"
                }
                let candidate = NSApp.keyWindow ?? NSApp.windows.first(where: { $0.contentView != nil })
                if let window = candidate, window.contentView != nil {
                    window.makeKeyAndOrderFront(nil)
                    window.contentView?.layoutSubtreeIfNeeded()
                    if let view = window.contentView,
                       let representation = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                        view.cacheDisplay(in: view.bounds, to: representation)
                        if let data = representation.representation(using: .png, properties: [:]) {
                            let writeResult: Void? = try? data.write(to: URL(fileURLWithPath: path))
                            debug += "png=\(data.count) write=\(String(describing: writeResult))\n"
                        } else {
                            debug += "no representation data\n"
                        }
                    } else {
                        debug += "no bitmap rep\n"
                    }
                } else {
                    debug += "no window with contentView\n"
                }
                try? debug.write(toFile: path + ".txt", atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
