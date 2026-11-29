import CoreFoundation
import Foundation

/// A Darwin notification that a process sends after it changes the store file.
///
/// The CLI writes the store with no CloudKit, and an open app does not see changes from
/// another process by itself. The CLI posts this signal; the app reloads when it gets it.
public enum StoreChangeSignal {
    public static let name = "\(RemIdentifiers.bundle).storeChanged"

    public static func post() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }
}

/// Calls `handler` on the main queue each time a process posts `StoreChangeSignal`.
/// The observation stops when this object is released.
public final class StoreChangeObserver: @unchecked Sendable {
    private let handler: @Sendable () -> Void

    public init(_ handler: @escaping @Sendable () -> Void) {
        self.handler = handler
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let handler = Unmanaged<StoreChangeObserver>.fromOpaque(observer).takeUnretainedValue().handler
                DispatchQueue.main.async { handler() }
            },
            StoreChangeSignal.name as CFString, nil, .deliverImmediately)
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                                Unmanaged.passUnretained(self).toOpaque())
    }
}
