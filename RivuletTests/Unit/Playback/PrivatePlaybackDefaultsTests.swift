// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
import XCTest
@testable import Rivulet

/// Each test has its own suite: the test host's `RivuletApp.init` has already written the mode
/// into the standard defaults.
@MainActor
final class PrivatePlaybackDefaultsTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var stored: [String: Any] { defaults.persistentDomain(forName: suiteName) ?? [:] }

    override func setUp() {
        suiteName = "PrivatePlaybackDefaultsTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
    }

    /// Profile 7 starts on Dual Layer; Height Speakers starts Off (no layout registered).
    func testFreshInstallUsesDualLayerAndNoHeightLayout() {
        PrivatePlaybackDefaults.register(in: defaults)
        XCTAssertEqual(DolbyVisionProfile7Mode.current(defaults: defaults), .dualLayer)
        XCTAssertEqual(stored[DolbyVisionProfile7Mode.key] as? String, "dualLayer", "stored once, so upstream's default is untouched")
        XCTAssertNil(defaults.string(forKey: AetherPlayer.heightSpeakersKey))
        XCTAssertNil(AetherPlayer.heightLayoutName(forSetting: defaults.string(forKey: AetherPlayer.heightSpeakersKey) ?? ""),
                     "no layout: object audio is not rendered")
    }

    /// The old FEL switch, turned off by hand, stays off: upstream's default mode, stored.
    func testOldSwitchExplicitOffBecomesFELCurves() {
        defaults.set(false, forKey: DolbyVisionProfile7Mode.legacyFELKey)
        defaults.set("", forKey: AetherPlayer.heightSpeakersKey)
        PrivatePlaybackDefaults.register(in: defaults)
        XCTAssertEqual(DolbyVisionProfile7Mode.current(defaults: defaults), .foldCurves)
        XCTAssertNil(stored[DolbyVisionProfile7Mode.legacyFELKey])
        XCTAssertEqual(defaults.string(forKey: AetherPlayer.heightSpeakersKey), "")
    }

    func testOldSwitchExplicitOnPlaysDualLayer() {
        defaults.set(true, forKey: DolbyVisionProfile7Mode.legacyFELKey)
        PrivatePlaybackDefaults.register(in: defaults)
        XCTAssertEqual(DolbyVisionProfile7Mode.current(defaults: defaults), .dualLayer)
        XCTAssertNil(stored[DolbyVisionProfile7Mode.legacyFELKey])
    }

    func testChoicesMadeInSettingsSurviveRepeatedRegistration() {
        defaults.set(DolbyVisionProfile7Mode.standard.rawValue, forKey: DolbyVisionProfile7Mode.key)
        defaults.set("7.1.4", forKey: AetherPlayer.heightSpeakersKey)
        PrivatePlaybackDefaults.register(in: defaults)
        PrivatePlaybackDefaults.register(in: defaults)
        XCTAssertEqual(DolbyVisionProfile7Mode.current(defaults: defaults), .standard)
        XCTAssertEqual(defaults.string(forKey: AetherPlayer.heightSpeakersKey), "7.1.4")
    }
}
