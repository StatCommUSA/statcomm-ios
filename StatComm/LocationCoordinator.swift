import CoreLocation

class LocationCoordinator: NSObject, CLLocationManagerDelegate {
    static let shared = LocationCoordinator()

    private let locationManager = CLLocationManager()

    override private init() {
        super.init()

        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 25 // 🔧 Lower for testing; adjust later
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
        locationManager.showsBackgroundLocationIndicator = true // ✅ Optional but good
    }

    func start() {
        let sendLocation = UserDefaults.standard.bool(forKey: "sendLocation")
        if !sendLocation {
            print("⛔️ sendLocation disabled in UserDefaults — not starting location updates")
            return
        }

        let status = CLLocationManager.authorizationStatus()
        print("📍 Current location authorization status: \(status.rawValue)")

        if status != .authorizedAlways {
            print("⚠️ Location access is NOT set to 'Always'. Background location may not work properly.")
        }

        locationManager.requestAlwaysAuthorization()
        locationManager.startUpdatingLocation()
        print("🟢 Location updates started")
    }

    func stop() {
        locationManager.stopUpdatingLocation()
        print("🔴 Location updates stopped")
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        print("🔐 Authorization changed: \(CLLocationManager.authorizationStatus().rawValue)")

        if CLLocationManager.authorizationStatus() == .authorizedAlways {
            print("✅ Authorized Always — location updates should work in background")
        } else if CLLocationManager.authorizationStatus() == .authorizedWhenInUse {
            print("⚠️ Authorized When In Use — background updates will NOT work")
        } else if CLLocationManager.authorizationStatus() == .denied {
            print("❌ Location permission DENIED")
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latestLocation = locations.last else { return }

        let latitude = latestLocation.coordinate.latitude
        let longitude = latestLocation.coordinate.longitude

        print("📡 Location update: \(latitude), \(longitude)")

        Task {
            await StatCommAPI.shared.updateLocation(latitude: latitude, longitude: longitude)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("❌ Location update failed: \(error.localizedDescription)")
    }
}
