// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
//
//  PrivateStringTableTests.swift
//  RivuletTests
//
//  Reference Player: the private text lives in its own string table (Rivulet/Private.xcstrings), so
//  upstream's Localizable.xcstrings stays upstream's. The keys that moved there kept their German
//  translations; this reads them from the built app's German localization.
//

import XCTest
@testable import Rivulet

final class PrivateStringTableTests: XCTestCase {

    private static let movedGerman = [
        "Upstream Release History": "Upstream-Versionsverlauf",
        "Welcome to Reference Video Player": "Willkommen bei Reference Video Player",
        "Remove a user you added from Reference Video Player.": "Einen hinzugefügten Benutzer aus Reference Video Player entfernen.",
    ]

    private func german() throws -> Bundle {
        // Hosted tests run inside the app, so the main bundle is the built app.
        let path = try XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"), "the app has no German localization")
        return try XCTUnwrap(Bundle(path: path))
    }

    func test_movedKeys_resolveInGerman_fromThePrivateTable() throws {
        let de = try german()
        for (key, value) in Self.movedGerman {
            XCTAssertEqual(de.localizedString(forKey: key, value: nil, table: "Private"), value, key)
            // And not from upstream's table any more: there the key comes back as itself.
            XCTAssertEqual(de.localizedString(forKey: key, value: nil, table: "Localizable"), key, key)
        }
    }

    func test_sharedWords_stayOnUpstreamsTable() throws {
        let de = try german()
        XCTAssertEqual(de.localizedString(forKey: "Off", value: nil, table: "Localizable"), "Aus")
        XCTAssertEqual(de.localizedString(forKey: "Off", value: nil, table: "Private"), "Off")
    }

    func test_englishResolvesToTheKey() {
        XCTAssertEqual(String(localized: "Upstream Release History", table: "Private", locale: Locale(identifier: "en")), "Upstream Release History")
    }

    func test_brandingKeepsTheExistingTranslations() throws {
        let keys = ["Welcome to Reference Video Player",
                    "This server runs Jellyfin %@. Reference Video Player needs %lld.%lld or newer."]
        for language in ["de", "el", "fr"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in keys {
                let translated = bundle.localizedString(forKey: key, value: nil, table: "Private")
                XCTAssertNotEqual(translated, key, "Missing translation for \(language): \(key)")
                XCTAssertTrue(translated.contains("Reference Video Player"), language)
                XCTAssertFalse(translated.contains("Rivulet"), language)
            }
        }
    }

    @MainActor
    func test_settingsDescriptionsUseTheForkName() {
        // leaveTip is upstream's text for upstream's tip jar; tvOS has no Leave a Tip row in this fork.
        for (id, descriptor) in SettingsDescriptorStore.descriptors where id != "leaveTip" {
            XCTAssertFalse(descriptor.description.contains("Rivulet"), id)
        }
        XCTAssertTrue(SettingsDescriptorStore.descriptor(for: "appIcon")?.description.contains("Reference Video Player") == true)
    }
}
