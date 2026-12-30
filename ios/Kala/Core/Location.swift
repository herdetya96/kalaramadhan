import CoreLocation
import Observation

@Observable final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []
    /// Degrees from true north, once the compass reports.
    private(set) var heading: Double?
    private(set) var denied = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        denied = [.denied, .restricted].contains(manager.authorizationStatus)
    }

    /// Asks for permission when needed. Nil when refused or unavailable.
    func locate() async -> CLLocation? {
        if [.denied, .restricted].contains(manager.authorizationStatus) { return nil }
        return await withCheckedContinuation { c in
            waiting.append(c)
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { manager.requestLocation() }
        }
    }

    func startCompass() { manager.startUpdatingHeading() }
    func stopCompass() { manager.stopUpdatingHeading(); heading = nil }

    private func finish(_ location: CLLocation?) {
        waiting.forEach { $0.resume(returning: location) }
        waiting = []
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        denied = [.denied, .restricted].contains(manager.authorizationStatus)
        guard !waiting.isEmpty, manager.authorizationStatus != .notDetermined else { return }
        if denied { finish(nil) } else { manager.requestLocation() }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { finish(locations.last) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(nil) }
    func locationManager(_ manager: CLLocationManager, didUpdateHeading new: CLHeading) {
        guard new.headingAccuracy >= 0 else { return }
        heading = new.trueHeading >= 0 ? new.trueHeading : new.magneticHeading
    }
}

enum Qibla {
    /// Initial great-circle bearing to the Kaaba, in degrees from true north.
    static func bearing(from c: Coords) -> Double {
        let rad = Double.pi / 180
        let kaaba = (lat: 21.4225 * rad, lon: 39.8262 * rad)
        let lat = c.lat * rad, d = kaaba.lon - c.lon * rad
        let angle = atan2(sin(d), cos(lat) * tan(kaaba.lat) - sin(lat) * cos(d)) / rad
        return (angle + 360).truncatingRemainder(dividingBy: 360)
    }
}
