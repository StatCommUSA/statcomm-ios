import Foundation

@MainActor
final class RealtimeClient {
    static let shared = RealtimeClient()

    var onPatientUpdated: (() -> Void)?
    var onRoomUpdated: (() -> Void)?
    var onConnected: (() -> Void)?

    private var webSocketTask: URLSessionWebSocketTask?
    private var config: RealtimeConfig?
    private var isConnecting = false
    private var reconnectTask: Task<Void, Never>?
    private var subscribedChannels = Set<String>()
    private var socketHealthTimer: Timer?
    private var lastMessageAt: Date?
    private var lastWatchdogWarningAt: Date?

    func connect() {
        reconnectTask?.cancel()
        reconnectTask = nil

        guard !isConnecting, webSocketTask == nil else { return }
        isConnecting = true

        Task { [weak self] in
            do {
                let config = try await StatCommAPI.shared.fetchRealtimeConfig()
                self?.openSocket(with: config)
            } catch {
                self?.isConnecting = false
                self?.scheduleReconnect()
            }
        }
    }

    func disconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        isConnecting = false
        stopSocketHealthTimer()
        lastMessageAt = nil
        subscribedChannels.removeAll()
    }

    private func openSocket(with config: RealtimeConfig) {
        guard !config.key.isEmpty, !config.host.isEmpty else {
            isConnecting = false
            scheduleReconnect()
            return
        }

        self.config = config

        var components = URLComponents()
        components.scheme = config.scheme
        components.host = config.host
        components.port = config.port
        components.path = "/app/\(config.key)"
        components.queryItems = [
            URLQueryItem(name: "protocol", value: "7"),
            URLQueryItem(name: "client", value: "ios-native"),
            URLQueryItem(name: "version", value: "0.1"),
            URLQueryItem(name: "flash", value: "false")
        ]

        guard let url = components.url else {
            isConnecting = false
            scheduleReconnect()
            return
        }

        let task = URLSession.shared.webSocketTask(with: url)
        webSocketTask = task
        subscribedChannels.removeAll()
        lastMessageAt = Date()
        startSocketHealthTimer()
        task.resume()
        receiveNextMessage()
        isConnecting = false
    }

    private func receiveNextMessage() {
        webSocketTask?.receive { [weak self] result in
            guard let self else { return }

            Task { @MainActor in
                switch result {
                case .success(let message):
                    self.handle(message)
                    self.receiveNextMessage()
                case .failure:
                    self.webSocketTask = nil
                    self.subscribedChannels.removeAll()
                    self.stopSocketHealthTimer()
                    self.scheduleReconnect()
                }
            }
        }
    }

    private func handle(_ message: URLSessionWebSocketTask.Message) {
        let text: String?

        switch message {
        case .string(let value):
            text = value
        case .data(let data):
            text = String(data: data, encoding: .utf8)
        @unknown default:
            text = nil
        }

        guard let text, let data = text.data(using: .utf8) else { return }
        lastMessageAt = Date()

        do {
            let event = try JSONDecoder().decode(PusherEvent.self, from: data)

            switch event.event {
            case "pusher:connection_established":
                subscribeToPrivateChannels(from: event)
                onConnected?()
            case "pusher:ping":
                sendPong()
            case "pusher:error":
                AppDiagnostics.warning("Realtime socket reported an error", context: [
                    "screen": "realtime",
                    "action": "pusher_error"
                ])
                reconnectNow()
            case "PatientUpdated", ".PatientUpdated":
                DispatchQueue.main.async { [weak self] in
                    self?.onPatientUpdated?()
                }
            case "RoomUpdate", ".RoomUpdate":
                DispatchQueue.main.async { [weak self] in
                    self?.onRoomUpdated?()
                }
            default:
                break
            }
        } catch {
            return
        }
    }

    private func subscribeToPrivateChannels(from event: PusherEvent) {
        guard
            let config,
            let socketPayload = event.decodedData(as: PusherConnectionData.self)
        else { return }

        config.channels.forEach { channel in
            Task { [weak self] in
                do {
                    let auth = try await StatCommAPI.shared.authorizeRealtimeChannel(
                        socketId: socketPayload.socketId,
                        channelName: channel
                    )
                    self?.sendSubscribe(channel: channel, auth: auth.auth)
                } catch {
                    return
                }
            }
        }
    }

    private func sendSubscribe(channel: String, auth: String) {
        guard !subscribedChannels.contains(channel) else { return }
        subscribedChannels.insert(channel)

        let payload = PusherSubscribePayload(
            event: "pusher:subscribe",
            data: PusherSubscribeData(auth: auth, channel: channel)
        )

        send(payload)
    }

    private func sendPong() {
        let payload = PusherControlPayload(event: "pusher:pong", data: [:])
        send(payload)
    }

    private func send<T: Encodable>(_ payload: T) {
        guard let data = try? JSONEncoder().encode(payload),
              let text = String(data: data, encoding: .utf8) else {
            return
        }

        webSocketTask?.send(.string(text)) { [weak self] error in
            guard error != nil else { return }
            Task { @MainActor in
                self?.reconnectNow()
            }
        }
    }

    private func reconnectNow() {
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        subscribedChannels.removeAll()
        stopSocketHealthTimer()
        scheduleReconnect(delay: 1_000_000_000)
    }

    private func startSocketHealthTimer() {
        stopSocketHealthTimer()
        socketHealthTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let secondsSinceLastMessage = abs(self.lastMessageAt?.timeIntervalSinceNow ?? 0)
                guard secondsSinceLastMessage > 120 else { return }

                let shouldLog = secondsSinceLastMessage > 300
                    && self.lastWatchdogWarningAt.map { Date().timeIntervalSince($0) > 1_800 } != false

                if shouldLog {
                    self.lastWatchdogWarningAt = Date()
                    AppDiagnostics.warning("Realtime socket went quiet", context: [
                        "screen": "realtime",
                        "action": "watchdog",
                        "seconds_since_last_message": "\(Int(secondsSinceLastMessage))"
                    ])
                }
                self.reconnectNow()
            }
        }
    }

    private func stopSocketHealthTimer() {
        socketHealthTimer?.invalidate()
        socketHealthTimer = nil
    }

    private func scheduleReconnect(delay: UInt64 = 5_000_000_000) {
        guard reconnectTask == nil else { return }

        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            self?.reconnectTask = nil
            self?.connect()
        }
    }
}

private struct PusherEvent: Decodable {
    let event: String
    let data: String?

    func decodedData<T: Decodable>(as type: T.Type) -> T? {
        guard let data = data?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

private struct PusherConnectionData: Decodable {
    let socketId: String

    enum CodingKeys: String, CodingKey {
        case socketId = "socket_id"
    }
}

private struct PusherSubscribePayload: Encodable {
    let event: String
    let data: PusherSubscribeData
}

private struct PusherControlPayload: Encodable {
    let event: String
    let data: [String: String]
}

private struct PusherSubscribeData: Encodable {
    let auth: String
    let channel: String
}
