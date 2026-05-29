import Foundation
import OneSignalFramework

enum PushNotificationCoordinator {
    static func syncExternalUserId() {
        let userId = UserDefaults.standard.integer(forKey: "userId")
        guard userId > 0 else {
            print("🔕 OneSignal external_id sync skipped — no saved user id")
            return
        }

        let externalId = "\(userId)"
        OneSignal.login(externalId)
        print("🔔 OneSignal external_id synced: \(externalId)")
    }

    static func logout() {
        OneSignal.logout()
        print("🔕 OneSignal logged out")
    }
}
