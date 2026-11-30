import AppKit
import ServiceManagement
import SwiftUI

private let configPath = "/Library/Preferences/local.daynight.schedule"
private let helperPath = "/Library/PrivilegedHelperTools/local.daynight.power"

private func localized(_ key: String, _ arguments: CVarArg...) -> String {
    let format = Bundle.main.localizedString(forKey: key, value: nil, table: nil)
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

private struct Schedule: Equatable {
    var start = 470
    var end = 1380

    static func load() -> Schedule {
        let content = try? String(contentsOfFile: configPath, encoding: .utf8)
        let values = content?.split(whereSeparator: \.isWhitespace).compactMap { Int($0) }
        guard let values, values.count == 2,
              (0..<1440).contains(values[0]), (0..<1440).contains(values[1]),
              values[0] != values[1] else {
            return Schedule()
        }
        return Schedule(start: values[0], end: values[1])
    }

    var wake: Int {
        let duration = (end - start + 1440) % 1440
        return (start + (duration > 5 ? 5 : 0)) % 1440
    }

    var backupWake: Int? {
        let duration = (end - start + 1440) % 1440
        return duration > 10 ? (start + 10) % 1440 : nil
    }

    static func format(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    static func parse(_ time: String) -> Int? {
        let parts = time.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...2).contains(parts[0].count), parts[1].count == 2,
              parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
              let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    func save() async -> SaveResult {
        await Task.detached {
            let command = "\(helperPath) --set \(start) \(end)"
            let script = """
                try
                    do shell script "\(command)" with administrator privileges
                on error errorMessage number errorNumber
                    if errorNumber is -128 then return "cancelled"
                    error errorMessage number errorNumber
                end try
                return "saved"
                """
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = output
            process.standardError = output
            do {
                try process.run()
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let response = String(decoding: data, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if process.terminationStatus == 0 {
                    if response == "saved" { return .saved }
                    if response == "cancelled" { return .cancelled }
                }
                return .failed(response)
            } catch {
                return .failed(error.localizedDescription)
            }
        }.value
    }
}

private enum SaveResult {
    case saved
    case cancelled
    case failed(String)
}

@main
@MainActor
private final class DayNightApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    static func main() {
        let app = NSApplication.shared
        let delegate = DayNightApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let mainMenu = NSMenu()
        let appMenu = NSMenu()
        let appMenuItem = mainMenu.addItem(withTitle: localized("app.name"), action: nil, keyEquivalent: "")
        appMenuItem.submenu = appMenu
        appMenu.addItem(withTitle: localized("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let editMenu = NSMenu(title: localized("menu.edit"))
        let editMenuItem = mainMenu.addItem(withTitle: localized("menu.edit"), action: nil, keyEquivalent: "")
        editMenuItem.submenu = editMenu
        editMenu.addItem(withTitle: localized("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: localized("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: localized("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: localized("menu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = mainMenu

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "sun.horizon", accessibilityDescription: localized("app.name"))
            button.image?.isTemplate = true
            button.toolTip = localized("app.name")
            button.target = self
            button.action = #selector(showSettings)
        }
        statusItem = item
        showSettings()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return true
    }

    @objc private func showSettings() {
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            let controller = NSHostingController(rootView: ScheduleView())
            window = NSWindow(contentViewController: controller)
            window.title = localized("app.name")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

private struct ScheduleView: View {
    @State private var saved = Schedule()
    @State private var startTime = ""
    @State private var endTime = ""
    @State private var saving = false
    @State private var installed = false
    @State private var loginEnabled = false
    @State private var message = ""
    @State private var hasError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow {
                    Text(localized("schedule.start"))
                    timeField(localized("schedule.start"), text: $startTime)
                }
                GridRow {
                    Text(localized("schedule.end"))
                    timeField(localized("schedule.end"), text: $endTime)
                }
            }
            .disabled(saving)

            if let draft {
                Text(wakeDescription(draft))
                    .foregroundStyle(.secondary)
            } else if Schedule.parse(startTime) == nil || Schedule.parse(endTime) == nil {
                Text(localized("schedule.invalidTime"))
                    .foregroundStyle(Color.red)
            } else {
                Text(localized("schedule.sameTime"))
                    .foregroundStyle(Color.red)
            }

            if !installed {
                Text(localized("service.missing"))
                    .foregroundStyle(Color.red)
            } else if !message.isEmpty {
                Text(message)
                    .foregroundStyle(hasError ? Color.red : Color.secondary)
                    .textSelection(.enabled)
            }

            HStack {
                Button(localized("schedule.save"), action: saveSchedule)
                    .keyboardShortcut(.defaultAction)
                    .disabled(saving || !installed || draft == nil || draft == saved)
                if saving { ProgressView().controlSize(.small) }
                Spacer()
            }

            Divider()
            HStack {
                Toggle(localized("login.toggle"), isOn: $loginEnabled)
                    .toggleStyle(.checkbox)
                    .onChange(of: loginEnabled) { changeLoginItem($0) }
                Spacer()
                Button(localized("button.quit")) { NSApp.terminate(nil) }
                    .disabled(saving)
            }
        }
        .padding(16)
        .frame(width: 380)
        .onAppear {
            installed = FileManager.default.isExecutableFile(atPath: helperPath)
            refreshSchedule()
            loginEnabled = SMAppService.mainApp.status == .enabled
        }
    }

    private var draft: Schedule? {
        guard let start = Schedule.parse(startTime), let end = Schedule.parse(endTime), start != end else {
            return nil
        }
        return Schedule(start: start, end: end)
    }

    private func wakeDescription(_ draft: Schedule) -> String {
        let wake = Schedule.format(draft.wake)
        let summary: String
        if let backup = draft.backupWake {
            summary = localized("schedule.wakeWithBackup", wake, Schedule.format(backup))
        } else {
            summary = localized("schedule.wake", wake)
        }
        return draft.start > draft.end ? localized("schedule.overnight", summary) : summary
    }

    private func timeField(_ label: String, text: Binding<String>) -> some View {
        TextField(label, text: text, prompt: Text("HH:mm"))
            .labelsHidden()
            .accessibilityLabel(label)
            .font(.system(.body, design: .monospaced))
            .frame(width: 75)
    }

    private func refreshSchedule() {
        saved = Schedule.load()
        startTime = Schedule.format(saved.start)
        endTime = Schedule.format(saved.end)
    }

    private func saveSchedule() {
        guard let pending = draft, pending != saved, !saving else { return }
        saving = true
        hasError = false
        message = ""
        Task {
            switch await pending.save() {
            case .saved:
                refreshSchedule()
                message = localized("schedule.saved")
            case .cancelled:
                message = localized("schedule.cancelled")
            case .failed(let reason):
                hasError = true
                message = localized("schedule.failed", reason)
            }
            saving = false
        }
    }

    private func changeLoginItem(_ enabled: Bool) {
        let service = SMAppService.mainApp
        guard enabled != (service.status == .enabled) else { return }
        do {
            if enabled {
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                    message = localized("login.approval")
                    hasError = false
                }
            } else {
                try service.unregister()
            }
        } catch {
            message = localized("login.failed", error.localizedDescription)
            hasError = true
            loginEnabled = service.status == .enabled
        }
    }
}
