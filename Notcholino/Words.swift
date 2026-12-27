// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The words of plugins, extensions and the store come as plain text, in English. Where `Localizable.strings` has them in the language
/// of the Mac they are shown in that; anything else (a song, a city, a plugin somebody else made) stays as it is.
func translated(_ text: String) -> String { Bundle.main.localizedString(forKey: text, value: text, table: nil) }
