import Foundation
import UIKit

#if canImport(OneSignalFramework)
import OneSignalFramework
#endif

#if canImport(OneSignalUser)
import OneSignalUser
#endif

enum PushNotificationCoordinator {
    private static let appId = "8fa2e331-01ed-4138-b653-75ec095b3e04"

    #if canImport(OneSignalFramework) && canImport(OneSignalUser)
    private static let identityObserver = OneSignalIdentityObserver()
    private static let clickListener = OneSignalCommunicationClickListener()
    private static var didInstallObservers = false
    private static var pendingExternalUserId: String?
    private static var lastSyncedExternalUserId: String?
    private static var retryWorkItem: DispatchWorkItem?
    private static var retryCount = 0
    #endif

    static func initialize(launchOptions: [UIApplication.LaunchOptionsKey: Any]?) {
        #if canImport(OneSignalFramework) && canImport(OneSignalUser)
        OneSignal.initialize(appId, withLaunchOptions: launchOptions)

        installObserversIfNeeded()
        OneSignal.Notifications.requestPermission({ _ in
            syncExternalUserId()
        }, fallbackToSettings: true)
        syncExternalUserId()
        #endif
    }

    static func syncExternalUserId() {
        let userId = UserDefaults.standard.integer(forKey: "userId")
        guard userId > 0 else { return }

        #if canImport(OneSignalFramework) && canImport(OneSignalUser)
        DispatchQueue.main.async {
            syncExternalUserIdOnMain("\(userId)")
        }
        #endif
    }

    static func logout() {
        #if canImport(OneSignalFramework) && canImport(OneSignalUser)
        retryWorkItem?.cancel()
        retryWorkItem = nil
        retryCount = 0
        pendingExternalUserId = nil
        lastSyncedExternalUserId = nil
        OneSignal.logout()
        #endif
    }

    #if canImport(OneSignalFramework) && canImport(OneSignalUser)
    fileprivate static func retryPendingExternalUserId() {
        guard let pendingExternalUserId else { return }

        if Thread.isMainThread {
            syncExternalUserIdOnMain(pendingExternalUserId)
        } else {
            DispatchQueue.main.async {
                syncExternalUserIdOnMain(pendingExternalUserId)
            }
        }
    }

    private static func installObserversIfNeeded() {
        guard !didInstallObservers else { return }

        OneSignal.User.addObserver(identityObserver)
        OneSignal.User.pushSubscription.addObserver(identityObserver)
        OneSignal.Notifications.addClickListener(clickListener)
        OneSignal.Notifications.addForegroundLifecycleListener(clickListener)
        didInstallObservers = true
    }

    private static func syncExternalUserIdOnMain(_ externalUserId: String) {
        installObserversIfNeeded()
        pendingExternalUserId = externalUserId

        guard OneSignal.User.externalId != externalUserId else {
            retryWorkItem?.cancel()
            retryWorkItem = nil
            retryCount = 0
            lastSyncedExternalUserId = externalUserId
            return
        }

        guard OneSignal.User.onesignalId != nil else {
            scheduleRetry()
            return
        }

        retryWorkItem?.cancel()
        retryWorkItem = nil
        retryCount = 0

        guard lastSyncedExternalUserId != externalUserId else { return }

        OneSignal.login(externalUserId)
        lastSyncedExternalUserId = externalUserId
    }

    private static func scheduleRetry() {
        guard retryWorkItem == nil, retryCount < 10 else { return }

        retryCount += 1
        let workItem = DispatchWorkItem {
            retryWorkItem = nil
            retryPendingExternalUserId()
        }
        retryWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }
    #endif
}

#if canImport(OneSignalFramework) && canImport(OneSignalUser)
private final class OneSignalIdentityObserver: NSObject, OSUserStateObserver, OSPushSubscriptionObserver {
    func onUserStateDidChange(state: OSUserChangedState) {
        PushNotificationCoordinator.retryPendingExternalUserId()
    }

    func onPushSubscriptionDidChange(state: OSPushSubscriptionChangedState) {
        PushNotificationCoordinator.retryPendingExternalUserId()
    }
}

private final class OneSignalCommunicationClickListener: NSObject, OSNotificationClickListener, OSNotificationLifecycleListener {
    func onClick(event: OSNotificationClickEvent) {
        handle(notification: event.notification)
    }

    func onWillDisplay(event: OSNotificationWillDisplayEvent) {
        handle(notification: event.notification)
    }

    private func handle(notification: OSNotification) {
        guard
            let data = notification.additionalData,
            let type = data["type"] as? String,
            ["consult_request", "verbal_report_request"].contains(type),
            let requestId = Self.intValue(data["communication_request_id"])
        else { return }

        let patientId = Self.intValue(data["patient_id"])

        Task { @MainActor in
            CommunicationRequestCoordinator.shared.receive(PendingCommunicationRequest(
                id: requestId,
                type: type,
                patientId: patientId
            ))
        }
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int {
            return int
        }
        if let string = value as? String {
            return Int(string)
        }
        if let number = value as? NSNumber {
            return number.intValue
        }
        return nil
    }
}
#endif
