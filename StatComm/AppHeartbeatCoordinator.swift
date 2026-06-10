import Foundation

final class AppHeartbeatCoordinator {
    static let shared = AppHeartbeatCoordinator()

    private var timer: Timer?
    private var isSending = false

    private init() {}

    func start() {
        guard SecureStore.loginToken != nil else {
            stop()
            return
        }

        sendHeartbeat()

        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            self?.sendHeartbeat()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isSending = false
    }

    private func sendHeartbeat() {
        guard !isSending, SecureStore.loginToken != nil else { return }
        isSending = true

        Task {
            defer {
                Task { @MainActor in
                    self.isSending = false
                }
            }

            do {
                try await StatCommAPI.shared.sendHeartbeat()
            } catch {
                AppDiagnostics.warning("Heartbeat update failed", context: [
                    "screen": "session",
                    "action": "heartbeat"
                ])
            }
        }
    }
}
