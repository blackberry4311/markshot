import ServiceManagement

/// "Launch at login", backed by `SMAppService.mainApp`. Always reads the live status; nothing is cached.
@MainActor
enum LaunchAtLogin {
    /// Registered and allowed to run at login.
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Registered, but the user must still allow it in System Settings → General → Login Items.
    static var requiresApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ on: Bool) throws {
        if on {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
