import Foundation

enum ScreenLock {
    /// Locks the screen the same way the ⌃⌘Q shortcut does. Running apps
    /// (and your agents) keep running.
    static func lockNow() {
        typealias LockFn = @convention(c) () -> Int32
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let symbol = dlsym(handle, "SACLockScreenImmediate") {
            _ = unsafeBitCast(symbol, to: LockFn.self)()
            return
        }
        // Fallback: turn the display off. This locks only if "Require password
        // after screen saver begins or display is turned off" is set to Immediately.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        try? process.run()
    }
}
