import CoreLocation
import Relay
import SwiftUI
import UIKit

/// Value of a launch argument such as `-rtsp <url>`.
func argument(_ name: String) -> String? {
    let arguments = ProcessInfo.processInfo.arguments
    guard let i = arguments.firstIndex(of: "-" + name), i + 1 < arguments.count else { return nil }
    return arguments[i + 1]
}

/// Holds a location session, set up like the CloudTAK location plugin, so the app keeps
/// running with the screen locked.
final class LocationKeeper: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()

    func start() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

final class Model: ObservableObject {
    @Published var text = "no rtsp and srt arguments"
    private let location = LocationKeeper()
    private var timer: Timer?
    private var ticks = 0
    /// The app state every 30 s, as evidence for a screen-locked run.
    @Published var history = ""

    private func note() {
        ticks += 1
        guard ticks % 30 == 1 else { return }
        let names = ["active", "inactive", "background"]
        let app = UIApplication.shared
        history += "\(ISO8601DateFormatter().string(from: Date())) state=\(names[app.applicationState.rawValue])"
            + " unlocked=\(app.isProtectedDataAvailable) \(RelayStatus())\n"
    }

    init() {
        guard let rtsp = argument("rtsp"), let srt = argument("srt") else { return }
        // so the screen-on runs stay screen on; locking the phone still works
        UIApplication.shared.isIdleTimerDisabled = true
        if argument("background") != "off" { location.start() }

        var error: NSError?
        if !RelayStart(rtsp, srt, &error) {
            text = "start failed: \(error?.localizedDescription ?? "unknown")"
            return
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.text = RelayStatus()
            self?.note()
        }
    }
}

@main
struct RelaySpikeApp: App {
    @StateObject private var model = Model()

    var body: some Scene {
        WindowGroup {
            VStack {
                Text(model.text)
                    .accessibilityIdentifier("status")
                ScrollView {
                    Text(model.history)
                        .accessibilityIdentifier("history")
                }
            }
            .font(.system(.footnote, design: .monospaced))
            .padding()
        }
    }
}
