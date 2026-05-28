//
//  SceneDelegate.swift
//  StatComm
//
//  Created by Chris Lee on 7/4/25.
//

import UIKit
import OneSignalFramework
import AVKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    var heartbeatTimer: Timer?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let _ = (scene as? UIWindowScene) else { return }
    }

    func sceneDidDisconnect(_ scene: UIScene) {}

    func sceneDidBecomeActive(_ scene: UIScene) {
        startHeartbeatTimer()
    }

    func sceneWillResignActive(_ scene: UIScene) {
        stopHeartbeatTimer()
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        Task {
            if SecureStore.loginToken != nil {
                let isValid = await StatCommAPI.shared.validateToken()

                await MainActor.run {
                    if isValid {
                        let userId = UserDefaults.standard.integer(forKey: "userId")
                        if userId > 0 {
                            OneSignal.login("\(userId)")
                        }

                        if UserDefaults.standard.bool(forKey: "sendLocation") {
                            LocationCoordinator.shared.start()
                        }

                        // ✅ Only reconnect if manually connected before AND not already connected
                        if UserDefaults.standard.bool(forKey: "liveKitWasManuallyConnected"),
                           StatCommAPI.shared.room?.connectionState != .connected,
                           UIApplication.shared.applicationState == .active,
                           !AVAudioSession.sharedInstance().isOtherAudioPlaying {

                            let channelId = UserDefaults.standard.integer(forKey: "radioChannel")
                            Task {
                                await StatCommAPI.shared.connectToLiveKit(
                                    channelId: String(channelId),
                                    onConnected: { _ in },
                                    onFailure: { print("❌ Failed reconnecting LiveKit") }
                                )
                            }
                        }

                        // Perform loginSuccess segue
                        if let rootVC = window?.rootViewController {
                            self.performLoginSuccessSegue(from: rootVC)
                        }
                    } else {
                        print("❌ Token invalid")
                    }
                }
            } else {
                print("❌ No token in UserDefaults")
            }
        }
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        if UserDefaults.standard.bool(forKey: "sendLocation") {
            LocationCoordinator.shared.start()
        }

        let appDelegate = UIApplication.shared.delegate as? AppDelegate
        appDelegate?.scheduleNextHeartbeat()
        appDelegate?.scheduleNextTokenRefresh()
    }

    private func performLoginSuccessSegue(from rootVC: UIViewController) {
        if let nav = rootVC as? UINavigationController,
           let visibleVC = nav.visibleViewController {
            visibleVC.performSegue(withIdentifier: "loginSuccess", sender: visibleVC)
        } else {
            rootVC.performSegue(withIdentifier: "loginSuccess", sender: rootVC)
        }
    }

    func startHeartbeatTimer() {
        stopHeartbeatTimer()

        StatCommAPI.shared.sendHeartbeat()

        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { _ in
            StatCommAPI.shared.sendHeartbeat()
        }

        print("🟢 Heartbeat timer started (foreground)")
    }

    func stopHeartbeatTimer() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        print("🔴 Heartbeat timer stopped")
    }
}
