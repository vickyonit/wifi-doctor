import CoreLocation

/// macOS only reveals Wi-Fi network names to apps with location permission.
/// The app never reads a location; names just let it tell your own mesh apart from neighbours.
@MainActor
final class LocationPermission: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published private(set) var status: CLAuthorizationStatus

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
    }

    var granted: Bool { status == .authorizedAlways || status == .authorized }
    var undecided: Bool { status == .notDetermined }

    func request() { manager.requestWhenInUseAuthorization() }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.status = status }
    }
}
