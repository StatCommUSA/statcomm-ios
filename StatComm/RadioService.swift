import AVFoundation
import Foundation
import UIKit

#if canImport(LiveKit)
import LiveKit
#endif

extension Notification.Name {
    static let radioStatusDidChange = Notification.Name("RadioStatusDidChange")
    static let radioTalkAvailabilityDidChange = Notification.Name("RadioTalkAvailabilityDidChange")
    static let radioIncomingTransmissionDidStart = Notification.Name("RadioIncomingTransmissionDidStart")
    static let radioIncomingTransmissionDidStop = Notification.Name("RadioIncomingTransmissionDidStop")
}

enum RadioConnectionStatus {
    case disconnected
    case connecting
    case connected
    case failed
}

private enum RadioServiceError: Error, Equatable {
    case microphonePermissionDenied
}

struct RadioStatus {
    let connection: RadioConnectionStatus
    let channelName: String
    let canTransmit: Bool
    let isTransmitting: Bool
    let speakingUserLabel: String?
    let errorMessage: String?
}

struct RadioChannel: Decodable {
    let id: Int
    let name: String
    let displayName: String
    let canConnect: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case displayName
        case displayNameSnake = "display_name"
        case canConnect
        case canConnectSnake = "can_connect"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
            ?? container.decodeIfPresent(String.self, forKey: .displayNameSnake)
            ?? name
        canConnect = try container.decodeIfPresent(Bool.self, forKey: .canConnect)
            ?? container.decodeIfPresent(Bool.self, forKey: .canConnectSnake)
            ?? true
    }
}

final class RadioService: NSObject, @unchecked Sendable {
    static let shared = RadioService()

    private(set) var connectionStatus: RadioConnectionStatus = .disconnected
    private(set) var channelName = "Radio Disconnected"
    private(set) var canTransmit = false
    private(set) var isTransmitting = false
    private(set) var speakingUserLabel: String?
    private(set) var errorMessage: String?
    private var shouldStayConnected = false
    private var currentChannelId: String?
    private var currentChannelDisplayName: String?
    private var isConnecting = false
    private var pttAudioPlayers: [String: AVAudioPlayer] = [:]
    private var playbackRestoreTask: Task<Void, Never>?
    private var tokenExpirationTimer: Timer?
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private let pttTopic = "statcomm.ptt-state"
    private let pttStaleInterval: TimeInterval = 8
    private var remotePttSpeakers: [String: (label: String, updatedAt: Date)] = [:]
    private var pttStaleTimer: Timer?
    private var pttTask: Task<Void, Never>?
    private let pttPressToneLeadInNanoseconds: UInt64 = 260_000_000

    #if canImport(LiveKit)
    private var room: Room?
    private var localAudioTrack: LocalAudioTrack?
    private var localAudioPublication: LocalTrackPublication?

    private var radioAudioCaptureOptions: AudioCaptureOptions {
        AudioCaptureOptions(
            echoCancellation: true,
            autoGainControl: true,
            noiseSuppression: true,
            highpassFilter: true,
            typingNoiseDetection: false
        )
    }

    private var radioAudioPublishOptions: AudioPublishOptions {
        AudioPublishOptions(
            name: "microphone",
            dtx: true,
            red: true
        )
    }
    #endif

    var currentStatus: RadioStatus {
        RadioStatus(
            connection: connectionStatus,
            channelName: channelName,
            canTransmit: canTransmit,
            isTransmitting: isTransmitting,
            speakingUserLabel: speakingUserLabel,
            errorMessage: errorMessage
        )
    }

    private override init() {
        super.init()
        shouldStayConnected = UserDefaults.standard.bool(forKey: "liveKitWasManuallyConnected")
        prepareRadioSounds()
        #if canImport(LiveKit)
        configureRadioAudioManager()
        #endif
    }

    func reconnectIfNeeded() {
        guard UserDefaults.standard.bool(forKey: "liveKitWasManuallyConnected") else {
            publishStatus(connection: .disconnected, channelName: "Radio Disconnected", canTransmit: false)
            return
        }

        Task {
            await connectToStoredChannel()
        }
    }

    func connectToStoredChannel() async {
        if UserDefaults.standard.string(forKey: "userRole")?.lowercased() == "housekeeping" {
            do {
                if let evsChannel = try await StatCommAPI.shared.fetchRadioChannels().first(where: \.canConnect) {
                    await connect(to: evsChannel)
                } else {
                    await MainActor.run {
                        publishStatus(connection: .disconnected, channelName: "EVS Unavailable", canTransmit: false)
                    }
                }
            } catch {
                AppDiagnostics.error("Radio channel load failed", error: error, context: [
                    "screen": "radio",
                    "action": "load_evs_channel"
                ])
                await MainActor.run {
                    publishStatus(connection: .failed, channelName: "Radio Error", canTransmit: false, errorMessage: "Unable to load EVS radio.")
                }
            }
            return
        }

        guard let channelId = UserDefaults.standard.object(forKey: "radioChannel") as? Int, channelId > 0 else {
            await MainActor.run {
                publishStatus(connection: .disconnected, channelName: "No Radio Channel", canTransmit: false)
            }
            return
        }

        await connect(channelId: String(channelId), displayName: "Channel \(channelId)")
    }

    func connect(to channel: RadioChannel) async {
        UserDefaults.standard.set(channel.id, forKey: "radioChannel")
        await connect(channelId: channel.name, displayName: channel.displayName)
    }

    func connect(channelId: String, displayName: String) async {
        shouldStayConnected = true
        UserDefaults.standard.set(true, forKey: "liveKitWasManuallyConnected")

        #if canImport(LiveKit)
        if isConnecting {
            AppDiagnostics.warning("Radio connect delayed because another connection is starting", context: [
                "screen": "radio",
                "action": "connect_wait",
                "channel": displayName
            ])

            for _ in 0..<20 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if !isConnecting {
                    break
                }
            }
        }

        guard !isConnecting else {
            AppDiagnostics.warning("Radio connect skipped because another connection is still starting", context: [
                "screen": "radio",
                "action": "connect_skip",
                "channel": displayName
            ])
            return
        }

        isConnecting = true
        await MainActor.run {
            publishStatus(connection: .connecting, channelName: displayName, canTransmit: false, clearSpeakingUser: true)
        }

        defer { isConnecting = false }

        do {
            let token = try await StatCommAPI.shared.fetchLiveKitToken(channelId: channelId)

            if let room, room.connectionState != .disconnected {
                await room.disconnect()
            }

            configureRadioAudioManager()
            let room = Room(roomOptions: radioRoomOptions())
            room.delegates.add(delegate: self)
            self.room = room
            currentChannelId = channelId
            currentChannelDisplayName = displayName

            try await room.connect(
                url: "wss://ptt.statcomm.net",
                token: token,
                connectOptions: ConnectOptions(autoSubscribe: true),
                roomOptions: radioRoomOptions()
            )

            guard room.connectionState == .connected else {
                throw StatCommAPIError.invalidResponse
            }

            configureRadioAudioManager()
            try? configurePlaybackAudioSession()
            prepareRadioSounds()

            startTokenExpirationTimer(duration: 1800)

            let resolvedName = displayNameFromRoom(room) ?? displayName
            await MainActor.run {
                publishStatus(
                    connection: .connected,
                    channelName: resolvedName,
                    canTransmit: true,
                    clearSpeakingUser: true,
                    errorMessage: nil
                )
            }
        } catch {
            AppDiagnostics.error("Radio connection failed", error: error, context: [
                "screen": "radio",
                "action": "connect",
                "channel": displayName
            ])
            await MainActor.run {
                publishStatus(
                    connection: .failed,
                    channelName: "Radio Error",
                    canTransmit: false,
                    clearSpeakingUser: true,
                    errorMessage: "Unable to connect to radio."
                )
            }
        }
        #else
        await MainActor.run {
            publishStatus(
                connection: .failed,
                channelName: "LiveKit Missing",
                canTransmit: false,
                clearSpeakingUser: true,
                errorMessage: "LiveKit is not included in this build."
            )
        }
        #endif
    }

    func disconnect(manual: Bool = true) async {
        shouldStayConnected = false
        if manual {
            UserDefaults.standard.set(false, forKey: "liveKitWasManuallyConnected")
        }

        pttTask?.cancel()
        pttTask = nil
        tokenExpirationTimer?.invalidate()
        tokenExpirationTimer = nil
        playbackRestoreTask?.cancel()
        playbackRestoreTask = nil
        pttStaleTimer?.invalidate()
        pttStaleTimer = nil
        remotePttSpeakers.removeAll()
        isTransmitting = false

        #if canImport(LiveKit)
        await publishPttState("stop")
        await releaseLocalMicTrack()
        await room?.disconnect()
        room?.delegates.remove(delegate: self)
        room = nil
        localAudioTrack = nil
        localAudioPublication = nil
        #endif

        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            // The session may already be inactive; leaving radio disconnected is still fine.
        }

        await MainActor.run {
            publishStatus(connection: .disconnected, channelName: "Radio Disconnected", canTransmit: false, clearSpeakingUser: true)
        }
    }

    func pttPress() {
        guard connectionStatus == .connected, canTransmit, !isTransmitting, pttTask == nil else { return }

        isTransmitting = true
        publishStatus()
        playPTTPressSound()

        #if canImport(LiveKit)
        playbackRestoreTask?.cancel()
        playbackRestoreTask = nil
        pttTask = Task { [weak self] in
            guard let self else { return }

            do {
                try Task.checkCancellation()
                try await Task.sleep(nanoseconds: pttPressToneLeadInNanoseconds)
                try Task.checkCancellation()
                try await requestMicrophonePermissionIfNeeded()
                try Task.checkCancellation()
                try configureTransmitAudioSession()
                try await publishLocalMicTrackIfNeeded()

                guard !Task.isCancelled, isTransmitting else {
                    await muteLocalMicTrack()
                    try? configurePlaybackAudioSession()
                    await MainActor.run {
                        self.pttTask = nil
                    }
                    return
                }

                try await unmuteLocalMicTrack()
                try Task.checkCancellation()

                await publishPttState("start")

                guard !Task.isCancelled, isTransmitting else {
                    await muteLocalMicTrack()
                    try? configurePlaybackAudioSession()
                    await MainActor.run {
                        self.pttTask = nil
                    }
                    return
                }
            } catch is CancellationError {
                await publishPttState("stop")
                await resetLocalMicTrack()
                try? configurePlaybackAudioSession()
            } catch where isLiveKitCancellation(error) {
                await publishPttState("stop")
                await resetLocalMicTrack()
                try? configurePlaybackAudioSession()
            } catch {
                AppDiagnostics.error("Radio PTT failed", error: error, context: [
                    "screen": "radio",
                    "action": "ptt_press",
                    "channel": self.channelName
                ])
                await publishPttState("stop")
                await muteLocalMicTrack()
                try? configurePlaybackAudioSession()
                await MainActor.run {
                    self.isTransmitting = false
                    self.publishStatus(errorMessage: self.pttErrorMessage(for: error))
                }
            }

            await MainActor.run {
                self.pttTask = nil
            }
        }
        #endif
    }

    func pttRelease() {
        guard isTransmitting else { return }
        isTransmitting = false
        publishStatus()

        #if canImport(LiveKit)
        Task { [weak self] in
            guard let self else { return }

            await publishPttState("stop")
            await muteLocalMicTrack()
            await MainActor.run {
                self.playPTTEndSound()
            }
            schedulePlaybackAudioSessionRestore()
        }
        #endif
    }

    private func playPTTEndSound() {
        playSound(resource: "ptt-release", fileExtension: "mp3")
    }

    private func playPTTPressSound() {
        playSound(resource: "beep-1", fileExtension: "mp3")
    }

    private func playIncomingTransmissionSound() {
        playSound(resource: "ptt-incoming", fileExtension: "wav")
    }

    private func prepareRadioSounds() {
        prepareSound(resource: "beep-1", fileExtension: "mp3")
        prepareSound(resource: "ptt-release", fileExtension: "mp3")
        prepareSound(resource: "ptt-incoming", fileExtension: "wav")
    }

    private func prepareSound(resource: String, fileExtension: String) {
        let key = "\(resource).\(fileExtension)"
        guard pttAudioPlayers[key] == nil else { return }
        guard let url = Bundle.main.url(forResource: resource, withExtension: fileExtension) else {
            AppDiagnostics.warning("Radio sound file missing from app bundle", context: [
                "screen": "radio",
                "action": "prepare_sound",
                "resource": resource
            ])
            return
        }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = 1
            player.numberOfLoops = 0
            player.prepareToPlay()
            pttAudioPlayers[key] = player
        } catch {
            AppDiagnostics.warning("Radio sound prepare failed", context: [
                "screen": "radio",
                "action": "prepare_sound",
                "resource": resource,
                "error": String(describing: error)
            ])
        }
    }

    private func playSound(resource: String, fileExtension: String) {
        prepareSound(resource: resource, fileExtension: fileExtension)
        let key = "\(resource).\(fileExtension)"
        guard let player = pttAudioPlayers[key] else { return }
        player.stop()
        player.currentTime = 0
        player.volume = 1
        player.play()
    }

    private func pttErrorMessage(for error: Error) -> String {
        if let radioError = error as? RadioServiceError,
           radioError == .microphonePermissionDenied {
            return "Microphone permission is needed for push-to-talk."
        }

        return "Unable to start microphone."
    }

    private func schedulePlaybackAudioSessionRestore() {
        playbackRestoreTask?.cancel()
        playbackRestoreTask = Task { [weak self] in
            let remaining = await MainActor.run { [weak self] () -> TimeInterval in
                guard let self else { return 0 }
                return self.pttAudioPlayers.isEmpty ? 0 : 0.45
            }

            if remaining > 0 {
                try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            }

            guard !Task.isCancelled else { return }
            try? self?.configurePlaybackAudioSession()
        }
    }

    private func startTokenExpirationTimer(duration: TimeInterval) {
        DispatchQueue.main.async {
            self.tokenExpirationTimer?.invalidate()
            self.tokenExpirationTimer = Timer.scheduledTimer(withTimeInterval: duration - 60, repeats: false) { _ in
                Task {
                    await self.refreshTokenAndReconnect()
                }
            }
        }
    }

    private func refreshTokenAndReconnect() async {
        beginBackgroundTask()
        defer { endBackgroundTask() }

        guard shouldStayConnected, let currentChannelId else { return }
        let displayName = currentChannelDisplayName ?? channelName
        await connect(channelId: currentChannelId, displayName: displayName)
    }

    private func beginBackgroundTask() {
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "LiveKitRefresh") {
            self.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTaskID)
        backgroundTaskID = .invalid
    }

    private func publishStatus(
        connection: RadioConnectionStatus? = nil,
        channelName: String? = nil,
        canTransmit: Bool? = nil,
        speakingUserLabel: String? = nil,
        clearSpeakingUser: Bool = false,
        errorMessage: String? = nil
    ) {
        if let connection {
            connectionStatus = connection
        }
        if let channelName {
            self.channelName = channelName
        }
        if let canTransmit {
            self.canTransmit = canTransmit
        }
        if clearSpeakingUser {
            self.speakingUserLabel = nil
        } else if let speakingUserLabel {
            self.speakingUserLabel = speakingUserLabel
        }
        self.errorMessage = errorMessage

        let status = currentStatus
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .radioStatusDidChange,
                object: self,
                userInfo: ["status": status]
            )
        }
    }

    private func publishTalkAvailability() {
        let canTransmit = canTransmit
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .radioTalkAvailabilityDidChange,
                object: self,
                userInfo: ["canTransmit": canTransmit]
            )
        }
        publishStatus()
    }

    private func configurePlaybackAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
    }

    #if canImport(LiveKit)
    private func radioRoomOptions() -> RoomOptions {
        RoomOptions(
            defaultAudioCaptureOptions: radioAudioCaptureOptions,
            defaultAudioPublishOptions: radioAudioPublishOptions,
            stopLocalTrackOnUnpublish: false
        )
    }

    private func configureLiveKitVoiceProcessing() {
        configureRadioAudioManager()

        do {
            try AudioManager.shared.setVoiceProcessingEnabled(true)
        } catch {
            AppDiagnostics.warning("LiveKit voice processing enable failed", context: [
                "screen": "radio",
                "action": "voice_processing",
                "error": String(describing: error)
            ])
        }

        AudioManager.shared.isVoiceProcessingBypassed = false
        AudioManager.shared.isVoiceProcessingAGCEnabled = true

        if #available(iOS 17, *) {
            AudioManager.shared.isAdvancedDuckingEnabled = true
            AudioManager.shared.duckingLevel = .default
        }
    }

    private func configureRadioAudioManager() {
        do {
            try AudioManager.shared.set(microphoneMuteMode: .inputMixer)
        } catch {
            AppDiagnostics.warning("LiveKit mute mode update failed", context: [
                "screen": "radio",
                "action": "mute_mode",
                "error": String(describing: error)
            ])
        }

        AudioManager.shared.isSpeakerOutputPreferred = true
    }

    private func publishLocalMicTrackIfNeeded() async throws {
        if localAudioPublication != nil {
            return
        }

        guard let room, room.connectionState == .connected else {
            throw StatCommAPIError.invalidResponse
        }

        configureLiveKitVoiceProcessing()
        localAudioPublication = try await room.localParticipant.setMicrophone(
            enabled: true,
            captureOptions: radioAudioCaptureOptions,
            publishOptions: radioAudioPublishOptions
        )
        localAudioTrack = localAudioPublication?.track as? LocalAudioTrack
    }

    private func unmuteLocalMicTrack() async throws {
        guard let room, room.connectionState == .connected else {
            throw StatCommAPIError.invalidResponse
        }

        localAudioPublication = try await room.localParticipant.setMicrophone(
            enabled: true,
            captureOptions: radioAudioCaptureOptions,
            publishOptions: radioAudioPublishOptions
        )
        localAudioTrack = localAudioPublication?.track as? LocalAudioTrack
    }

    private func muteLocalMicTrack() async {
        guard let room else { return }
        localAudioPublication = try? await room.localParticipant.setMicrophone(enabled: false)
        localAudioTrack = localAudioPublication?.track as? LocalAudioTrack
    }

    private func resetLocalMicTrack() async {
        await releaseLocalMicTrack()
    }

    private func releaseLocalMicTrack() async {
        if let publication = localAudioPublication {
            try? await room?.localParticipant.unpublish(publication: publication)
        }

        try? await localAudioTrack?.stop()
        localAudioTrack = nil
        localAudioPublication = nil
    }

    private func isLiveKitCancellation(_ error: Error) -> Bool {
        if let liveKitError = error as? LiveKitError {
            return liveKitError.type == .cancelled
        }

        let nsError = error as NSError
        return nsError.domain == "io.livekit.swift-sdk" && nsError.code == LiveKitErrorType.cancelled.rawValue
    }

    private func requestMicrophonePermissionIfNeeded() async throws {
        let session = AVAudioSession.sharedInstance()

        switch session.recordPermission {
        case .granted:
            return
        case .denied:
            throw RadioServiceError.microphonePermissionDenied
        case .undetermined:
            let granted = await withCheckedContinuation { continuation in
                session.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }

            if !granted {
                throw RadioServiceError.microphonePermissionDenied
            }
        @unknown default:
            throw RadioServiceError.microphonePermissionDenied
        }
    }

    private func configureTransmitAudioSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers])
        try session.setActive(true)
    }

    private func publishPttState(_ state: String) async {
        guard let room, room.connectionState == .connected else { return }

        let payload: [String: Any] = [
            "type": "ptt",
            "state": state,
            "identity": String(describing: room.localParticipant.identity),
            "label": speakerDisplayLabel(for: room.localParticipant),
            "sentAt": Int(Date().timeIntervalSince1970 * 1000),
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }

        do {
            try await room.localParticipant.publish(
                data: data,
                options: DataPublishOptions(topic: pttTopic, reliable: true)
            )
        } catch {
            return
        }
    }

    private func handlePttData(_ data: Data, from participant: RemoteParticipant?, topic: String) {
        guard topic.isEmpty || topic == pttTopic,
              let participant,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["type"] as? String) == "ptt"
        else {
            return
        }

        let identity = ((json["identity"] as? String) ?? String(describing: participant.identity))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !identity.isEmpty else { return }

        if (json["state"] as? String) == "start" {
            let label = ((json["label"] as? String) ?? speakerDisplayLabel(for: participant))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let wasInactive = remotePttSpeakers[identity] == nil
            remotePttSpeakers[identity] = (label: label, updatedAt: Date())
            if wasInactive {
                DispatchQueue.main.async {
                    self.playIncomingTransmissionSound()
                    NotificationCenter.default.post(
                        name: .radioIncomingTransmissionDidStart,
                        object: self,
                        userInfo: ["speaker": label]
                    )
                }
            }
        } else if (json["state"] as? String) == "stop" {
            remotePttSpeakers.removeValue(forKey: identity)
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .radioIncomingTransmissionDidStop,
                    object: self,
                    userInfo: ["speaker": identity]
                )
            }
        }

        schedulePttStaleCheck()
        updateTalkButtonAvailability()
    }

    private func activePttSpeakerLabel() -> String? {
        removeStalePttSpeakers()
        return remotePttSpeakers.values.first?.label
    }

    private func removeStalePttSpeakers() {
        let now = Date()
        let staleSpeakers = remotePttSpeakers.filter { _, speaker in
            now.timeIntervalSince(speaker.updatedAt) > pttStaleInterval
        }
        remotePttSpeakers = remotePttSpeakers.filter { _, speaker in
            now.timeIntervalSince(speaker.updatedAt) <= pttStaleInterval
        }

        staleSpeakers.forEach { identity, _ in
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .radioIncomingTransmissionDidStop,
                    object: self,
                    userInfo: ["speaker": identity]
                )
            }
        }
    }

    private func schedulePttStaleCheck() {
        pttStaleTimer?.invalidate()

        guard !remotePttSpeakers.isEmpty else {
            pttStaleTimer = nil
            return
        }

        pttStaleTimer = Timer.scheduledTimer(withTimeInterval: pttStaleInterval + 0.25, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.removeStalePttSpeakers()
            self.updateTalkButtonAvailability()
            self.schedulePttStaleCheck()
        }
    }

    private func displayNameFromRoom(_ room: Room) -> String? {
        guard let metadata = room.localParticipant.metadata,
              let data = metadata.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let friendly = json["channel"] as? String
        else {
            return room.name
        }

        return friendly
    }
    #endif
}

#if canImport(LiveKit)
extension RadioService: RoomDelegate {
    func room(_ room: Room, didUpdateConnectionState newState: ConnectionState, from oldState: ConnectionState) {
        DispatchQueue.main.async {
            switch newState {
            case .connected:
                self.publishStatus(connection: .connected, channelName: self.channelName, canTransmit: true, clearSpeakingUser: true)
            case .connecting, .reconnecting:
                self.publishStatus(connection: .connecting, channelName: self.channelName, canTransmit: false, clearSpeakingUser: true)
            case .disconnected:
                self.publishStatus(connection: .disconnected, channelName: "Radio Disconnected", canTransmit: false, clearSpeakingUser: true)
            default:
                self.publishStatus(connection: .failed, channelName: "Radio Unavailable", canTransmit: false, clearSpeakingUser: true)
            }
        }
    }

    func room(_ room: Room, participantDidConnect participant: RemoteParticipant) {
        DispatchQueue.main.async {
            participant.delegates.add(delegate: self)
            self.updateTalkButtonAvailability()
        }
    }

    func room(_ room: Room, participantDidDisconnect participant: RemoteParticipant) {
        DispatchQueue.main.async {
            let identity = String(describing: participant.identity)
            self.remotePttSpeakers.removeValue(forKey: identity)
            self.updateTalkButtonAvailability()
        }
    }

    func room(_ room: Room, participant: RemoteParticipant?, didReceiveData data: Data, forTopic topic: String, encryptionType: EncryptionType) {
        DispatchQueue.main.async {
            self.handlePttData(data, from: participant, topic: topic)
        }
    }

    func room(_ room: Room, participant: RemoteParticipant, didSubscribeTrack track: Track, publication: RemoteTrackPublication) {
        DispatchQueue.main.async {
            participant.delegates.add(delegate: self)
            self.updateTalkButtonAvailability()
        }
    }

    private func updateTalkButtonAvailability() {
        guard connectionStatus == .connected else { return }

        if let pttSpeakerLabel = activePttSpeakerLabel() {
            speakingUserLabel = pttSpeakerLabel
            canTransmit = false
        } else {
            speakingUserLabel = nil
            canTransmit = true
        }

        publishTalkAvailability()
    }

    private func speakerDisplayLabel(for participant: Participant) -> String {
        var displayName = String(describing: participant.identity)
        var teamName: String?

        if let metadata = participant.metadata,
           let data = metadata.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            displayName = (json["name"] as? String)
                ?? (json["displayName"] as? String)
                ?? displayName
            teamName = json["team"] as? String
        }

        let cleanedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedTeam = teamName?.trimmingCharacters(in: .whitespacesAndNewlines)

        if let cleanedTeam, !cleanedTeam.isEmpty {
            return "\(cleanedName) • \(cleanedTeam)"
        }

        return cleanedName
    }
}

extension RadioService: ParticipantDelegate {
    func participant(_ participant: Participant, didUpdateIsSpeaking isSpeaking: Bool) {
        DispatchQueue.main.async {
            self.updateTalkButtonAvailability()
        }
    }
}
#endif
