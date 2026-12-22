//
//  ProgressReporter.swift
//  Unboxed
//

import Foundation

/// Rate-limits progress callbacks so worker threads can report freely
/// without flooding the main thread.
nonisolated final class ProgressReporter: @unchecked Sendable {
    private let lock = NSLock()
    private let minimumInterval: CFAbsoluteTime
    private var lastReport: CFAbsoluteTime = 0
    private let handler: @Sendable (Double, String) -> Void

    init(minimumInterval: CFAbsoluteTime = 0.1, handler: @escaping @Sendable (Double, String) -> Void) {
        self.minimumInterval = minimumInterval
        self.handler = handler
    }

    func report(_ fraction: Double, _ message: @autoclosure () -> String, force: Bool = false) {
        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        let due = force || now - lastReport >= minimumInterval
        if due { lastReport = now }
        lock.unlock()
        if due { handler(min(max(fraction, 0), 1), message()) }
    }
}
