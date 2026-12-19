import AppKit
import DellFanCore
import SwiftUI

/// The sensor table, implemented with NSTableView for smooth scrolling and
/// precise eight-column layout. The columns and Chinese titles match the
/// original ListView.
struct SensorTableView: NSViewRepresentable {
    let rows: [SensorReading]

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let tableView = NSTableView()
        tableView.style = .fullWidth
        tableView.headerView = NSTableHeaderView(frame: NSRect(x: 0, y: 0, width: 800, height: 25))
        tableView.rowHeight = 22
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.usesAutomaticRowHeights = false
        tableView.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        tableView.gridColor = NSColor.separatorColor.withAlphaComponent(0.45)
        tableView.backgroundColor = .textBackgroundColor
        tableView.selectionHighlightStyle = .regular
        tableView.allowsMultipleSelection = false
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.autoresizingMask = [.width]
        tableView.frame = NSRect(x: 0, y: 0, width: 800, height: 330)

        for column in SensorColumn.allCases {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.rawValue))
            tableColumn.title = column.title
            tableColumn.width = column.width
            tableColumn.minWidth = column.minWidth
            tableColumn.resizingMask = .autoresizingMask
            tableColumn.headerCell.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
            tableView.addTableColumn(tableColumn)
        }

        tableView.dataSource = context.coordinator
        tableView.delegate = context.coordinator
        context.coordinator.tableView = tableView
        context.coordinator.rows = rows

        let scrollView = NSScrollView()
        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.contentView.scroll(to: .zero)

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let tableView = context.coordinator.tableView else { return }
        if context.coordinator.rows != rows {
            context.coordinator.rows = rows
            tableView.reloadData()
        }
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var rows: [SensorReading] = []
        weak var tableView: NSTableView?

        func numberOfRows(in tableView: NSTableView) -> Int {
            rows.count
        }

        func tableView(
            _ tableView: NSTableView,
            viewFor tableColumn: NSTableColumn?,
            row: Int
        ) -> NSView? {
            guard let tableColumn,
                  let column = SensorColumn(rawValue: tableColumn.identifier.rawValue),
                  rows.indices.contains(row) else {
                return nil
            }

            let reading = rows[row]
            let identifier = tableColumn.identifier
            var cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView
            if cell == nil {
                cell = makeCell(identifier: identifier)
            }
            guard let cell, let textField = cell.textField else { return nil }

            let text = column == .status ? Self.statusText(column.value(from: reading)) : column.value(from: reading)
            textField.stringValue = text
            textField.toolTip = text
            textField.font = column.isNumeric
                ? NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
                : NSFont.systemFont(ofSize: 12)

            if column == .status {
                textField.textColor = Self.statusColor(text)
            } else {
                textField.textColor = .labelColor
            }

            return cell
        }

        private func makeCell(identifier: NSUserInterfaceItemIdentifier) -> NSTableCellView {
            let cell = NSTableCellView()
            cell.identifier = identifier

            let textField = NSTextField(labelWithString: "")
            textField.lineBreakMode = .byTruncatingTail
            textField.maximumNumberOfLines = 1
            textField.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(textField)
            cell.textField = textField

            NSLayoutConstraint.activate([
                textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 5),
                textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -5),
                textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
            return cell
        }

        private static func statusText(_ status: String) -> String {
            switch status.lowercased() {
            case "ok": return "正常"
            case "nc": return "警告"
            case "cr": return "严重"
            case "nr": return "故障"
            case "ns": return "无读数"
            default: return status
            }
        }

        private static func statusColor(_ status: String) -> NSColor {
            switch status.lowercased() {
            case "ok":
                return .systemGreen
            case "nc":
                return .systemOrange
            case "cr", "nr":
                return .systemRed
            case "ns":
                return .secondaryLabelColor
            default:
                return .labelColor
            }
        }
    }
}

private enum SensorColumn: String, CaseIterable {
    case name
    case value
    case unit
    case status
    case faultMin
    case warnMin
    case warnMax
    case faultMax

    var title: String {
        switch self {
        case .name: return "传感器"
        case .value: return "读数"
        case .unit: return "单位"
        case .status: return "状态"
        case .faultMin: return "故障下限"
        case .warnMin: return "警告下限"
        case .warnMax: return "警告上限"
        case .faultMax: return "故障上限"
        }
    }

    var width: CGFloat {
        switch self {
        case .name: return 130
        case .value: return 90
        case .unit: return 80
        case .status: return 60
        case .faultMin, .warnMin, .warnMax, .faultMax: return 100
        }
    }

    var minWidth: CGFloat {
        switch self {
        case .name: return 80
        case .value: return 60
        case .unit: return 50
        case .status: return 45
        case .faultMin, .warnMin, .warnMax, .faultMax: return 70
        }
    }

    var isNumeric: Bool {
        switch self {
        case .value, .faultMin, .warnMin, .warnMax, .faultMax: return true
        default: return false
        }
    }

    func value(from reading: SensorReading) -> String {
        switch self {
        case .name: return reading.name
        case .value: return reading.value
        case .unit: return reading.unit
        case .status: return reading.status
        case .faultMin: return reading.faultMin
        case .warnMin: return reading.warnMin
        case .warnMax: return reading.warnMax
        case .faultMax: return reading.faultMax
        }
    }
}
