import UIKit
import UserNotifications

// Godot and Swift share two process-local flags. Only the user's preference
// persists. Delivery is owned by iOS even when the game is no longer running.
private final class BeltReminder {
    static let shared = BeltReminder()
    private let center = UNUserNotificationCenter.current()
    private let key = "belt_defense"
    private var timer: Timer?
    private var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    func install() {
        guard timer == nil else { return }
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(returned), name: UIApplication.didBecomeActiveNotification, object: nil)
        nc.addObserver(self, selector: #selector(left), name: UIApplication.didEnterBackgroundNotification, object: nil)
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let request = getenv("GRILL_BELT_REQUEST"), String(cString: request) == "toggle" else { return }
            unsetenv("GRILL_BELT_REQUEST")
            self?.toggle()
        }
        timer?.tolerance = 0.1
        returned()
    }

    private func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [key])
        center.removeDeliveredNotifications(withIdentifiers: [key])
    }

    @objc private func returned() {
        cancel()
        refresh()
    }

    private func refresh() {
        center.getNotificationSettings { settings in
            DispatchQueue.main.async {
                let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
                setenv("GRILL_BELT_STATE", self.enabled ? (allowed ? "on" : "blocked") : "off", 1)
            }
        }
    }

    private func toggle() {
        center.getNotificationSettings { settings in
            DispatchQueue.main.async {
                if self.enabled && settings.authorizationStatus != .denied {
                    self.enabled = false
                    self.cancel()
                    self.refresh()
                } else if settings.authorizationStatus == .denied {
                    self.enabled = true
                    self.refresh()
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } else {
                    self.center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                        DispatchQueue.main.async {
                            self.enabled = granted
                            self.refresh()
                        }
                    }
                }
            }
        }
    }

    @objc private func left() {
        guard enabled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Grill Boxing"
        // Russian for phones set to Russian or Ukrainian, English otherwise (same rule as the game).
        let ru = ["ru", "uk"].contains(String((Locale.preferredLanguages.first ?? "en").prefix(2)))
        content.body = ru ? "Эй, чемпион! Ты давно не защищал свой пояс. Пора на ринг!" : "Hey, champ! You haven't defended your belt in a while. Time to get in the ring!"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3 * 24 * 60 * 60, repeats: false)
        center.add(UNNotificationRequest(identifier: key, content: content, trigger: trigger))
    }
}

@_cdecl("grill_install_reminder")
public func grillInstallReminder() {
    DispatchQueue.main.async { BeltReminder.shared.install() }
}
