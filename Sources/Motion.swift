import Foundation

/// Courbe d'animation : position (0…1) en fonction du temps (0…1). Toutes valent exactement 1 à t = 1.
enum Curve: String, Codable, CaseIterable, Identifiable {
    case linear, smooth, fluid, snappy, inOut
    var id: Self { self }

    var name: String {
        switch self {
        case .linear: String(localized: "Linéaire")
        case .smooth: String(localized: "Douce")
        case .fluid: String(localized: "Fluide")
        case .snappy: String(localized: "Vive")
        case .inOut: String(localized: "Progressive")
        }
    }

    func callAsFunction(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        switch self {
        case .linear: return t
        case .smooth: return 1 - (1 - t) * (1 - t)
        case .fluid: return 1 - pow(1 - t, 3)
        case .snappy: return t >= 1 ? 1 : 1 - pow(2, -10 * t)
        case .inOut: return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
        }
    }

    /// Où reprendre la courbe quand un cran arrive en pleine animation : « Progressive » repart
    /// de sa vitesse maximale, sinon elle freinerait à chaque cran.
    var chainPhase: Double { self == .inOut ? 0.5 : 0 }
}

/// Un axe de défilement : chaque cran relance une animation vers la nouvelle cible.
struct Axis {
    private(set) var total = 0.0 // distance du segment en cours
    private(set) var done = 0.0  // déjà parcouru dans ce segment
    private(set) var t = 1.0     // avancement du segment (1 = fini)
    private var start = 0.0      // phase de départ sur la courbe
    private var carry = 0.0      // reste sous le pixel, pas encore envoyé

    var idle: Bool { t >= 1 }
    var remaining: Double { idle ? 0 : total - done }

    mutating func push(_ px: Double, curve: Curve) {
        var left = remaining
        if left * px < 0 { left = 0 } // demi-tour : on repart de zéro dans l'autre sens
        start = idle ? 0 : curve.chainPhase
        if idle { carry = 0 }
        total = left + px
        done = 0
        t = start
    }

    /// Pixels entiers à envoyer pour les `dt` secondes écoulées.
    mutating func step(dt: Double, duration: Double, curve: Curve) -> Int32 {
        guard !idle else { return 0 }
        t = min(1, t + (1 - start) * dt / max(duration, 0.05))
        let c0 = curve(start)
        let target = total * (curve(t) - c0) / (1 - c0)
        carry += target - done
        done = target
        let whole = carry.rounded()
        carry -= whole
        return Int32(whole)
    }
}

/// Multiplicateur de distance quand les crans s'enchaînent vite (`amount` de 0 à 1).
func accelMultiplier(streak: Int, amount: Double) -> Double {
    1 + max(0, min(amount, 1)) * 0.5 * Double(min(streak, 12))
}
