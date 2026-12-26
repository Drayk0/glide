import Foundation

/// `Glide --selftest` : sort en erreur 1 au premier échec (valable aussi en version optimisée).
func selftest() -> Never {
    func check(_ ok: Bool, _ what: String) { if !ok { print("ÉCHEC : \(what)"); exit(1) } }
    let dt = 1.0 / 120

    for c in Curve.allCases {
        check(c(0) == 0 && c(1) == 1, "\(c.name) : bornes")
        var prev = 0.0
        for i in 1...100 { let v = c(Double(i) / 100); check(v >= prev - 1e-12, "\(c.name) : monotone"); prev = v }
        check(c(-1) == 0 && c(2) == 1, "\(c.name) : hors bornes")

        // Un cran : tout est envoyé au pixel près, dans la durée prévue.
        var a = Axis(); a.push(100, curve: c)
        var sent: Int32 = 0, frames = 0
        while !a.idle && frames < 1000 { sent += a.step(dt: dt, duration: 0.4, curve: c); frames += 1 }
        check(sent == 100, "\(c.name) : total \(sent) au lieu de 100")
        check(frames <= 49, "\(c.name) : \(frames) images pour 0,4 s")

        // Trois crans enchaînés vers le haut.
        var b = Axis(); sent = 0
        for _ in 0..<3 {
            b.push(-80, curve: c)
            for _ in 0..<5 { sent += b.step(dt: dt, duration: 0.4, curve: c) }
        }
        while !b.idle { sent += b.step(dt: dt, duration: 0.4, curve: c) }
        check(sent == -240, "\(c.name) : enchaînement \(sent) au lieu de -240")

        // Demi-tour : le reste vers le bas est abandonné, seul le nouveau cran part.
        var r = Axis(); r.push(100, curve: c)
        var down: Int32 = 0
        for _ in 0..<3 { down += r.step(dt: dt, duration: 0.4, curve: c) }
        r.push(-50, curve: c)
        var up: Int32 = 0
        while !r.idle { up += r.step(dt: dt, duration: 0.4, curve: c) }
        check(up == -50, "\(c.name) : demi-tour \(up) au lieu de -50")
    }

    // « Progressive » enchaînée ne repart pas de l'arrêt.
    var p = Axis(); p.push(100, curve: .inOut)
    for _ in 0..<10 { _ = p.step(dt: dt, duration: 0.4, curve: .inOut) }
    p.push(100, curve: .inOut)
    check(p.step(dt: dt, duration: 0.4, curve: .inOut) > 2, "Progressive : freine à chaque cran")

    // Une grosse pause (Mac qui ramait) ne fait pas sauter plus loin que la cible.
    var g = Axis(); g.push(100, curve: .fluid)
    check(g.step(dt: 5, duration: 0.4, curve: .fluid) == 100 && g.idle, "pause longue")

    check(accelMultiplier(streak: 0, amount: 1) == 1, "accélération au repos")
    check(accelMultiplier(streak: 5, amount: 0) == 1, "accélération coupée")
    check(accelMultiplier(streak: 100, amount: 1) == accelMultiplier(streak: 12, amount: 1), "accélération plafonnée")
    check(accelMultiplier(streak: 4, amount: 0.5) == 2, "accélération moyenne")

    // Règles par appli et mode jeu.
    var s = Settings()
    var custom = Profile(); custom.step = 250
    s.apps = [AppRule(id: "a.off", mode: .off), AppRule(id: "a.custom", mode: .custom, profile: custom),
              AppRule(id: "a.base", mode: .base)]
    check(s.profile(for: "autre", isGame: false) == s.base, "appli sans règle")
    check(s.profile(for: nil, isGame: false) == s.base, "appli inconnue")
    check(s.profile(for: "a.off", isGame: false) == nil, "appli coupée")
    check(s.profile(for: "a.custom", isGame: false)?.step == 250, "réglages perso")
    check(s.profile(for: "jeu", isGame: true) == nil, "mode jeu")
    check(s.profile(for: "a.base", isGame: true) == s.base, "règle explicite avant le mode jeu")
    s.gameMode = false
    check(s.profile(for: "jeu", isGame: true) == s.base, "mode jeu coupé")
    s.enabled = false
    check(s.profile(for: "a.custom", isGame: false) == nil, "Glide désactivée")

    check(Scroller.looksLikeGame(path: nil, category: "public.app-category.games"), "catégorie jeux")
    check(Scroller.looksLikeGame(path: nil, category: "public.app-category.action-games"), "catégorie jeux d'action")
    check(!Scroller.looksLikeGame(path: nil, category: "public.app-category.productivity"), "catégorie normale")
    check(Scroller.looksLikeGame(path: "/Volumes/Jeux/SteamLibrary/steamapps/common/G/G.app", category: nil), "Steam")
    check(!Scroller.looksLikeGame(path: "/Applications/Safari.app", category: nil), "appli normale")

    // Les réglages survivent à l'enregistrement.
    s.shortcut = nil
    let back = try? JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
    check(back == s, "réglages enregistrés puis relus")

    // Mises à jour
    check(Updates.isNewer("v1.1", than: "1.0") && Updates.isNewer("1.10", than: "1.9") && Updates.isNewer("2.0.1", than: "2.0"), "version plus récente")
    check(!Updates.isNewer("v1.0", than: "1.0") && !Updates.isNewer("0.9", than: "1.0"), "même version ou plus ancienne")
    check(!Updates.isNewer("v1.0.0", than: "1.0") && !Updates.isNewer("1.0", than: "1.0.1") && Updates.isNewer("1.0.1", than: "1.0"),
          "« 1.0.0 » et « 1.0 » sont la même version")

    let file = Data("Lidproof".utf8), signed = Data(base64Encoded: "mKbn8ynN80NbNLaGwSd0LPYwWd3mmGU8knxvSAd6WQhhympGPFL+S1q+d49nCUW7NcdNKwYhLDMe7JJoKiUhgCyWImOVdTunvx6n5tA+leNGzgtLmPnKHEskIpU8VxIxDgipesqsgK2NONvwDFkAcbujG+Y3S/1Ptdt3MHZ//wh4HzslQJxyDDfoZUJdx1cCSV/mar90G6NSPxCAfEj8v9Aa76E29w1PLiUow1uQQHhXn5iA6SYJKPU4Jcqz/Fn1zaAZExZu+dP9A3ZP4ATbT3NzJ36NN9ZbnjJIvRlyYf3dUIILGWvXraYfCVTFGUdniuuNB6XULFM/VrP5i2qF+j+irZNDRwwal3aRjK1Lco5CNZcFfXjaBUyafRVdVv957SRq+Sll5YyxSSz2p3yIrFPPw7Q3xPdUHMxF+ia8+f+fx7MLwBZZ3Y0WARFHCwPf9YcjYUPuIhezkmiARd9L5JytRN4mY6kjoVIxGrgZNAv1X5TuUrNg+IgwsUZA9S22")!
    check(Updates.isGenuine(file, signature: signed), "signé avec la clé du développeur")
    check(!Updates.isGenuine(Data("Lidproog".utf8), signature: signed) && !Updates.isGenuine(file, signature: Data()), "modifié ou pas signé")
    check(UpdateMode(rawValue: "off") == .never && UpdateMode(rawValue: "notify") == .notify, "réglages des versions 1.0")
    check(!Updates.isNewer("v9 <script>", than: "1.0") && !Updates.isNewer("", than: "1.0") && !Updates.isNewer("v2.0", than: ""),
          "une étiquette qui n'est pas un numéro de version est ignorée")

    print("selftest OK")
    exit(0)
}
