import AppKit
import QuartzCore

/// Intercepte la molette des souris classiques et la remplace par un défilement animé.
final class Scroller {
    static let marker: Int64 = 0x6C15_5E // marque nos propres événements pour les laisser passer
    private let store: Store
    private var tap: CFMachPort?
    private var y = Axis(), x = Axis()
    private var timer: Timer?
    private var profile = Profile() // réglages du geste en cours
    private var lastTick = 0.0, lastNotch = 0.0, lastDir = 0, streak = 0
    private var gameCache: [pid_t: Bool] = [:]

    init(store: Store) {
        self.store = store
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.gameCache[app.processIdentifier] = nil
            }
        }
    }

    var running: Bool { tap != nil }

    func start() -> Bool {
        if tap != nil { return true }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.scrollWheel.rawValue),
            callback: { _, type, event, ref in
                Unmanaged<Scroller>.fromOpaque(ref!).takeUnretainedValue().handle(type, event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false } // pas encore d'accessibilité
        self.tap = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        return true
    }

    /// Coupe net l'animation en cours (Glide désactivée).
    func stop() {
        timer?.invalidate(); timer = nil
        y = Axis(); x = Axis()
    }

    private func handle(_ type: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(e)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        guard type == .scrollWheel,
              store.s.enabled,
              e.getIntegerValueField(.eventSourceUserData) != Self.marker,
              e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0, // trackpad, Magic Mouse : déjà fluides
              e.flags.isDisjoint(with: [.maskCommand, .maskAlternate, .maskControl]) // zoom & co
        else { return pass }

        func sign(_ f: CGEventField) -> Int { let v = e.getDoubleValueField(f); return v > 0 ? 1 : v < 0 ? -1 : 0 }
        var dy = sign(.scrollWheelEventFixedPtDeltaAxis1), dx = sign(.scrollWheelEventFixedPtDeltaAxis2)
        if e.flags.contains(.maskShift), dx == 0 { (dx, dy) = (dy, 0) } // ⇧ + molette = horizontal
        if dx == 0, dy == 0 { return pass }

        // Nouveau geste : on regarde quelle appli est sous la souris (là où le défilement arrivera).
        if y.idle, x.idle {
            let app = appUnderCursor(e)
            guard let p = store.s.profile(for: app?.bundleIdentifier, isGame: app.map(isGame) ?? false)
            else { return pass }
            profile = p
        }
        if profile.reverse { dx = -dx; dy = -dy }

        // shortcut: un événement = un cran ; une molette haute résolution (Logitech Options) irait trop vite, réduire alors la distance.
        let dir = dy != 0 ? dy : dx * 2
        let now = CACurrentMediaTime()
        streak = (dir == lastDir && now - lastNotch < 0.08) ? streak + 1 : 0
        lastNotch = now; lastDir = dir
        let px = profile.step * accelMultiplier(streak: streak, amount: profile.accel)
        dbg("cran dy=\(dy) dx=\(dx) px=\(px) app=\(String(describing: appUnderCursor(e)?.bundleIdentifier))")
        if dy != 0 { y.push(Double(dy) * px, curve: profile.curve) }
        if dx != 0 { x.push(Double(dx) * px, curve: profile.curve) }
        startTimer()
        return nil
    }

    private func startTimer() {
        guard timer == nil else { return }
        lastTick = CACurrentMediaTime()
        // shortcut: minuterie à 120 Hz plutôt qu'un display link ; suffisant tant que ça ne saccade pas.
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let dt = min(now - lastTick, 0.1) // après un blocage, on reprend sans grand saut
        lastTick = now
        let wy = y.step(dt: dt, duration: profile.duration, curve: profile.curve)
        let wx = x.step(dt: dt, duration: profile.duration, curve: profile.curve)
        if wy != 0 || wx != 0,
           let ev = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: wy, wheel2: wx, wheel3: 0) {
            ev.location = CGEvent(source: nil)?.location ?? .zero
            ev.flags = [] // sinon ⇧ encore tenu ferait re-basculer l'axe dans l'appli
            ev.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            ev.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            ev.post(tap: .cgSessionEventTap)
            dbg("envoi \(wy) \(wx) à \(ev.location)")
        }
        if y.idle, x.idle { stop() }
    }

    /// Appli qui va recevoir le défilement : macOS indique la fenêtre visée dans l'événement lui-même.
    private func appUnderCursor(_ e: CGEvent) -> NSRunningApplication? {
        for field in [CGEventField.mouseEventWindowUnderMousePointerThatCanHandleThisEvent, .mouseEventWindowUnderMousePointer] {
            let id = CGWindowID(truncatingIfNeeded: e.getIntegerValueField(field))
            guard id != 0,
                  let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t
            else { continue }
            return NSRunningApplication(processIdentifier: pid)
        }
        return NSWorkspace.shared.frontmostApplication
    }

    private func isGame(_ app: NSRunningApplication) -> Bool {
        if let v = gameCache[app.processIdentifier] { return v }
        let v = Self.looksLikeGame(path: app.bundleURL?.path,
                                   category: app.bundleURL.flatMap { Bundle(url: $0) }?
                                       .object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String)
        gameCache[app.processIdentifier] = v
        return v
    }

    /// Catégorie « jeux » déclarée par l'appli, ou installée par Steam.
    static func looksLikeGame(path: String?, category: String?) -> Bool {
        if let path, path.contains("/steamapps/") { return true }
        guard let c = category?.lowercased() else { return false }
        return c.hasPrefix("public.app-category.") && c.hasSuffix("games")
    }
}

let debugOn = ProcessInfo.processInfo.environment["GLIDE_DEBUG"] != nil
func dbg(_ s: @autoclosure () -> String) { if debugOn { FileHandle.standardError.write((s() + "\n").data(using: .utf8)!) } }
