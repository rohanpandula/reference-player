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
