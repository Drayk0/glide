import AppKit
import ApplicationServices
import Combine
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let store = Store()
    lazy var scroller = Scroller(store: store)
    let toast = Toast()
    private let updates = Updates()
    var hotKey: HotKey!
    var shortcut: ShortcutModel!
    var settings: SettingsWindow!
    var item: NSStatusItem!
    var bag: AnyCancellable?

    func applicationDidFinishLaunching(_ n: Notification) {
        if moveToApplications() { return }
        if !UserDefaults.standard.bool(forKey: "setupDone") { // premier lancement : ouverture au démarrage d'office
            UserDefaults.standard.set(true, forKey: "setupDone")
            try? SMAppService.mainApp.register()
        }
        for k in ["enabled", "step", "duration", "accel", "reverse", "excluded"] { // réglages de la toute première version
            UserDefaults.standard.removeObject(forKey: k)
        }
        hotKey = HotKey { [weak self] in self?.toggleFromHotKey() }
        shortcut = ShortcutModel(hotKey: hotKey, store: store)
        settings = SettingsWindow(onClose: { [unowned self] in shortcut.stop() }) { [unowned self] in
            AnyView(SettingsView(store: store, shortcut: shortcut, axGranted: { AXIsProcessTrusted() },
                                 updates: updates, uninstall: { [unowned self] in uninstall() }))
        }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "Glide")
        let menu = NSMenu(); menu.delegate = self
        item.menu = menu

        var wasOn = store.s.enabled
        bag = store.$s.receive(on: RunLoop.main).sink { [weak self] s in
            if wasOn, !s.enabled { self?.scroller.stop() }
            wasOn = s.enabled
            self?.updateIcon()
        }

        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(opts)
        if !scroller.start() { // on montre quoi faire, et on réessaie jusqu'à ce que l'accès soit accordé
            settings.show()
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
                guard let self, scroller.start() else { return }
                t.invalidate()
                updateIcon()
                toast.show(String(localized: "Glide est prêt"), on: true)
            }
        }
        updateIcon()
        updates.isIdle = { [weak self] in self.map { !$0.settings.isVisible && NSApp.modalWindow == nil } ?? false }
        updates.start()
        dbg("démarrage AX=\(AXIsProcessTrusted()) post=\(CGPreflightPostEventAccess()) listen=\(CGPreflightListenEventAccess()) tap=\(scroller.running)")
    }

    /// Hors du dossier Applications (Téléchargements, appli « isolée » par macOS) : propose de s'y copier puis relance
    /// la copie. Vrai si cette instance doit s'arrêter.
    private func moveToApplications() -> Bool {
        let here = Bundle.main.bundleURL
        guard here.pathExtension == "app", !here.path.hasPrefix("/Applications/") else { return false }
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = String(localized: "Mettre Glide dans Applications ?")
        a.informativeText = String(localized: "Glide doit être dans le dossier Applications pour fonctionner.")
        a.addButton(withTitle: String(localized: "Mettre dans Applications"))
        a.addButton(withTitle: String(localized: "Quitter"))
        guard a.runModal() == .alertFirstButtonReturn else { NSApp.terminate(nil); return true }
        let dest = URL(fileURLWithPath: "/Applications/Glide.app")
        do {
            if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.trashItem(at: dest, resultingItemURL: nil) }
            try FileManager.default.copyItem(at: here, to: dest)
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
            return true
        }
        // L'utilisateur a déjà accepté d'ouvrir Glide : la copie n'a pas à repasser par l'avertissement de macOS.
        let x = Process()
        x.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        x.arguments = ["-dr", "com.apple.quarantine", dest.path]
        try? x.run(); x.waitUntilExit()
        let conf = NSWorkspace.OpenConfiguration()
        conf.createsNewApplicationInstance = true // sinon macOS se contente de montrer cette instance-ci
        NSWorkspace.shared.openApplication(at: dest, configuration: conf) { _, err in
            DispatchQueue.main.async {
                if let err { NSAlert(error: err).runModal() }
                NSApp.terminate(nil)
            }
        }
        return true
    }

    /// Rouvrir Glide depuis le Finder ou Spotlight ouvre les réglages.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings?.show(); return false
    }

    func updateIcon() {
        item.button?.appearsDisabled = !(store.s.enabled && scroller.running)
    }

    func toggleFromHotKey() {
        store.s.enabled.toggle()
        toast.show(store.s.enabled ? String(localized: "Défilement doux activé") : String(localized: "Défilement doux coupé"), on: store.s.enabled)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let v = updates.available {
            let i = action(String(localized: "Version \(v) disponible…"), #selector(Updates.offer)); i.target = updates
            menu.addItem(i)
            menu.addItem(.separator())
        }
        if !scroller.running {
            menu.addItem(action(String(localized: "Autoriser dans Accessibilité…"), #selector(openAX)))
            menu.addItem(.separator())
        }
        let on = action(String(localized: "Défilement doux"), #selector(toggleEnabled))
        on.state = store.s.enabled ? .on : .off
        if let s = store.s.shortcut, s.key.count == 1 { // affichage seulement : le raccourci global fait le travail
            on.keyEquivalent = s.key.lowercased()
            on.keyEquivalentModifierMask = s.flags.intersection([.command, .option, .control, .shift])
        }
        menu.addItem(on)
        if let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier {
            let rule = store.s.apps.first { $0.id == id }
            let i = action(String(localized: "Couper dans \(app.localizedName ?? id)"), #selector(toggleApp(_:)))
            i.representedObject = id
            i.state = rule?.mode == .off ? .on : .off
            i.isEnabled = rule == nil || rule?.mode == .off // une règle perso se change dans les réglages
            menu.addItem(i)
        }
        menu.addItem(.separator())
        menu.addItem(action(String(localized: "À propos de Glide"), #selector(openAbout)))
        let s = action(String(localized: "Réglages…"), #selector(openSettings)); s.keyEquivalent = ","
        menu.addItem(s)
        menu.addItem(NSMenuItem(title: String(localized: "Quitter Glide"), action: #selector(NSApp.terminate(_:)), keyEquivalent: "q"))
    }

    private func action(_ title: String, _ sel: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: ""); i.target = self; return i
    }

    @objc func toggleEnabled() { store.s.enabled.toggle() }
    @objc func toggleApp(_ i: NSMenuItem) { store.toggleRule(off: i.representedObject as! String) }
    @objc func openSettings() { settings.show() }
    @objc func openAbout() {
        NSApp.activate(ignoringOtherApps: true) // sans icône dans le Dock, la fenêtre s'ouvrirait derrière
        let text = String(localized: "Gratuit et open source, sous licence MIT.") + "\n", site = "github.com/Drayk0/glide"
        let credits = NSMutableAttributedString(string: text + site)
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        credits.addAttributes([.paragraphStyle: center, .font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor],
                              range: NSRange(location: 0, length: credits.length))
        credits.addAttribute(.link, value: "https://" + site, range: NSRange(location: text.utf16.count, length: site.utf16.count))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    /// Retire tout ce que Glide a ajouté : ouverture au démarrage, accès Accessibilité, réglages et appli.
    func uninstall() {
        let a = NSAlert()
        a.messageText = String(localized: "Désinstaller Glide ?")
        a.informativeText = String(localized: "Glide part à la corbeille et ses réglages sont effacés.")
        a.addButton(withTitle: String(localized: "Désinstaller")).hasDestructiveAction = true
        a.addButton(withTitle: String(localized: "Annuler"))
        NSApp.activate(ignoringOtherApps: true)
        guard a.runModal() == .alertFirstButtonReturn else { return }
        store.s.enabled = false // la molette redevient normale avant que l'accès soit retiré
        try? SMAppService.mainApp.unregister()
        let id = Bundle.main.bundleIdentifier!, app = Bundle.main.bundleURL
        try? Process.run(URL(fileURLWithPath: "/usr/bin/tccutil"), arguments: ["reset", "Accessibility", id]).waitUntilExit()
        NSWorkspace.shared.recycle([app]) { _, _ in
            DispatchQueue.main.async {
                if FileManager.default.fileExists(atPath: app.path) {
                    let b = NSAlert()
                    b.messageText = String(localized: "Il reste une étape")
                    b.informativeText = String(localized: "Glissez vous-même dans la corbeille ce que le Finder affiche.")
                    b.runModal()
                    NSWorkspace.shared.activateFileViewerSelecting([app])
                }
                UserDefaults.standard.removePersistentDomain(forName: id)
                NSApp.terminate(nil)
            }
        }
    }
    @objc func openAX() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

if CommandLine.arguments.contains("--selftest") { selftest() }
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
