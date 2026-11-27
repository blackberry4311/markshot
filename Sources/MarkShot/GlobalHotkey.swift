import Carbon.HIToolbox
import Foundation

/// A system-wide hotkey via Carbon `RegisterEventHotKey`. Unregisters on deinit, so keep a strong reference.
final class GlobalHotkey {
    private static let signature: OSType = 0x4D53_484B  // 'MSHK'
    private static var nextID: UInt32 = 1

    private let id: UInt32
    private let handler: () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    /// False when the handler install or the registration failed (e.g. another app owns the key); nothing is held then.
    private(set) var isRegistered = false

    init(keyCode: UInt32, modifiers: UInt32, handler: @escaping () -> Void) {
        id = Self.nextID
        Self.nextID += 1
        self.handler = handler

        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            let hotkey = Unmanaged<GlobalHotkey>.fromOpaque(userData).takeUnretainedValue()
            var pressed = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            guard status == noErr, pressed.signature == GlobalHotkey.signature, pressed.id == hotkey.id else {
                return OSStatus(eventNotHandledErr)
            }
            hotkey.handler()
            return noErr
        }, 1, &eventType, userData, &handlerRef)

        let registerStatus = RegisterEventHotKey(keyCode, modifiers, EventHotKeyID(signature: Self.signature, id: id),
                                                 GetApplicationEventTarget(), 0, &hotKeyRef)
        if installStatus != noErr || registerStatus != noErr {
            NSLog("MarkShot: global hotkey registration failed (install %d, register %d)",
                  installStatus, registerStatus)
            release()
        } else {
            isRegistered = true
        }
    }

    deinit { release() }

    /// Releases whatever Carbon resources were acquired. Safe to call twice.
    private func release() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        hotKeyRef = nil
        handlerRef = nil
    }
}
