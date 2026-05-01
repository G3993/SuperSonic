import Foundation

/// A named "vibe" that shapes how the audio gets distributed across the bed
/// AND how the visualization ripples. Inspired by Apple Music's curated moods.
public enum SessionPreset: String, CaseIterable, Identifiable, Sendable {
    case calm
    case acoustic
    case electronic
    case brainwave

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .calm:        return "Calm"
        case .acoustic:    return "Acoustic"
        case .electronic:  return "Electronic"
        case .brainwave:   return "Brainwave"
        }
    }

    public var subtitle: String {
        switch self {
        case .calm:        return "Slow, low. Bass settles into the body."
        case .acoustic:    return "Warm midrange. Voices and strings."
        case .electronic:  return "Full range. Beat-driven punch."
        case .brainwave:   return "Top-down sweep. Soft, meditative."
        }
    }

    /// Per-zone gain multiplier applied on top of the user's master.
    /// Zones in order: [Head, Heart, Belly, Root, Feet].
    public var zoneGains: [Float] {
        switch self {
        case .calm:        return [0.30, 0.55, 0.80, 0.95, 1.00]
        case .acoustic:    return [0.65, 0.95, 1.00, 0.80, 0.65]
        case .electronic:  return [0.95, 1.00, 1.00, 1.00, 1.00]
        case .brainwave:   return [0.95, 0.85, 0.65, 0.70, 0.50]
        }
    }

    /// Direction of the pond-ripple animation.
    public enum RippleDirection {
        case outward      // From center (Feet) → Head edge
        case inward       // From Head edge → center (Feet)
        case bouncing     // Alternates outward / inward
        case pulse        // Concentric pulse (no direction)
    }

    public var rippleDirection: RippleDirection {
        switch self {
        case .calm:        return .outward
        case .acoustic:    return .bouncing
        case .electronic:  return .pulse
        case .brainwave:   return .inward
        }
    }

    /// Seconds per ripple cycle.
    public var rippleCycle: Double {
        switch self {
        case .calm:        return 4.5
        case .acoustic:    return 3.0
        case .electronic:  return 1.2
        case .brainwave:   return 6.0
        }
    }

    /// Visual envelope shape (per-frame coefficients, 60 Hz tick).
    /// Each tick: env += (target - env) * (target > env ? attackK : releaseK).
    /// Higher coefficient = faster.
    public var envelope: (attackK: Double, releaseK: Double) {
        switch self {
        case .calm:        return (0.18, 0.025)   // slow bloom, slow fade — breathing
        case .acoustic:    return (0.40, 0.08)    // pluck shape — quick, warm tail
        case .electronic:  return (0.70, 0.20)    // punchy attack, tight release — kick
        case .brainwave:   return (0.10, 0.018)   // dreamy long arc, drone-like
        }
    }

    /// SF Symbol for the chip.
    public var icon: String {
        switch self {
        case .calm:        return "moon.stars"
        case .acoustic:    return "guitars"
        case .electronic:  return "waveform"
        case .brainwave:   return "brain.head.profile"
        }
    }
}
