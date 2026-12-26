import AppKit
import Combine
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Fenêtre de réglages

final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let content: () -> AnyView

    private let onClose: () -> Void

    init(onClose: @escaping () -> Void, content: @escaping () -> AnyView) { self.onClose = onClose; self.content = content }

    var isVisible: Bool { window?.isVisible ?? false }

    // Sinon, fermée en plein enregistrement, le raccourci resterait coupé.
    func windowWillClose(_ n: Notification) { onClose() }
    func windowDidResignKey(_ n: Notification) { onClose() }

    func show() {
        let w = window ?? {
            let w = NSWindow(contentViewController: NSHostingController(rootView: content()))
            w.title = String(localized: "Réglages de Glide")
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            window = w
            return w
        }()
        NSApp.activate(ignoringOtherApps: true) // sans icône dans le Dock, la fenêtre s'ouvrirait derrière
        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    @ObservedObject var shortcut: ShortcutModel
    let axGranted: () -> Bool
    let updates: Updates
    let uninstall: () -> Void

    var body: some View {
        TabView {
            GeneralTab(store: store, shortcut: shortcut, axGranted: axGranted, updates: updates, uninstall: uninstall, updateMode: updates.mode)
                .tabItem { Label("Général", systemImage: "gearshape") }
            ScrollTab(store: store)
                .tabItem { Label("Défilement", systemImage: "computermouse") }
            AppsTab(store: store)
                .tabItem { Label("Applis", systemImage: "square.grid.2x2") }
        }
        .frame(width: 520, height: 560)
    }
}

private struct GeneralTab: View {
    @ObservedObject var store: Store
    @ObservedObject var shortcut: ShortcutModel
    let axGranted: () -> Bool
    let updates: Updates
    let uninstall: () -> Void
    @State var updateMode: UpdateMode
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var ax = true
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            if !ax {
                Section {
                    LabeledContent {
                        Button("Ouvrir les réglages") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    } label: {
                        Label("Glide a besoin de l'accès Accessibilité", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
            Section {
                Toggle("Défilement doux", isOn: $store.s.enabled)
                LabeledContent("Activer ou couper") {
                    HStack {
                        Button { shortcut.recording ? shortcut.stop() : shortcut.start() } label: {
                            Text(shortcut.recording ? String(localized: "Tapez le raccourci") : shortcut.current?.display ?? String(localized: "Aucun"))
                                .foregroundStyle(shortcut.recording ? Color.accentColor : Color.primary)
                                .frame(minWidth: 110)
                        }
                        if shortcut.current != nil, !shortcut.recording {
                            Button("Retirer") { shortcut.set(nil) }
                        }
                    }
                }
                if let e = shortcut.error { Text(e).font(.callout).foregroundStyle(.red) }
            }
            Section {
                Toggle("Couper dans les jeux", isOn: $store.s.gameMode)
            }
            Section {
                Toggle("Ouvrir au démarrage", isOn: Binding(get: { login }, set: setLogin))
                if let loginError { Text(loginError).font(.callout).foregroundStyle(.red) }
            }
            Section {
                Picker("Mises à jour", selection: $updateMode) {
                    Text("Automatiques").tag(UpdateMode.auto)
                    Text("Me prévenir").tag(UpdateMode.notify)
                    Text("Ne pas vérifier").tag(UpdateMode.never)
                }
                .onChange(of: updateMode) { _, m in updates.mode = m }
                LabeledContent("Version \(Updates.current)") {
                    Button("Vérifier maintenant") { updates.checkNow() }
                }
            }
            Section {
                Button("Désinstaller Glide…") { uninstall() }
            }
        }
        .formStyle(.grouped)
        .onAppear { ax = axGranted(); login = SMAppService.mainApp.status == .enabled }
        .onReceive(tick) { _ in ax = axGranted() }
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        login = SMAppService.mainApp.status == .enabled
    }
}

private struct ScrollTab: View {
    @ObservedObject var store: Store

    var body: some View {
        Form {
            ProfileEditor(profile: $store.s.base)
            Section {
                Button("Valeurs par défaut") { store.s.base = Profile() }
                    .disabled(store.s.base == Profile())
            }
            Section("Zone d'essai") {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(1...300, id: \.self) { i in
                            Text("Ligne \(i)")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 5).padding(.horizontal, 8)
                                .background(i.isMultiple(of: 2) ? Color.primary.opacity(0.04) : .clear)
                        }
                    }
                }
                .frame(height: 150)
            }
        }
        .formStyle(.grouped)
    }
}

struct ProfileEditor: View {
    @Binding var profile: Profile

    var body: some View {
        Section {
            LabeledContent("Distance par cran") {
                Slider(value: rounded(\.step, to: 10), in: 20...400) { EmptyView() }
                    .frame(width: 200)
                Text("\(Int(profile.step)) px").monospacedDigit().frame(width: 56, alignment: .trailing)
            }
            LabeledContent("Durée") {
                Slider(value: rounded(\.duration, to: 0.05), in: 0.1...1.0) { EmptyView() }
                    .frame(width: 200)
                Text("\(Int((profile.duration * 1000).rounded())) ms").monospacedDigit().frame(width: 56, alignment: .trailing)
            }
            LabeledContent("Courbe") {
                Picker("Courbe", selection: $profile.curve) {
                    ForEach(Curve.allCases) { Text($0.name).tag($0) }
                }
                .labelsHidden()
                .frame(width: 140)
                CurvePreview(curve: profile.curve).frame(width: 56, height: 28)
            }
            LabeledContent("Accélération") {
                Slider(value: $profile.accel, in: 0...1) { EmptyView() }
                    .frame(width: 200)
                (profile.accel < 0.01 ? Text("Aucune") : Text("\(Int((profile.accel * 100).rounded())) %"))
                    .monospacedDigit().frame(width: 56, alignment: .trailing)
            }
            Toggle("Inverser le sens", isOn: $profile.reverse)
        }
    }

    /// Curseur continu (des graduations serrées seraient illisibles), valeur arrondie au pas.
    private func rounded(_ kp: WritableKeyPath<Profile, Double>, to unit: Double) -> Binding<Double> {
        Binding(get: { profile[keyPath: kp] }, set: { profile[keyPath: kp] = ($0 / unit).rounded() * unit })
    }
}

private struct CurvePreview: View {
    let curve: Curve

    var body: some View {
        Canvas { ctx, size in
            var p = Path()
            for i in 0...40 {
                let t = Double(i) / 40
                let pt = CGPoint(x: 2 + t * (size.width - 4), y: size.height - 2 - curve(t) * (size.height - 4)) // marge : trait entier
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
            ctx.stroke(p, with: .color(.accentColor), lineWidth: 1.5)
        }
        .accessibilityHidden(true)
    }
}

private struct AppsTab: View {
    @ObservedObject var store: Store
    @State private var selection: String?

    var body: some View {
        VStack(spacing: 0) {
            if store.s.apps.isEmpty {
                Text("Aucune règle").foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding()
            } else {
                Form {
                    ForEach($store.s.apps) { $rule in
                        Section {
                            HStack {
                                Image(nsImage: AppInfo.icon(rule.id))
                                Text(AppInfo.name(rule.id))
                                Spacer()
                                Picker("Mode", selection: $rule.mode) {
                                    Text("Désactivé").tag(AppRule.Mode.off)
                                    Text("Réglages généraux").tag(AppRule.Mode.base)
                                    Text("Réglages perso").tag(AppRule.Mode.custom)
                                }
                                .labelsHidden().fixedSize()
                                .accessibilityLabel("Mode pour \(AppInfo.name(rule.id))")
                                Button { store.s.apps.removeAll { $0.id == rule.id } } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .buttonStyle(.borderless)
                                .help("Retirer la règle")
                                .accessibilityLabel("Retirer \(AppInfo.name(rule.id))")
                            }
                            if rule.mode == .custom { ProfileEditor(profile: $rule.profile) }
                        }
                    }
                }
                .formStyle(.grouped)
            }
            Divider()
            HStack {
                Menu("Ajouter une appli") {
                    ForEach(AppInfo.runningApps(excluding: Set(store.s.apps.map(\.id))), id: \.self) { id in
                        Button(AppInfo.name(id)) { add(id) }
                    }
                    Divider()
                    Button("Autre…") { pick() }
                }
                .fixedSize()
                Spacer()
            }
            .padding(12)
        }
    }

    private func add(_ id: String) {
        guard !store.s.apps.contains(where: { $0.id == id }) else { return }
        store.s.apps.append(AppRule(id: id, mode: .off, profile: store.s.base))
    }

    private func pick() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        for url in p.urls { if let id = Bundle(url: url)?.bundleIdentifier { add(id) } }
    }
}

enum AppInfo {
    static func name(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    static func icon(_ id: String) -> NSImage {
        let img = (NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)!).copy() as! NSImage
        img.size = NSSize(width: 18, height: 18)
        return img
    }

    static func runningApps(excluding: Set<String>) -> [String] {
        let me = Bundle.main.bundleIdentifier
        let ids = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
            .filter { $0 != me && !excluding.contains($0) }
        return Array(Set(ids)).sorted { name($0).localizedCaseInsensitiveCompare(name($1)) == .orderedAscending }
    }
}

// MARK: - Bulle (reprise de Drawer)

final class Toast {
    private var panel: NSPanel?
    private var work: DispatchWorkItem?

    func show(_ text: String, on: Bool) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        let p = panel ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            p.level = .statusBar
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = false
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel = p
            return p
        }()
        let host = NSHostingView(rootView: ToastView(text: text, on: on))
        host.frame.size = host.fittingSize
        p.contentView = host
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main
        else { return }
        let vf = screen.visibleFrame
        p.setFrame(NSRect(x: vf.midX - host.frame.width / 2, y: vf.maxY - host.frame.height - 12,
                          width: host.frame.width, height: host.frame.height), display: true)
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; p.animator().alphaValue = 1 }
        work?.cancel()
        let w = DispatchWorkItem {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; p.animator().alphaValue = 0 }) { p.orderOut(nil) }
        }
        work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: w)
    }
}

private struct ToastView: View {
    let text: String
    let on: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: on ? "computermouse.fill" : "computermouse").foregroundStyle(on ? Color.accentColor : .secondary)
            Text(text).fontWeight(.medium)
        }
        .font(.system(size: 13))
        .fixedSize()
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background(.thickMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .padding(10)
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
    }
}
