//
//  AppDelegate.swift
//  StatComm
//
//  Created by Chris Lee on 7/4/25.
//

import UIKit
import BackgroundTasks
import OneSignalFramework
import AVFoundation


@main
class AppDelegate: UIResponder, UIApplicationDelegate {



    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Register background task
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "StatComm.StatComm.heartbeat",
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.handleHeartbeatBackgroundTask(task: refreshTask)
        }
        
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default)
            // 🔕 Do NOT call setActive here — LiveKit will activate it later
        } catch {
            print("❌ Failed to configure AVAudioSession category on launch: \(error)")
        }

        
        StatCommAPI.shared.shouldBeConnectedToLiveKit = false
        
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "StatComm.StatComm.tokenrefresh",
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.handleTokenRefreshBackgroundTask(task: refreshTask)
        }
        
        scheduleNextHeartbeat()
        scheduleNextTokenRefresh()
        
        OneSignal.initialize(
            "8fa2e331-01ed-4138-b653-75ec095b3e04",  // <-- Your actual app ID
            withLaunchOptions: launchOptions
        )
        
        OneSignal.Notifications.requestPermission({ accepted in
            print("🔔 Push permission accepted: \(accepted)")
        }, fallbackToSettings: true)

        print("📡 OneSignal.initialize called")

        return true
    }

    // MARK: UISceneSession Lifecycle

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }
    
    
    func handleHeartbeatBackgroundTask(task: BGAppRefreshTask) {
        scheduleNextHeartbeat() // schedule next one

        StatCommAPI.shared.sendHeartbeat()

        task.setTaskCompleted(success: true)
    }
    
    func scheduleNextHeartbeat() {
        let request = BGAppRefreshTaskRequest(identifier: "StatComm.StatComm.heartbeat")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 180) // ⏱ 3 minutes

        do {
            try BGTaskScheduler.shared.submit(request)
            print("📅 Background heartbeat scheduled")
        } catch {
            print("❌ Failed to schedule heartbeat: \(error.localizedDescription)")
        }
    }
    
    func handleTokenRefreshBackgroundTask(task: BGAppRefreshTask) {
        scheduleNextTokenRefresh() // schedule next run

        Task {
            await StatCommAPI.shared.refreshLiveKitToken()
            task.setTaskCompleted(success: true)
        }
    }
    
    func scheduleNextTokenRefresh() {
        guard let room = StatCommAPI.shared.room,
              room.connectionState == .connected else {
            print("⛔️ Skipping token refresh scheduling — LiveKit not connected")
            return
        }

        let request = BGAppRefreshTaskRequest(identifier: "StatComm.StatComm.tokenrefresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 25 * 60) // 🔁 Every 25 minutes

        do {
            try BGTaskScheduler.shared.submit(request)
            print("🔄 Background token refresh scheduled")
        } catch {
            print("❌ Failed to schedule token refresh: \(error.localizedDescription)")
        }
    }


}

