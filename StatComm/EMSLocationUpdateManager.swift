import CoreLocation
import UIKit

@MainActor
final class EMSLocationUpdateManager: NSObject {
    static let shared = EMSLocationUpdateManager()

    private let locationManager = CLLocationManager()
    private var shouldMonitor = false
    private var isCheckingEligibility = false

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        locationManager.activityType = .automotiveNavigation
        locationManager.pausesLocationUpdatesAutomatically = true
    }

    func refreshEligibility() {
        guard !isCheckingEligibility else { return }

        guard isEMSUser, SecureStore.loginToken != nil else {
            stopMonitoring()
            return
        }

        isCheckingEligibility = true
        Task { [weak self] in
            do {
                let dashboard = try await StatCommAPI.shared.fetchDashboard()
                await MainActor.run {
                    self?.isCheckingEligibility = false
                    dashboard.count > 0 ? self?.startMonitoringIfAuthorized() : self?.stopMonitoring()
                }
            } catch {
                await MainActor.run {
                    self?.isCheckingEligibility = false
                }
            }
        }
    }

    func updateActivePatientState(_ hasActivePatient: Bool) {
        guard isEMSUser else {
            stopMonitoring()
            return
        }

        hasActivePatient ? startMonitoringIfAuthorized() : stopMonitoring()
    }

    private var isEMSUser: Bool {
        let role = UserDefaults.standard.string(forKey: "userRole")
        return role == "Paramedic" || role == "Paramedic Administrator"
    }

    private func startMonitoringIfAuthorized() {
        shouldMonitor = true

        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestAlwaysAuthorization()
        case .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
            startSignificantChangeMonitoring()
        case .authorizedAlways:
            startSignificantChangeMonitoring()
        case .denied, .restricted:
            stopMonitoring()
        @unknown default:
            stopMonitoring()
        }
    }

    private func startSignificantChangeMonitoring() {
        guard CLLocationManager.significantLocationChangeMonitoringAvailable() else { return }
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.startMonitoringSignificantLocationChanges()
    }

    private func stopMonitoring() {
        shouldMonitor = false
        locationManager.stopMonitoringSignificantLocationChanges()
        locationManager.allowsBackgroundLocationUpdates = false
    }

    private func submitLocationIfStillEligible(_ location: CLLocation) {
        guard isEMSUser, SecureStore.loginToken != nil else {
            stopMonitoring()
            return
        }

        Task {
            do {
                let dashboard = try await StatCommAPI.shared.fetchDashboard()
                guard dashboard.count > 0 else {
                    await MainActor.run { self.stopMonitoring() }
                    return
                }

                try await StatCommAPI.shared.updateLocation(
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude
                )
            } catch {
                return
            }
        }
    }
}

extension EMSLocationUpdateManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard shouldMonitor else { return }
            startMonitoringIfAuthorized()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            submitLocationIfStillEligible(location)
        }
    }
}
