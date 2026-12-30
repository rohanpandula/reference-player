// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Reference Player addition. Playback remains entirely in upstream AetherPlayer.

import Foundation

/// An initial preference, not a second playback policy or renderer. Upstream's Dolby Vision setting
/// (Settings > Playback > Dolby Vision) starts on Dual Layer here instead of FEL Curves. Height
/// Speakers is not touched, so it starts Off (no layout) until a user picks one.
/// Written once, while no mode is stored: a choice made in Settings is never overwritten. Stored, not
/// registered: the registration domain is process-wide and would change upstream's own default.
@MainActor
enum PrivatePlaybackDefaults {
    static func register(in defaults: UserDefaults = .standard) {
        guard defaults.string(forKey: DolbyVisionProfile7Mode.key) == nil else { return }
        // The old FEL switch: an explicit Off stays off, as upstream's default mode.
        let oldSwitch = defaults.object(forKey: DolbyVisionProfile7Mode.legacyFELKey) as? Bool
        defaults.removeObject(forKey: DolbyVisionProfile7Mode.legacyFELKey)
        let mode: DolbyVisionProfile7Mode = oldSwitch == false ? .foldCurves : .dualLayer
        defaults.set(mode.rawValue, forKey: DolbyVisionProfile7Mode.key)
    }
}

/// Opt-in settings for experimental HDMI bitstream passthrough (AetherEngine 7.84+).
/// Every flag defaults to false so playback behavior stays unchanged until enabled in Settings.
@MainActor
enum PrivateBitstreamSettings {
    static let enabledKey = "audioBitstreamPassthroughEnabled"
    static let losslessKey = "audioBitstreamLosslessEnabled"
    static let dtsHDHighBitRateKey = "audioBitstreamDTSHDHighBitRate"
    static let decodesDTSXKey = "audioBitstreamDecodesDTSX"

    static var isEnabled: Bool {
        get { isEnabled(in: .standard) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var losslessEnabled: Bool {
        get { losslessEnabled(in: .standard) }
        set { UserDefaults.standard.set(newValue, forKey: losslessKey) }
    }

    static var dtsHDHighBitRate: Bool {
        get { dtsHDHighBitRate(in: .standard) }
        set { UserDefaults.standard.set(newValue, forKey: dtsHDHighBitRateKey) }
    }

    static var decodesDTSX: Bool {
        get { decodesDTSX(in: .standard) }
        set { UserDefaults.standard.set(newValue, forKey: decodesDTSXKey) }
    }

    static func isEnabled(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: enabledKey)
    }

    static func losslessEnabled(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: losslessKey)
    }

    static func dtsHDHighBitRate(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: dtsHDHighBitRateKey)
    }

    static func decodesDTSX(in defaults: UserDefaults) -> Bool {
        defaults.bool(forKey: decodesDTSXKey)
    }

    static func summaryText(in defaults: UserDefaults = .standard) -> String {
        guard isEnabled(in: defaults) else { return String(localized: "Off") }
        return losslessEnabled(in: defaults)
            ? String(localized: "Lossless", table: "Private")
            : String(localized: "Compressed", table: "Private")
    }
}
