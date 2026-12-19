import AppKit
import DellFanCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case host
        case user
        case password
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(spacing: 14) {
                idracCard
                allFansCard
                ForEach(0..<SpeedState.fanCount, id: \.self) { index in
                    fanCard(index)
                }
                modeRow
                statesCard
            }
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(minWidth: 900, minHeight: 640)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.toast?.id)
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .error(let info):
                    ErrorSheet(info: info)
                case .about:
                    AboutView()
                        .environmentObject(model)
                }
            }
        }
    }

    // MARK: iDRAC

    private var idracCard: some View {
        GroupCard("iDRAC 连接") {
            HStack(spacing: 10) {
                fieldLabel("IP 地址")
                TextField("IP 地址", text: $model.host)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(width: 118, height: 24)
                    .focused($focusedField, equals: .host)
                    .help("iDRAC 的 IP 地址或主机名")

                fieldLabel("用户名")
                TextField("用户名", text: $model.user)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .frame(width: 96, height: 24)
                    .focused($focusedField, equals: .user)

                fieldLabel("密码")
                SecureField("密码", text: $model.password)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .frame(width: 106, height: 24)
                    .focused($focusedField, equals: .password)

                Spacer(minLength: 6)

                Button("打开 iDRAC 网页控制台") {
                    model.openIDRAC()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .font(.system(size: 12))
                .lineLimit(1)
                .frame(width: 192, height: 26)
                .help("在浏览器中打开 iDRAC 网页控制台")

                Button("关于") {
                    model.openAbout()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .font(.system(size: 12))
                .frame(width: 64, height: 26)
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .fixedSize()
    }

    // MARK: All fans

    private var allFansCard: some View {
        GroupCard("全部风扇转速控制（%）") {
            HStack(spacing: 12) {
                TickSlider(
                    value: Binding(
                        get: { model.speeds.all },
                        set: { model.setAllSpeed($0) }
                    ),
                    range: SpeedState.minimum...SpeedState.maximum,
                    step: SpeedState.step
                )
                .frame(minWidth: 260, maxWidth: .infinity)
                .help("把全部风扇设为相同转速")

                NumberSpinner(
                    value: Binding(
                        get: { model.speeds.all },
                        set: { model.setAllSpeed($0) }
                    ),
                    range: SpeedState.minimum...SpeedState.maximum,
                    step: SpeedState.step
                )
                .frame(width: 74)

                Button("设置全部风扇转速") {
                    model.applyAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .font(.system(size: 12))
                .frame(width: 150, height: 28)
                .disabled(model.isApplying)

                Button("恢复自动模式") {
                    model.resetToAuto()
                }
                .buttonStyle(ResetButtonStyle())
                .font(.system(size: 12))
                .frame(width: 150, height: 28)
                .disabled(model.isApplying)
                .opacity(model.isApplying ? 0.55 : 1)
                .help("把风扇控制权交还给 iDRAC")
            }
        }
    }

    // MARK: Individual fans

    private func fanCard(_ index: Int) -> some View {
        GroupCard("风扇 \(index + 1) 转速控制（%）") {
            HStack(spacing: 12) {
                TickSlider(
                    value: Binding(
                        get: { model.speeds.fans[index] },
                        set: { model.setFanSpeed(index, $0) }
                    ),
                    range: SpeedState.minimum...SpeedState.maximum,
                    step: SpeedState.step
                )
                .frame(minWidth: 260, maxWidth: .infinity)

                NumberSpinner(
                    value: Binding(
                        get: { model.speeds.fans[index] },
                        set: { model.setFanSpeed(index, $0) }
                    ),
                    range: SpeedState.minimum...SpeedState.maximum,
                    step: SpeedState.step
                )
                .frame(width: 74)

                Button("设置风扇 \(index + 1) 转速") {
                    model.applyFan(index)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .font(.system(size: 12))
                .frame(width: 150, height: 28)
                .disabled(model.isApplying)
            }
        }
    }

    // MARK: Presets

    private var modeRow: some View {
        HStack(spacing: 10) {
            ForEach(FanMode.all) { mode in
                Button {
                    model.applyMode(mode)
                } label: {
                    Text(mode.title)
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .disabled(model.isApplying)
                .help("将各风扇设为 " + mode.speeds.map { "\($0)%" }.joined(separator: "、"))
            }
        }
        .padding(.horizontal, 2)
    }

    // MARK: States

    private var statesCard: some View {
        GroupCard("传感器状态") {
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Button("立即刷新") {
                        model.refreshSensors()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .font(.system(size: 12))
                    .frame(width: 110, height: 26)
                    .disabled(model.isFetching)

                    if model.isFetching {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .frame(width: 150)
                        Text("正在读取传感器…")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                ZStack {
                    SensorTableView(rows: model.sensors)

                    if model.sensors.isEmpty {
                        emptyState
                    }
                }
                .frame(height: 330)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.9), lineWidth: 1)
                )
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 7) {
            if model.isFetching {
                ProgressView()
                    .controlSize(.small)
                Text("正在读取传感器…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "thermometer.medium")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(.tertiary)
                Text("暂无传感器数据")
                    .font(.system(size: 13, weight: .medium))
                Text("点击“立即刷新”读取温度、风扇、电压和电流。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor))
        .allowsHitTesting(false)
    }

    private var statusText: String {
        guard let lastUpdated = model.lastUpdated else {
            return "尚未刷新"
        }
        let time = Self.timeFormatter.string(from: lastUpdated)
        let count = model.sensors.count
        return "已更新 \(time) · \(count) 个传感器"
    }
}
