import Foundation
import OneSignalFramework
import LiveKit
import UIKit
import AVFoundation

enum StatCommAPIError: Error, CustomStringConvertible {
    case invalidURL
    case invalidResponse(String)
    case httpError(Int, String)
    case missingToken
    case connectionFailed

    var description: String {
        switch self {
        case .invalidURL:
            return "Invalid URL or login token"
        case .invalidResponse(let message):
            return "Invalid response: \(message)"
        case .httpError(let code, let message):
            return "HTTP Error \(code): \(message)"
        case .missingToken:
            return "LiveKit token missing in response"
        case .connectionFailed:
            return "Livekit connection failed."
        }
    }
}

struct User: Codable {
    let id: Int
    let email: String
    let email_verified_at: String?
    let first_login: String
    let first_name: String?
    let last_name: String?
    let longitude: String?
    let latitude: String?
    let role: String
    let team_id: Int
    let address_a: String?
    let address_b: String?
    let zip: Int?
    let city: String?
    let county: String?
    let state: String?
    let cellphone: String?
    let region: String?
    let trauma_notifications: Int?
    let cardiac_notifications: Int?
    let stroke_notifications: Int?
    let inbound_ems_notifications: Int?
    let attached_unit: Int?
    let send_location: Int?
    let created_at: String
    let updated_at: String
    let deleted_at: String?
    let avatar: String?
    let default_radio_channel: Int?
}

struct LoginResponse: Codable {
    let token: String
    let user: User
}

class StatCommAPI: NSObject {
    static let shared = StatCommAPI()
    private override init() {}
    var shouldBeConnectedToLiveKit: Bool = false
    var room: Room?
    var localAudioTrack: LocalAudioTrack?
    var micTrack: LocalAudioTrack?
    var currentToken: String?
    var tokenExpirationTimer: Timer?
    var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    var currentChannel: String?
    var pttSoundPlayer: AVAudioPlayer?
    var localAudioPublication: LocalTrackPublication?
    private var isConnecting = false

    private let loginURL = "https://app.statcomm.net/api/login"

    private let backgroundSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        return URLSession(configuration: config)
    }()
}

extension StatCommAPI: RoomDelegate {
    func room(_ room: Room, didUpdateConnectionState newState: ConnectionState, from oldState: ConnectionState) {
        print("🔁 Connection state changed from \(oldState) to \(newState)")

        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: Notification.Name("LiveKitConnectionStateChanged"),
                object: nil,
                userInfo: ["state": newState]
            )
        }
    }

    func connectToLiveKit(
        channelId: String,
        tokenOverride: String? = nil,
        onConnected: @escaping (String?) -> Void,
        onFailure: @escaping () -> Void
    ) async {
        guard shouldBeConnectedToLiveKit else {
            print("⛔️ Skipping LiveKit connect — not supposed to be connected")
            await MainActor.run {
                onFailure()
            }
            return
        }

        guard !isConnecting else {
            print("⏳ Already connecting. Skipping duplicate attempt.")
            await MainActor.run { onFailure() }
            return
        }

        isConnecting = true
        defer { isConnecting = false }
        do {
            let token: String
            if let override = tokenOverride {
                token = override
            } else {
                token = try await fetchLiveKitToken(channelId: channelId)
            }

            if let existingRoom = self.room, existingRoom.connectionState != .disconnected {
                print("⚠️ Already connected or connecting. Skipping duplicate connection.")
                await MainActor.run { onConnected(existingRoom.name) }
                return
            }

            
            let room = Room()
            room.delegates.add(delegate: self)
            self.room = room
            self.currentChannel = channelId

            let connectOptions = ConnectOptions(autoSubscribe: true)
            let roomOptions = RoomOptions()

            // ✅ Step 1: CONNECT
            try await room.connect(
                url: "wss://ptt.statcomm.net",
                token: token,
                connectOptions: connectOptions,
                roomOptions: roomOptions
            )

            // ✅ Step 2: Delay publishing until connection state is .connected
            guard room.connectionState == .connected else {
                print("❌ Room not fully connected, skipping mic publish")
                throw StatCommAPIError.connectionFailed
            }

            // ✅ AVAudioSession config BEFORE mic creation
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)

            // ✅ Step 3: CREATE + PUBLISH MIC, STORE REFERENCES
            let mic = try await LocalAudioTrack.createTrack(name: "microphone")
            let publication = try await room.localParticipant.publish(audioTrack: mic)
            try await mic.mute() // start muted

            self.localAudioTrack = mic
            self.localAudioPublication = publication

            // ✅ Step 4: Token renewal + metadata
            startTokenExpirationTimer(duration: 1800)

            let displayName: String = {
                if let metadata = room.localParticipant.metadata,
                   let data = metadata.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let friendly = json["channel"] as? String {
                    return friendly
                }
                return room.name ?? "Unknown Room"
            }()

            print("📡 Connected to LiveKit room: \(displayName)")

            await MainActor.run {
                onConnected(displayName)
            }

        } catch {
            print("❌ LiveKit connection failed: \(error.localizedDescription)")
            await MainActor.run {
                onFailure()
            }
        }
    }


    func connectToLiveKit(
        onConnected: @escaping (String?) -> Void,
        onFailure: @escaping () -> Void
    ) async {
        guard let id = UserDefaults.standard.object(forKey: "radioChannel") as? Int,
              id > 0 else {
            print("⚠️ No valid default radioChannel ID — skipping LiveKit connect")
            await MainActor.run {
                onFailure()
            }
            return
        }

        let channelId = String(id)
        print("📻 [iOS] Attempting LiveKit connect with channelId: \(channelId)")

        await connectToLiveKit(
            channelId: channelId,
            tokenOverride: nil,
            onConnected: onConnected,
            onFailure: onFailure
        )
    }

    func reconnectToLiveKit(with token: String) async {
        await disconnectFromLiveKit()
        guard let channelId = self.currentChannel else { return }
        await connectToLiveKit(channelId: channelId, tokenOverride: token, onConnected: { _ in }, onFailure: {})
    }

    func disconnectFromLiveKit() async {
        try? await room?.disconnect()
        UserDefaults.standard.set(false, forKey: "liveKitWasManuallyConnected")
        print("🔌 Disconnected from room.")
        self.room = nil
        self.localAudioTrack = nil
        
        if let room = self.room {
            room.delegates.remove(delegate: self)
        }
        
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setActive(false, options: .notifyOthersOnDeactivation)
            print("🛑 AVAudioSession deactivated")
        } catch {
            print("❌ Failed to deactivate AVAudioSession: \(error)")
        }
    }

    func startTokenExpirationTimer(duration: TimeInterval) {
        DispatchQueue.main.async {
            self.tokenExpirationTimer?.invalidate()
            self.tokenExpirationTimer = Timer.scheduledTimer(withTimeInterval: duration - 60, repeats: false) { _ in
                Task {
                    await self.refreshLiveKitToken()
                }
            }
        }
    }

    func refreshLiveKitToken() async {
        beginBackgroundTask()
        
        defer {
            endBackgroundTask()
        }

        guard UIApplication.shared.applicationState != .background else {
            print("⛔️ Skipping token refresh — app is in background")
            return
        }

        guard StatCommAPI.shared.shouldBeConnectedToLiveKit else {
            print("⛔️ Skipping token refresh — not supposed to be connected")
            return
        }

        guard let channelId = self.currentChannel else {
            print("⛔️ Skipping token refresh — no active channel")
            return
        }

        guard !AVAudioSession.sharedInstance().isOtherAudioPlaying else {
            print("⛔️ Skipping token refresh — other audio is playing")
            return
        }

        do {
            print("🔄 Fetching new LiveKit token for channel \(channelId)...")
            let newToken = try await fetchLiveKitToken(channelId: channelId)
            await reconnectToLiveKit(with: newToken)
            print("✅ LiveKit token refreshed and reconnected")
        } catch {
            print("❌ Token refresh failed: \(error.localizedDescription)")
        }
    }

    func beginBackgroundTask() {
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "LiveKitRefresh") {
            self.endBackgroundTask()
        }
    }

    func endBackgroundTask() {
        if backgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
    }

    func pttPress() {
        guard let publication = self.localAudioPublication else {
            print("❌ Publication not ready")
            return
        }

        // 🔊 Play your custom PTT sound
        playPTTSound()

        Task {
            do {
                guard let mic = self.localAudioTrack else {
                    print("❌ Mic not ready")
                    return
                }

                try await mic.unmute()
                print("🎤 PTT pressed: track enabled")
            } catch {
                print("❌ Failed to enable track: \(error)")
            }
        }
    }

    func pttRelease() {
        guard let publication = self.localAudioPublication else {
            print("❌ Publication not ready")
            return
        }

        Task {
            do {
                guard let mic = self.localAudioTrack else {
                    print("❌ Mic not ready")
                    return
                }

                try await mic.mute()
                print("🔇 PTT released: track disabled")
            } catch {
                print("❌ Failed to disable track: \(error)")
            }
        }
    }


    
    func playPTTSound() {
        guard let url = Bundle.main.url(forResource: "beep-1", withExtension: "mp3") else {
            print("❌ Custom PTT sound not found")
            return
        }

        do {
            pttSoundPlayer = try AVAudioPlayer(contentsOf: url)
            pttSoundPlayer?.prepareToPlay()
            pttSoundPlayer?.play()
        } catch {
            print("❌ Failed to play custom sound: \(error)")
        }
    }
    
    func room(_ room: Room, participantDidConnect participant: RemoteParticipant) {
        participant.delegates.add(delegate: self)
        print("👤 Remote participant connected: \(participant.identity)")
    }

    func room(_ room: Room, participant: RemoteParticipant, didSubscribeTrack track: Track, publication: RemoteTrackPublication) {
        print("✅ Subscribed to track: \(track.name) from \(participant.identity)")

        // 🔥 Add delegate to observe speaking changes
        participant.delegates.add(delegate: self)

        // Check immediately in case they're already speaking
        DispatchQueue.main.async {
            self.updateTalkButtonAvailability()
        }
    }
}

extension StatCommAPI: ParticipantDelegate {
    func participant(_ participant: Participant, didUpdateSpeaking speaking: Bool) {
        guard participant.sid != room?.localParticipant.sid else { return }
        print("🎙️ Speaking changed: \(participant.identity) → \(speaking)")
        DispatchQueue.main.async {
            self.updateTalkButtonAvailability()
        }
    }
}

extension StatCommAPI {
    func login(email: String, password: String) async throws -> LoginResponse {
        guard let url = URL(string: loginURL) else { throw StatCommAPIError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = ["email": email, "password": password]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let errorString = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw StatCommAPIError.httpError((response as? HTTPURLResponse)?.statusCode ?? 0, errorString)
        }

        let loginResponse = try JSONDecoder().decode(LoginResponse.self, from: data)
        let user = loginResponse.user

        UserDefaults.standard.set(loginResponse.token, forKey: "loginToken")
        UserDefaults.standard.set(user.id, forKey: "userId")
        UserDefaults.standard.set(user.role, forKey: "userRole")
        UserDefaults.standard.set(user.send_location == 1, forKey: "sendLocation")
        UserDefaults.standard.set(true, forKey: "isLoggedIn")
        UserDefaults.standard.set(false, forKey: "liveKitWasManuallyConnected")
        if let channelId = user.default_radio_channel {
            UserDefaults.standard.set(channelId, forKey: "radioChannel")
        }

        OneSignal.login("\(user.id)")
        
        return loginResponse
    }
    
    func updateTalkButtonAvailability() {
        guard let room = self.room else { return }

        let someoneElseIsTalking = room.remoteParticipants.values.contains { $0.isSpeaking }
        
        for participant in room.remoteParticipants.values {
            print("🔎 Participant \(participant.identity) isSpeaking: \(participant.isSpeaking)")
        }

        NotificationCenter.default.post(
            name: Notification.Name("TalkButtonAvailabilityChanged"),
            object: nil,
            userInfo: ["enabled": !someoneElseIsTalking]
        )
    }

    func fetchLiveKitToken(channelId: String) async throws -> String {
        guard let token = UserDefaults.standard.string(forKey: "loginToken") else {
            print("❌ Missing login token")
            throw StatCommAPIError.invalidURL
        }

        var components = URLComponents(string: "https://app.statcomm.net/api/livekit/token")
        components?.queryItems = [URLQueryItem(name: "channel_id", value: channelId)]

        if let fullURL = components?.url {

        } else {
            print("❌ Could not build request URL")
            throw StatCommAPIError.invalidURL
        }

        var request = URLRequest(url: components!.url!)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        if let httpResponse = response as? HTTPURLResponse {
            print("🌐 [iOS] Token request response: \(httpResponse.statusCode)")
        }

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            let errorString = String(data: data, encoding: .utf8) ?? "Unknown error"
            print("❌ LiveKit token fetch failed with error: \(errorString)")
            throw StatCommAPIError.invalidResponse("LiveKit token fetch failed: \(errorString)")
        }

        let decoded = try JSONDecoder().decode([String: String].self, from: data)
        guard let livekitToken = decoded["token"] else {
            print("❌ No token in response JSON")
            throw StatCommAPIError.missingToken
        }

        return livekitToken
    }

    func validateToken() async -> Bool {
        guard let token = UserDefaults.standard.string(forKey: "loginToken"),
              let url = URL(string: "https://app.statcomm.net/api/validate-token") else {
            return false
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    func updateLocation(latitude: Double, longitude: Double) async {
        guard let token = UserDefaults.standard.string(forKey: "loginToken"),
              let url = URL(string: "https://app.statcomm.net/api/update-location") else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let body = ["latitude": latitude, "longitude": longitude]

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
            let (_, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                print("✅ Location updated: \(httpResponse.statusCode)")
            }
        } catch {
            print("❌ Location update failed: \(error.localizedDescription)")
        }
    }

    func sendHeartbeat() {
        guard let token = UserDefaults.standard.string(forKey: "loginToken"),
              let url = URL(string: "https://app.statcomm.net/api/heartbeat") else {
            print("❌ Heartbeat skipped (missing token or bad URL)")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let task = backgroundSession.dataTask(with: request) { data, response, error in
            if let error = error {
                print("❌ Heartbeat error: \(error.localizedDescription)")
            } else if let httpResponse = response as? HTTPURLResponse {
                print("✅ Heartbeat sent: \(httpResponse.statusCode)")
            } else {
                print("❓ Heartbeat sent, unknown response")
            }
        }

        task.resume()
    }
    
}
