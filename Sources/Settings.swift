import AppKit
import Carbon

struct Profile: Codable, Equatable {
    var step = 100.0    // pixels par cran
    var duration = 0.4  // secondes
    var curve = Curve.fluid
    var accel = 0.5     // 0 = aucune, 1 = forte
    var reverse = false
}

struct AppRule: Codable, Equatable, Identifiable {
    enum Mode: String, Codable, CaseIterable { case off, base, custom }
    var id: String // identifiant de l'appli
    var mode = Mode.off
    var profile = Profile()
}

struct Settings: Codable, Equatable {
    var enabled = true
    var base = Profile()
    var apps: [AppRule] = []
    var gameMode = true
    var shortcut: Shortcut? = .standard

    /// Réglages à appliquer à une appli, ou nil si Glide doit laisser la molette telle quelle.
    func profile(for id: String?, isGame: Bool) -> Profile? {
        guard enabled else { return nil }
        if let id, let rule = apps.first(where: { $0.id == id }) { // un choix explicite passe avant le mode jeu
            switch rule.mode {
            case .off: return nil
            case .base: return base
            case .custom: return rule.profile
            }
        }
        return gameMode && isGame ? nil : base
    }
}

final class Store: ObservableObject {
    static let key = "settings"
    @Published var s: Settings { didSet { if s != oldValue { save() } } }

    init() {
        s = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: Self.key) }

    func toggleRule(off id: String) {
        if let i = s.apps.firstIndex(where: { $0.id == id }) { s.apps.remove(at: i) }
        else { s.apps.append(AppRule(id: id, mode: .off)) }
    }
}

// MARK: - Raccourci global (repris de Drawer)

/// Une touche + au moins ⌘, ⌥ ou ⌃. `key` = ce qui est écrit sur la touche (AZERTY compris).
struct Shortcut: Codable, Equatable {
    var keyCode: Int
    var modifiers: UInt
    var key: String

    static let standard = Shortcut(keyCode: kVK_ANSI_S,
                                   modifiers: NSEvent.ModifierFlags([.control, .option]).rawValue, key: "S")

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var display: String {
        (flags.contains(.control) ? "⌃" : "") + (flags.contains(.option) ? "⌥" : "")
            + (flags.contains(.shift) ? "⇧" : "") + (flags.contains(.command) ? "⌘" : "") + key
    }

    var carbon: Int {
        (flags.contains(.command) ? cmdKey : 0) | (flags.contains(.option) ? optionKey : 0)
            | (flags.contains(.control) ? controlKey : 0) | (flags.contains(.shift) ? shiftKey : 0)
    }

    init(keyCode: Int, modifiers: UInt, key: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.key = key
    }

    /// nil sans ⌘, ⌥ ni ⌃ : une lettre seule empêcherait d'écrire.
    init?(event e: NSEvent) {
        let f = e.modifierFlags.intersection([.command, .option, .control, .shift])
        guard !f.isDisjoint(with: [.command, .option, .control]) else { return nil }
        let special: [UInt16: String] = [
            49: String(localized: "Espace"), 36: "↩", 48: "⇥", 51: "⌫", 117: "⌦", 123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        self.init(keyCode: Int(e.keyCode), modifiers: f.rawValue,
                  key: special[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "?").uppercased())
    }
}

/// API Carbon : raccourci global sans autorisation particulière.
final class HotKey {
    private static var action: (() -> Void)?
    private var ref: EventHotKeyRef?

    init(action: @escaping () -> Void) {
        HotKey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in HotKey.action?(); return noErr }, 1, &spec, nil, nil)
    }

    /// Remplace le raccourci ; nil le coupe. Faux si une autre appli l'a déjà pris.
    @discardableResult
    func register(_ s: Shortcut?) -> Bool {
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        guard let s else { return true }
        let id = EventHotKeyID(signature: OSType(0x474C_5353), id: 1)
        return RegisterEventHotKey(UInt32(s.keyCode), UInt32(s.carbon), id, GetApplicationEventTarget(), 0, &ref) == noErr
    }
}

final class ShortcutModel: ObservableObject {
    @Published private(set) var recording = false
    @Published private(set) var error: String?
    private let hotKey: HotKey
    private let store: Store
    private var monitor: Any?

    init(hotKey: HotKey, store: Store) {
        self.hotKey = hotKey
        self.store = store
        registerCurrent()
    }

    var current: Shortcut? { store.s.shortcut }

    private func registerCurrent() {
        error = hotKey.register(current) ? nil : String(localized: "\(current?.display ?? "") est déjà pris par une autre appli.")
    }

    func start() {
        guard !recording else { return }
        recording = true
        error = nil
        hotKey.register(nil) // sinon l'ancien raccourci basculerait au lieu d'être enregistré
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in self?.capture(e); return nil }
    }

    func stop() {
        guard recording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        registerCurrent()
    }

    func set(_ s: Shortcut?) {
        guard hotKey.register(s) else {
            error = String(localized: "\(s?.display ?? "") est déjà pris par une autre appli.")
            hotKey.register(recording ? nil : current) // hors enregistrement, on garde l'ancien
            return
        }
        store.s.shortcut = s
        error = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }

    private func capture(_ e: NSEvent) {
        if e.keyCode == 53, e.modifierFlags.isDisjoint(with: [.command, .option, .control]) { stop(); return } // Échap
        guard let s = Shortcut(event: e) else { error = String(localized: "Au moins deux touches, dont ⌘, ⌥ ou ⌃."); return }
        set(s)
    }
}
