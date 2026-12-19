# Dell 风扇转速控制器 · macOS 原生版

通过 IPMI 调整 Dell 服务器（iDRAC）风扇转速的 macOS 原生工具。内置 `ipmitool`，**不需要 Wine、.NET 或 Windows 虚拟机**。

> 截图中的传感器名称、单位和数值为演示数据，不是真实服务器读数。这些内容由服务器返回，保持原文。

## 来源与出处

本项目**不是**从原项目直接编译出的可执行文件，而是**参照下列仓库重新编写、重新编译并打包**的 macOS 原生实现：

| 项目 | 说明 |
|---|---|
| 上游仓库 | [zzccchen/DellEmcFansController](https://github.com/zzccchen/DellEmcFansController) |
| 参照提交 | [`688e3c1`](https://github.com/zzccchen/DellEmcFansController/commit/688e3c16499a6b87b73ad68471541e4e922e2443)（2024-02-28，`master` 分支 HEAD） |
| 上游版本 | V1.0.2（2023） |
| 上游技术栈 | C# WinForms（.NET Framework 4.5）+ 捆绑 `ipmitool.exe` |
| 上游许可证 | Apache License 2.0 |
| 本仓库技术栈 | Swift 5.9 + SwiftUI/AppKit，最低 macOS 13，Apple Silicon |
| 上游作者 | zzccchen（fork 自 cw1997 与 jiafeng5513 的版本） |

**具体关系：**

- 上游的 C# 源码（`FormMain.cs`、`FormMain.Designer.cs`、`IniHelper.cs`）被**逐控件比对**，用 SwiftUI/AppKit 重新实现，不是移植二进制。
- 风扇指令、预设转速、默认值、`config.ini` 键名、传感器过滤规则均与上游 `688e3c1` 提交**逐字节一致**（详见下文“风扇控制原理”）。
- 本仓库**不含上游任何源码文件**，也不含上游编译产物；上游 `dell.ico` 被重新生成为 macOS 图标。
- 内置的 `ipmitool 1.8.19` 由 ipmitool 官方源码**独立编译**（arm64），并非取自上游捆绑的 Windows `ipmitool.exe`。
- 差异明细见下文“与 Windows 原版的差异”。

![浅色模式](docs/screenshot-light.png)

## 功能特性

- **与 Windows 原版相同的操作逻辑**
  - iDRAC 地址 / 用户名 / 密码
  - 全部风扇统一调速（10%–100%，步进 5%）
  - 6 路风扇独立调速
  - 5 个预设模式：静音、单节点（左/右）、双节点（节能/125W）
  - 一键恢复 iDRAC 自动风扇控制
  - 温度 / 风扇转速 / 电压 / 电流传感器表格，8 列全中文表头
- **原生 macOS 体验**
  - Apple Silicon（arm64）原生可执行文件，启动快、滚动流畅
  - 所有 IPMI 调用在后台执行，界面不会卡死
  - 浅色 / 深色模式自适应
  - 原生传感器表格（NSTableView），支持列宽调整和滚动
  - 成功操作显示轻量提示；连接/认证失败显示可复制的详细错误
- **开箱即用**
  - 内置 `ipmitool 1.8.19` 和 OpenSSL `libcrypto`，无需 `brew install`
  - 自动加载/保存 `config.ini`，保留原版的 `[ipmi]` 格式
  - 日志文件、超时保护、配置/日志的访达快捷入口
- **更安全的命令执行**
  - 密码通过 `IPMI_PASSWORD` 环境变量传给 ipmitool，不出现在 `ps` 的命令行参数中
  - 不使用 shell 拼接，IP/用户名不会造成命令注入
  - `config.ini` 以 `0600` 权限保存，目录为 `0700`

![深色模式](docs/screenshot-dark.png)

## 系统要求

- macOS 13 Ventura 或更高版本
- **Apple Silicon（arm64）**。当前发布包未包含 Intel x86_64 的 ipmitool，因此 Intel Mac 暂不支持；构建脚本在非 arm64 机器上会直接拒绝构建。如确有需要，可自行编译 x86_64 版 ipmitool 后替换 `Resources/bin/ipmitool`。
- 一台启用了 **IPMI 网络访问（IPMI over LAN）** 的 Dell 服务器 / iDRAC
- 具有管理员权限的 iDRAC 账号
- Mac 与 iDRAC 网络互通（UDP 623；如使用 VLAN、VPN、防火墙，请放行）

> 经测试的构建环境：macOS 27、Xcode 27、Swift 6.4。应用本身的最低部署目标是 macOS 13.0。

## 安装

1. 下载并解压 `Dell-Fans-Speed-Controller-1.0.2-macOS-arm64.zip`（压缩包名为 ASCII，因为 GitHub Release 附件只接受 ASCII 文件名；解压后 App 名称仍是中文）。
2. 将 `Dell 风扇转速控制器.app` 拖入“应用程序”文件夹。
3. 首次启动时 **右键点击 App → 打开**（或“系统设置 → 隐私与安全性 → 仍要打开”）。  
   本应用使用 ad-hoc 本地签名，未经过 Apple 公证，直接双击可能被 Gatekeeper 拦截。
4. 如果从网络下载后提示“已损坏”，执行：

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Dell 风扇转速控制器.app"
   open "/Applications/Dell 风扇转速控制器.app"
   ```

5. 首次连接 iDRAC 时，macOS 可能询问“本地网络”权限；请选择允许。

## 使用

1. 在 **iDRAC 连接** 区域填写：
   - **IP 地址**：iDRAC 的 IP 或主机名
   - **用户名**：iDRAC 用户名
   - **密码**：iDRAC 密码
   - 默认值与原版一致：`192.168.1.100` / `root` / `calvin`
2. 点击 **立即刷新** 读取传感器。表格只显示名称或单位中包含 `Temp`、`RPM`、`Voltage`、`Current` 的行（与原版过滤规则一致）。
3. 拖动 **全部风扇转速控制** 滑块或输入数值，点击 **设置全部风扇转速** 统一设置全部风扇。
4. 在 **风扇 1…风扇 6** 区域单独调节每一路风扇，点击对应的 **设置风扇 N 转速**。
5. 也可以直接点击底部的预设模式按钮，一次设置六路风扇。
6. 点击 **恢复自动模式** 把风扇控制权交还给 iDRAC。
7. 点击 **打开 iDRAC 网页控制台** 打开 `http://<iDRAC>` 管理页面。

修改 IP / 用户 / 密码后会自动保存（约 0.5 秒防抖）；应用退出前也会保存。

### 预设模式

| 按钮 | 风扇 1 | 风扇 2 | 风扇 3 | 风扇 4 | 风扇 5 | 风扇 6 |
|---|---:|---:|---:|---:|---:|---:|
| 静音模式 | 15 | 15 | 15 | 15 | 15 | 15 |
| 单节点模式（左） | 25 | 40 | 30 | 25 | 20 | 20 |
| 单节点模式（右） | 20 | 20 | 25 | 30 | 40 | 25 |
| 双节点模式（节能） | 15 | 23 | 20 | 20 | 23 | 15 |
| 双节点模式（125W） | 25 | 40 | 30 | 30 | 40 | 25 |

与原版一致：应用预设只会改变六路风扇的滑杆/数值，不会改变顶部“全部风扇”的当前数值。

## 风扇控制原理

应用通过局域网上的 IPMI 2.0（`lanplus`）调用 Dell OEM 命令：

| 操作 | ipmitool raw 命令 |
|---|---|
| 关闭自动风扇控制 | `raw 0x30 0x30 0x01 0x00` |
| 全部风扇设为 N% | `raw 0x30 0x30 0x02 0xff 0xNN` |
| 风扇 1 … 风扇 6 设为 N% | `raw 0x30 0x30 0x02 0x00…0x05 0xNN` |
| 恢复自动模式 | `raw 0x30 0x30 0x01 0x01` |
| 读取传感器 | `sensor` |

其中 `0xNN` 是 10–100 的十六进制值（例如 20% = `0x14`）。这些字节序列与 Windows 原版完全相同。

> 预设模式在原版中会为每个风扇分别执行一次“关闭自动 + 设置风扇”（共 12 次 ipmitool 调用）。本移植版改为“关闭一次自动 + 设置六路风扇”（共 7 次调用），最终风扇状态完全一致，但速度更快。

## 配置文件与日志

### 配置

```text
~/Library/Application Support/Dell Fans Controller/config.ini
```

内容示例：

```ini
[ipmi]
ip=192.168.1.100
user=root
password=calvin
```

- 密码以**明文**保存在该文件中（与原版相同），请确保个人 Mac 账号安全；文件权限为 `0600`。
- 可选的 `ipmitool=/path/to/ipmitool` 键可以覆盖内置工具，但应用不会主动写入这个键。
- 首次启动时会尝试从以下位置导入旧配置（仅当目标 config 不存在时）：
  - `Dell 风扇转速控制器.app` 所在目录的 `config.ini`
  - 当前工作目录的 `config.ini`
- 菜单 **服务器 → 在访达中显示配置文件** 可直接定位配置文件。

### 日志

```text
~/Library/Logs/DellFansController.log
```

- 记录每次 ipmitool 的耗时、退出码和错误输出；不记录密码。
- 超过约 1 MB 时自动轮转为 `DellFansController.log.1`。
- 菜单 **服务器 → 在访达中显示日志文件** 可打开日志目录。

## 故障排查

| 现象 | 排查方向 |
|---|---|
| **无法连接** | 确认 iDRAC 已启用 IPMI 网络访问；确认 Mac 能访问 iDRAC 的 UDP 623；检查 VLAN/VPN/防火墙；尝试 `ping`/浏览器打开 iDRAC。 |
| **登录失败** | 用户名或密码错误；账号被锁定；账号权限不足（需要管理员权限）。 |
| **连接超时** | iDRAC 网络不通或响应太慢；确认没有其他程序占用/刷新 BMC；检查网线、路由和 iDRAC 状态。 |
| **密码过长** | IPMI 2.0 密码最多 20 字节，请缩短密码或换一个账号。 |
| **传感器表格为空** | 传感器名称中没有 `Temp`/`RPM`/`Voltage`/`Current`；或 iDRAC 返回失败。查看日志中的 ipmitool 输出。 |
| **设置成功但风扇转速不变** | 部分 Dell 机型/BIOS 会覆盖手动转速；确认是 12G 及以后支持 `0x30 0x30` 的机型；检查 iDRAC 散热配置；可先恢复自动模式再重新设置。 |
| **应用无法打开** | 右键 → 打开；或执行上面的 `xattr` 命令；本应用未公证。 |
| **端口 623 不通** | 某些网络禁用 IPMI；需要在 iDRAC 所在网段操作，或调整防火墙/VPN 策略。 |

如果问题持续，请把 `~/Library/Logs/DellFansController.log` 中对应时间的记录（自动隐去密码）和错误弹窗中的“复制详情”内容一起反馈。

## 从源码构建

### 环境

- macOS 13+（建议最新 macOS）
- Xcode / Command Line Tools（Swift 5.9+）
- 无需 Homebrew，无需联网下载依赖

### 构建 App

```bash
git clone https://github.com/afeng-fa/dell_fan.git
cd dell_fan
./scripts/build_app.sh
open "dist/Dell 风扇转速控制器.app"
```

构建产物在 `dist/`（已被 `.gitignore` 忽略）：

- `Dell 风扇转速控制器.app`
- `Dell-Fans-Speed-Controller-1.0.2-macOS-arm64.zip`

构建脚本会：

1. 用 SwiftPM 编译 release 版本；
2. 组装 `.app`（Info.plist、图标、内置 ipmitool + libcrypto）；
3. ad-hoc 签名；
4. 生成上述 zip 压缩包。

如果只想直接运行开发版：

```bash
./scripts/run.sh
```

### 运行测试

```bash
swift test
```

当前包含 50 个测试，覆盖：

- IPMI 原始命令字节和参数（reset / disable / all / 6 路 zone / sensor）
- `ipmitool sensor` 输出解析和原版列映射
- SpeedState 同步逻辑（全部 ↔ 单路、预设不改 All）
- INI 读写、UTF-16 兼容、配置权限、旧配置导入
- ipmitool 子进程：stdout/stderr、退出码、密码环境变量、超时、启动失败
- 高层的“关闭自动 + 设置风扇”调用顺序和错误传播
- 工具查找优先级（环境变量 / 配置 / 内置 / Homebrew / PATH）

> 在受限沙箱环境中，SwiftPM 可能需要加 `--disable-sandbox`，并设置 `CLANG_MODULE_CACHE_PATH`。普通终端不需要。

### 目录结构

```text
.
├── Package.swift
├── Sources/
│   ├── DellFanCore/             # 可测试的核心逻辑
│   │   ├── Models.swift         # 凭据、SpeedState、预设、错误
│   │   ├── IPMICommand.swift    # 原始命令构造
│   │   ├── IPMIService.swift    # 高层操作
│   │   ├── IPMIToolRunner.swift # 子进程、超时、输出捕获
│   │   ├── SensorParser.swift   # sensor 输出解析
│   │   ├── INI.swift            # 大小写不敏感 INI 读写
│   │   ├── ConfigStore.swift    # 配置路径与权限
│   │   ├── ToolLocator.swift    # 查找 ipmitool
│   │   ├── AppPaths.swift       # App Support / Logs 路径
│   │   └── Logger.swift         # 文件日志
│   └── DellFansController/      # SwiftUI/AppKit 界面
│       ├── App.swift            # @main、菜单、窗口
│       ├── AppModel.swift       # UI 状态、异步操作、错误提示
│       ├── ContentView.swift    # 主界面布局
│       ├── TickSlider.swift     # 带刻度的滑杆
│       ├── NumberSpinner.swift  # NumericUpDown 风格控件
│       ├── SensorTableView.swift# NSTableView 传感器表格
│       ├── Theme.swift          # GroupBox 卡片、Toast、红色按钮
│       ├── ErrorSheet.swift     # 可复制详情的错误弹窗
│       └── AboutView.swift
├── Resources/
│   ├── bin/ipmitool            # arm64 内置工具
│   ├── lib/libcrypto.3.dylib   # 重定位后的 OpenSSL 库
│   ├── AppIcon.icns
│   ├── Info.plist
│   ├── ipmitool-COPYING
│   └── OpenSSL-LICENSE.txt
├── Tests/DellFanCoreTests/
├── docs/                       # 截图
├── scripts/
│   ├── build_app.sh
│   └── run.sh
├── LICENSE                     # Apache-2.0（原项目）
└── NOTICE
```

### 关于内置 ipmitool

`Resources/bin/ipmitool` 由 ipmitool 1.8.19 源码在本机构建（arm64），并做了三处与 macOS 26/27 工具链相关的调整：

1. 修正 `ipmi_delloem.h` 中一个 packed 查找表，使新版 Mach-O 链接器可以通过；
2. 将可选的 IANA 企业号字典视为可选，避免独立 App 中输出无关错误（不影响 raw/sensor）；
3. 将 OpenSSL `libcrypto` 改为 `@rpath` 并随包携带，运行时不再依赖 Homebrew 路径。

ipmitool 的 BSD 许可证见 `Resources/ipmitool-COPYING`。应用包内也包含 `NOTICE` 和 Apache-2.0 许可证副本。

## 与 Windows 原版的差异

以下差异均为实现方式或体验改进，不改变风扇控制语义：

- 原生 SwiftUI/AppKit 界面；窗口更宽以适配 macOS 字号，仍保持原有分区、顺序、标签含义和默认值。
- 内置 macOS 版 ipmitool，而不是 `ipmitool.exe`；支持 IPMI 2.0 `lanplus`。
- 配置保存在 `~/Library/Application Support/...`，而不是 exe 同目录；仍使用相同的 `[ipmi]`/`ip`/`user`/`password` 键。
- 密码通过 `IPMI_PASSWORD` 环境变量传递，而不是命令行 `-P`。
- 每个 ipmitool 调用有硬超时（raw 30 秒、sensor 120 秒），网络异常时不会无限等待。
- 失败时显示可读错误和原始输出，而不是静默失败。
- 预设模式合并“关闭自动模式”操作（7 次调用 vs 12 次）。
- 传感器状态列显示为“正常/警告/严重/故障/无读数”，并用绿色/橙色/红色区分；原始 `ok` / `nc` / `cr` 仍用于判断。
- 原版中隐藏且未启用的“自动刷新延迟”控件没有复刻（原版该控件不可见，实际无功能）。
- 当前仅提供 arm64 构建；原版为 Windows x86。

## 开发/调试参数（可选）

这些参数主要供维护者做无 BMC 的界面验证，普通用户不需要。

```bash
open -n "dist/Dell 风扇转速控制器.app" --args \
  --ipmitool /path/to/fake-ipmitool \
  --config-dir /tmp/dfc-config \
  --log-file /tmp/dfc.log \
  --autorefresh \
  --appearance light \
  --snapshot /tmp/window.png
```

| 参数 | 作用 |
|---|---|
| `--ipmitool <path>` | 覆盖内置 ipmitool（测试脚本） |
| `--config-dir <dir>` | 覆盖配置目录 |
| `--log-file <path>` | 覆盖日志文件 |
| `--autorefresh` | 启动后自动刷新传感器 |
| `--snapshot <png>` | 2 秒后把当前窗口（或当前 sheet）保存为 PNG 并退出 |
| `--appearance light\|dark` | 强制外观，便于截图 |
| `--demo-mode <id>` | 启动后自动应用预设（`silent`、`oneNodeL`、`oneNodeR`、`twoNodeEco`、`twoNode125`） |
| `--show-about` | 启动后打开“关于”弹窗 |

也支持环境变量：`DFC_IPMITOOL`、`DFC_CONFIG_DIR`、`DFC_LOG_FILE`、`DFC_AUTOREFRESH`、`DFC_SNAPSHOT`。

## 安全与免责声明

- **低转速可能导致服务器过热。** 请自行监控温度/风扇状态，确认散热余量；生产环境慎用静音模式。
- 本工具不是 Dell 官方软件，与 Dell Inc. 无关联；Dell、iDRAC、PowerEdge 和 Dell 标志是 Dell Inc. 的商标。
- 修改风扇控制可能影响保修/支持，请自行评估风险。
- 配置中的密码为明文保存；请保护好本机账号和 `config.ini` 权限。
- 除与 iDRAC 的 IPMI 通信外，应用不会发起其他网络请求，也不包含遥测。

## 致谢与许可

- 原始 Windows 工具：[zzccchen/DellEmcFansController](https://github.com/zzccchen/DellEmcFansController)
- 更早版本：cw1997、jiafeng5513
- ipmitool：Sun Microsystems / ipmitool 项目，BSD 3-Clause
- OpenSSL / libcrypto：The OpenSSL Project，Apache License 2.0（应用包内附许可证）
- 本项目（macOS 移植）以 Apache License 2.0 发布，见 [LICENSE](LICENSE) 和 [NOTICE](NOTICE)
