// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
//
//  PrivateSettingsRowsTests.swift
//  RivuletTests
//
//  Reference Player: pins the private Settings pages and rows (where they sit, what they say,
//  which preference each one writes) and their description panel entries, so moving them
//  into a private file can be shown to change nothing.
//

import XCTest
@testable import Rivulet

@MainActor
final class PrivateSettingsRowsTests: XCTestCase {

    private func kind(_ row: SettingsRowItem) -> String {
        switch row.kind {
        case .navigation(let page): return "navigation(\(page))"
        case .navigationValue(let page, _): return "navigationValue(\(page))"
        case .navigationAction(let page, _, _): return "navigationAction(\(page))"
        case .toggle: return "toggle"
        case .cycle: return "cycle"
        case .action(let destructive, _): return destructive ? "action(destructive)" : "action"
        case .info: return row.isHeader ? "header" : "info"
        case .option: return "option"
        case .selectable: return "selectable"
        case .textEntry(_, _, _, _, _, let isSecure, _, _): return isSecure ? "textEntry(secure)" : "textEntry"
        }
    }

    /// "id | kind | title" per row, in order.
    private func snapshot(_ page: SettingsPage) -> [String] {
        SettingsContent.rows(for: page).map { "\($0.id) | \(kind($0)) | \($0.title)" }
    }

    private func row(_ id: String, on page: SettingsPage) throws -> SettingsRowItem {
        try XCTUnwrap(SettingsContent.rows(for: page).first { $0.id == id }, "\(id) is not on \(page)")
    }

    /// Runs `body`, then puts `keys` back as they were.
    private func preservingDefaults(_ keys: [String], _ body: () throws -> Void) rethrows {
        let saved = keys.map { UserDefaults.standard.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, saved) {
                if let value { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
            }
        }
        try body()
    }

    func test_rootPage() {
        XCTAssertEqual(snapshot(.root), [
            "cat_appearance | navigation(appearance) | Appearance",
            "cat_playback | navigation(playback) | Playback",
            "cat_servers | navigation(servers) | Servers",
            "cat_liveTV | navigation(liveTV) | Live TV",
            "cat_music | navigation(music) | Music",
            "cat_photos | navigation(photos) | Photos",
            "cache | navigation(cache) | Cache & Storage",
            "cat_about | navigation(about) | About",
        ])
    }

    func test_playbackPage() {
        XCTAssertEqual(snapshot(.playback), [
            "hdr_Audio & Subtitles | header | Audio & Subtitles",
            "audioLanguage | navigationValue(audioLanguagePicker) | Audio Language",
            "subtitleMode | navigationValue(subtitleModePicker) | Subtitles",
            "subtitleLanguage | navigationValue(subtitleLanguagePicker) | Subtitle Language",
            "subtitleSDH | toggle | SDH Subtitles",
            "generatedSubtitles | selectable | Generated Subtitles (English)",
            "hdr_Integrations | header | Integrations",
            "homeAssistant | navigationValue(homeAssistant) | Home Assistant",
            "formatTags | navigationValue(formatTags) | Format Tags",
            "metadataKeys | navigationValue(metadataKeys) | Discover and Scores",
            "bitstreamPassthrough | navigationValue(bitstreamPassthrough) | Audio Bitstream",
            "hdr_Start & Pause | header | Start & Pause",
            "instantResume | toggle | Instant Resume",
            "promptResumeOrRestart | toggle | Resume or Restart Prompt",
            "hidePlaybackControlsOnStart | cycle | Startup Controls",
            "pauseScreen | toggle | Pause Screen",
            "hdr_Streaming Quality | header | Streaming Quality",
            "homeStreamingQuality | navigationValue(homeQualityPicker) | Home",
            "awayStreamingQuality | navigationValue(awayQualityPicker) | Away",
            "hdr_Remote | header | Remote",
            "skipLength | navigationValue(skipIntervalPicker) | Skip Forward",
            "skipBackLength | navigationValue(skipBackIntervalPicker) | Skip Back",
            "hdr_Skip Buttons | header | Skip Buttons",
            "autoSkipIntro | navigationAction(skipModePicker) | Intro",
            "autoSkipAds | navigationAction(skipModePicker) | Ads",
            "autoSkipRecap | navigationAction(skipModePicker) | Recap",
            "useIntroDB | toggle | Community Marker Database",
            "hdr_Autoplay | header | Autoplay",
            "autoplayCountdown | navigationValue(autoplayCountdownPicker) | Countdown",
            "autoplayLimit | navigationValue(autoplayLimitPicker) | Limit",
            "atTheCredits | navigationValue(creditsPicker) | Credits",
            "beforeMovies | navigation(beforeMovies) | Before Movies",
            "hdr_Home Theater | header | Home Theater",
            "upscaleLowResolution | toggle | Upscale SD and 720p",
            "stereoWithSubwoofer | toggle | Stereo with Subwoofer",
            "heightSpeakers | navigationValue(heightSpeakersPicker) | Height Speakers",
            "hdr_Filtering | header | Filtering",
            "cat_contentFilter | navigationValue(contentFilter) | Content Filtering",
        ])
    }

    func test_privatePages() {
        XCTAssertEqual(snapshot(.formatTags), [
            "ft_enabled | toggle | FEL, MEL and TrueHD Atmos Tags",
            "ft_url | textEntry | Index URL",
            "ft_refresh | action | Refresh Now",
            "ft_info | info | Index",
        ])
        XCTAssertEqual(snapshot(.metadataKeys), [
            "mk_tmdb | textEntry(secure) | TMDB Key",
            "mk_mdblist | textEntry(secure) | MDBList Key",
            "mk_check | action | Check Keys",
        ])
        XCTAssertEqual(snapshot(.homeAssistant), [
            "ha_enabled | toggle | Report Playback",
            "ha_address | textEntry | Home Assistant Address",
            "ha_webhook | textEntry | Webhook ID",
            "ha_test | action | Send Test Report",
        ])
        XCTAssertEqual(snapshot(.bitstreamPassthrough), [
            "bp_enabled | toggle | Bitstream Passthrough",
            "bp_lossless | toggle | TrueHD and DTS-HD",
            "bp_dtshd_hbr | toggle | DTS-HD 8-Channel HBR",
            "bp_decode_dtsx | toggle | Decode DTS:X Instead",
        ])
    }

    func test_privatePageTitlesAndPanelHeaders() {
        let pages: [(SettingsPage, String, String, UIColor)] = [
            (.homeAssistant, "Home Assistant", "house.fill", .systemTeal),
            (.formatTags, "Format Tags", "tag.fill", .systemIndigo),
            (.metadataKeys, "Discover and Scores", "key.horizontal.fill", .systemGreen),
            (.bitstreamPassthrough, "Audio Bitstream", "hifispeaker.2.fill", .systemOrange),
        ]
        for (page, title, icon, color) in pages {
            XCTAssertEqual(page.title, title)
            XCTAssertEqual(SettingsDescriptorStore.pageInfo(for: page).icon, icon, "\(page)")
            XCTAssertEqual(SettingsDescriptorStore.pageInfo(for: page).color, color, "\(page)")
        }
    }

    /// Each toggle or text row writes the preference named here.
    func test_rowsWriteTheirPreferenceKeys() throws {
        let toggles: [(SettingsPage, String, String)] = [
            (.playback, "upscaleLowResolution", "upscaleLowResolution"),
            (.playback, "instantResume", "continueWatchingInstantResume"),
            (.playback, "promptResumeOrRestart", "promptResumeOrRestart"),
            (.playback, "useIntroDB", "useIntroDB"),
            (.formatTags, "ft_enabled", "formatTagsEnabled"),
            (.homeAssistant, "ha_enabled", "homeAssistantReportingEnabled"),
            (.bitstreamPassthrough, "bp_enabled", PrivateBitstreamSettings.enabledKey),
            (.bitstreamPassthrough, "bp_lossless", PrivateBitstreamSettings.losslessKey),
            (.bitstreamPassthrough, "bp_dtshd_hbr", PrivateBitstreamSettings.dtsHDHighBitRateKey),
            (.bitstreamPassthrough, "bp_decode_dtsx", PrivateBitstreamSettings.decodesDTSXKey),
        ]
        for (page, id, key) in toggles {
            guard case .toggle(let get, let set, _) = try row(id, on: page).kind else { return XCTFail("\(id) is not a toggle") }
            preservingDefaults([key]) {
                for value in [true, false] {
                    set(value)
                    XCTAssertEqual(UserDefaults.standard.object(forKey: key) as? Bool, value, "\(id) -> \(key)")
                    XCTAssertEqual(get(), value, id)
                }
            }
        }
        let texts: [(SettingsPage, String, String)] = [
            (.formatTags, "ft_url", "formatIndexURL"),
            (.homeAssistant, "ha_address", "homeAssistantAddress"),
            (.homeAssistant, "ha_webhook", "homeAssistantWebhookID"),
        ]
        for (page, id, key) in texts {
            guard case .textEntry(_, _, _, _, _, _, _, let set) = try row(id, on: page).kind else { return XCTFail("\(id) is not text") }
            preservingDefaults([key]) {
                set("http://example.invalid/x")
                XCTAssertEqual(UserDefaults.standard.string(forKey: key), "http://example.invalid/x", "\(id) -> \(key)")
            }
        }
    }

    /// Upstream's rows since 1.4.0; they show only in a build with the height-audio traits, which this one is.
    func test_heightSpeakersPicker_offWritesTheEmptyLayout() throws {
        let ids = SettingsContent.rows(for: .heightSpeakersPicker).map(\.id)
        XCTAssertTrue(ids.contains("hs_off"))
        XCTAssertTrue(ids.contains("hs_5.1.2"))
        let key = AetherPlayer.heightSpeakersKey
        XCTAssertEqual(key, "heightSpeakers")
        try preservingDefaults([key]) {
            guard case .selectable(let isSelected, _, let handler) = try row("hs_5.1.2", on: .heightSpeakersPicker).kind else {
                return XCTFail("hs_5.1.2 is not selectable")
            }
            handler(UIViewController())
            XCTAssertEqual(UserDefaults.standard.string(forKey: key), "5.1.2")
            XCTAssertTrue(isSelected())
            guard case .selectable(let offSelected, _, let off) = try row("hs_off", on: .heightSpeakersPicker).kind else {
                return XCTFail("hs_off is not selectable")
            }
            off(UIViewController())
            XCTAssertEqual(UserDefaults.standard.string(forKey: key), "")
            XCTAssertTrue(offSelected())
            XCTAssertFalse(isSelected())
            XCTAssertEqual(try row("heightSpeakers", on: .playback).valueText, "Off")
        }
    }

    /// The rows under Format Tags and Home Assistant dim while their switch is off.
    func test_dependentRowsFollowTheirSwitch() throws {
        try preservingDefaults(["formatTagsEnabled", "homeAssistantReportingEnabled"]) {
            for (page, toggleID) in [(SettingsPage.formatTags, "ft_enabled"), (.homeAssistant, "ha_enabled")] {
                guard case .toggle(_, let set, _) = try row(toggleID, on: page).kind else { return XCTFail(toggleID) }
                let rows = SettingsContent.rows(for: page)
                for value in [true, false] {
                    set(value)
                    XCTAssertEqual(rows.map { $0.isEnabled() }, [true] + Array(repeating: value, count: rows.count - 1), "\(page)")
                }
            }
        }
        try preservingDefaults([PrivateBitstreamSettings.enabledKey, PrivateBitstreamSettings.losslessKey]) {
            let rows = SettingsContent.rows(for: .bitstreamPassthrough)
            PrivateBitstreamSettings.isEnabled = false
            PrivateBitstreamSettings.losslessEnabled = false
            XCTAssertEqual(rows.map { $0.isEnabled() }, [true, false, false, false])
            PrivateBitstreamSettings.isEnabled = true
            XCTAssertEqual(rows.map { $0.isEnabled() }, [true, true, false, false])
            PrivateBitstreamSettings.losslessEnabled = true
            XCTAssertEqual(rows.map { $0.isEnabled() }, [true, true, true, true])
        }
    }

    func test_bitstreamDefaultsAndTrait() {
        let name = "PrivateBitstreamSettingsTests-\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        defer { suite.removePersistentDomain(forName: name) }
        XCTAssertTrue(AetherPlayer.buildsBitstreamMediaClock)
        XCTAssertFalse(PrivateBitstreamSettings.isEnabled(in: suite))
        XCTAssertFalse(PrivateBitstreamSettings.losslessEnabled(in: suite))
        XCTAssertFalse(PrivateBitstreamSettings.dtsHDHighBitRate(in: suite))
        XCTAssertFalse(PrivateBitstreamSettings.decodesDTSX(in: suite))
        XCTAssertEqual(PrivateBitstreamSettings.summaryText(in: suite), "Off")
    }

    func test_privateDescriptors() {
        let expected: [(String, String, String)] = [
            ("formatTags", "tag.fill", "Names what a server cannot: whether a Dolby Vision Profile 7 file is FEL or MEL, read from an index built from your library files. Also names lossless Atmos as TrueHD Atmos."),
            ("ft_enabled", "tag.fill", "Names DV FEL, DV MEL and TrueHD Atmos. Dolby Vision on a second video track plays as HDR and reads HDR beside DV FEL 2-track or DV MEL 2-track. Off shows plain badges."),
            ("ft_url", "network", "The address of format-index.json, built from your library files with the index tools in PrivateBuild. With no address, nothing is fetched."),
            ("ft_refresh", "arrow.clockwise", "Fetches the index again now. It also refreshes on its own at launch when the cached copy is older than six hours."),
            ("ft_info", "info.circle", "How many files the loaded index describes and when it was built."),
            ("homeAssistant", "house.fill", "Tells Home Assistant what is playing and how: codec, resolution, Dolby Vision route, audio format and height rendering. Off sends nothing."),
            ("ha_enabled", "house.fill", "Posts a report when playback starts, changes or stops, and every ten seconds while it plays. Reports go to the address below, so give it Home Assistant's local address."),
            ("ha_address", "network", "Where Home Assistant answers on your network, with its port. With no address, nothing is sent."),
            ("ha_webhook", "key.horizontal", "The webhook id Home Assistant listens on. Put the same id in its playback integration package; clear it to make a new one."),
            ("ha_test", "paperplane", "Sends one test report now and says whether Home Assistant accepted it."),
            ("metadataKeys", "key.horizontal.fill", "Discover, recommendations and scores come from TMDB and MDBList with your own free keys. Without a key nothing is fetched from them. Your server's details show either way."),
            ("mk_tmdb", "film", "Your TMDB API Key or Read Access Token (themoviedb.org, Settings, API). It turns on Discover, recommendations and actor biographies. Reopen the app after."),
            ("mk_mdblist", "star.leadinghalf.filled", "Your MDBList key, from mdblist.com under Preferences. It adds Metacritic and Letterboxd scores to a title's details. The free plan allows 1,000 lookups a day."),
            ("mk_check", "checkmark.seal", "Asks each service once whether it accepts your key, and says what each answered: accepted, refused, or not checked because the service was busy or out of reach."),
            ("bitstreamPassthrough", "hifispeaker.2.fill", "Sends Dolby and DTS bitstreams directly to an HDMI receiver instead of decoding on Apple TV. Experimental; off by default."),
            ("bp_enabled", "waveform", "Sends AC-3, E-AC-3 Atmos and DTS core to your receiver over HDMI. Turn off Continuous Audio Connection and Navigation Clicks on Apple TV."),
            ("bp_lossless", "hifispeaker.2.fill", "Adds TrueHD Atmos and DTS-HD MA over 8-channel 192 kHz HDMI using BitstreamMediaClock. Needs an AVR connected directly."),
            ("bp_dtshd_hbr", "slider.horizontal.3", "Sends DTS-HD MA and DTS:X over 8-channel 192 kHz HDMI so high-bitrate peaks stay intact instead of dropping to DTS core."),
            ("bp_decode_dtsx", "ear", "Decodes DTS:X locally while keeping other DTS formats as bitstream. Useful if your receiver drops out on stereo DTS:X switches."),
        ]
        for (id, icon, description) in expected {
            XCTAssertEqual(SettingsDescriptorStore.descriptor(for: id)?.icon, icon, id)
            XCTAssertEqual(SettingsDescriptorStore.descriptor(for: id)?.description, description, id)
            XCTAssertNotNil(SettingsDescriptorStore.descriptors[id], "\(id) is checked by the panel length test only from this table")
        }
    }
}
