import UIKit

@MainActor
enum AppSessionRouter {
    static func routeAuthenticatedSession(from window: UIWindow?) {
        guard let window else { return }

        if UserDefaults.standard.bool(forKey: "userNeedsProfileCompletion") {
            showRequiredProfileCompletion(on: window)
            return
        }

        showMainApp(on: window)
    }

    static func showMainApp(on window: UIWindow?) {
        guard let window else { return }
        window.rootViewController = MainTabBarController()
        window.makeKeyAndVisible()
        EMSLocationUpdateManager.shared.refreshEligibility()
    }

    private static func showRequiredProfileCompletion(on window: UIWindow) {
        let profile = ProfileViewController()
        profile.isRequiredCompletion = true
        profile.onProfileCompleted = { [weak window] in
            showMainApp(on: window)
        }

        let navigationController = UINavigationController(rootViewController: profile)
        navigationController.isModalInPresentation = true
        window.rootViewController = navigationController
        window.makeKeyAndVisible()
    }
}
