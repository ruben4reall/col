import Foundation

/// What the engine adds to a file's name, in the reader's language: "photo cropped.png".
enum OutputNames {
    /// Suffixes with a number or a time in them are already what they should be.
    static func local(_ suffix: String) -> String {
        switch suffix {
        case " adjusted": tr(" adjusted")
        case " annotated": tr(" annotated")
        case " background": tr(" background")
        case " bleeped": tr(" bleeped")
        case " clean": tr(" clean")
        case " codes": tr(" codes")
        case " collage": tr(" collage")
        case " compressed": tr(" compressed")
        case " cropped": tr(" cropped")
        case " edited": tr(" edited")
        case " first frame": tr(" first frame")
        case " framed": tr(" framed")
        case " half": tr(" half")
        case " merged": tr(" merged")
        case " muted": tr(" muted")
        case " normalized": tr(" normalized")
        case " organized": tr(" organized")
        case " pages": tr(" pages")
        case " protected": tr(" protected")
        case " redacted": tr(" redacted")
        case " resized": tr(" resized")
        case " rotated": tr(" rotated")
        case " trimmed": tr(" trimmed")
        case " unlocked": tr(" unlocked")
        case " visualized": tr(" visualized")
        default: suffix
        }
    }
}
