// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

private func hexBytes(_ hex: String) -> [UInt8] {
    let chars = Array(hex.filter { !$0.isWhitespace })
    return stride(from: 0, to: chars.count - 1, by: 2).map {
        UInt8(String(chars[$0...$0 + 1]), radix: 16)!
    }
}

/// Real base block of an Intel MacBook's built-in panel (128 bytes, no 0xFF descriptor).
private let builtinBase = hexBytes(
    "00ffffffffffff00061044a000000000241d0104b5221678020f81ae5243b0260d505400000001010101010101010101010101010101e7910050c08037700820980859d71000001a000000fc00436f6c6f72204c43440a20202000000010000000000000000000000000000000000010000000000000000000000000000001ab")

private let viewSonic158 = hexBytes("000000ff0059434232363137303131353 80a".replacingOccurrences(of: " ", with: ""))
private let viewSonic165 = hexBytes("000000ff00594342323631373031313635 0a".replacingOccurrences(of: " ", with: ""))

private func splice(_ descriptor: [UInt8], at offset: Int = 72, into base: [UInt8] = builtinBase) -> [UInt8] {
    var out = base
    out.replaceSubrange(offset..<offset + 18, with: descriptor)
    return out
}

@Test func edidBuiltinBaseBlockHasNoTextSerial() {
    #expect(builtinBase.count == 128)
    #expect(EDID.textSerial(builtinBase) == nil)
}

@Test func edidViewSonicDescriptorDecodes158() {
    #expect(viewSonic158.count == 18)
    #expect(EDID.textSerial(splice(viewSonic158)) == "YCB261701158")
}

@Test func edidViewSonicDescriptorDecodes165() {
    #expect(viewSonic165.count == 18)
    #expect(EDID.textSerial(splice(viewSonic165)) == "YCB261701165")
}

@Test func edidSerialFoundInAnyOfFourDescriptorSlots() {
    for offset in [54, 72, 90, 108] {
        #expect(EDID.textSerial(splice(viewSonic158, at: offset)) == "YCB261701158")
    }
}

@Test func edidRejectsShortOrHeaderlessData() {
    let full = splice(viewSonic158)
    #expect(EDID.textSerial(Array(full.prefix(127))) == nil)
    #expect(EDID.textSerial([]) == nil)
    var headerless = full
    headerless[0] = 0x01
    #expect(EDID.textSerial(headerless) == nil)
}

@Test func edidIgnoresExtensionBlockBytes() {
    // A serial-looking descriptor in the extension block must not be read.
    var data = builtinBase + [UInt8](repeating: 0, count: 128)
    data.replaceSubrange(128 + 54..<128 + 72, with: viewSonic158)
    #expect(data.count == 256)
    #expect(EDID.textSerial(data) == nil)
    // And a valid base-block serial still wins when an extension is present.
    let withSerial = splice(viewSonic158) + [UInt8](repeating: 0x02, count: 128)
    #expect(EDID.textSerial(withSerial) == "YCB261701158")
}

@Test func normalizeTrimsPaddingAndNewline() {
    #expect(PanelIdentity.normalize("  ABC123\n") == "ABC123")
    #expect(PanelIdentity.normalize("ABC123\u{0}\u{0}") == "ABC123")
    #expect(PanelIdentity.normalize(nil) == nil)
}

@Test func normalizeRejectsEmptyAllZeroAndNonPrintable() {
    for bad in ["", "   ", "0", "000000000000", "AB\u{01}C"] {
        #expect(PanelIdentity.normalize(bad) == nil)
    }
}

@Test func effectiveSerialsDropsDuplicatesWithinSameModel() {
    let m = DisplayModelID(vendor: 1, product: 2)
    let out = PanelIdentity.effectiveSerials([(m, "A"), (m, "A"), (m, "B")])
    #expect(out == [nil, nil, "B"])
}

@Test func effectiveSerialsKeepsSameSerialAcrossDifferentModels() {
    let m1 = DisplayModelID(vendor: 1, product: 2)
    let m2 = DisplayModelID(vendor: 1, product: 3)
    #expect(PanelIdentity.effectiveSerials([(m1, "A"), (m2, "A")]) == ["A", "A"])
}

@Test func effectiveSerialsNilModelGivesNil() {
    let m = DisplayModelID(vendor: 1, product: 2)
    #expect(PanelIdentity.effectiveSerials([(nil, "A"), (m, " B ")]) == [nil, "B"])
}
