import Foundation

/// A text of the engine's, in the reader's language.
func tr(_ text: String.LocalizationValue) -> String { String(localized: text, bundle: .module) }
