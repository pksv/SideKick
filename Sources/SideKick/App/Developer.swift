import Foundation

/// Developer links shown in the About tab. Leave a value empty to hide that link.
enum Developer {
    /// X (Twitter) username, without the "@".
    static let xHandle = "vishwanath_code"
    /// Buy Me a Coffee username (the part after buymeacoffee.com/).
    static let buyMeACoffee = "vishwanath"
    /// Where bug reports and suggestions go.
    static let feedbackEmail = "vishwanath.work@gmail.com"

    static var xURL: URL? {
        xHandle.isEmpty ? nil : URL(string: "https://x.com/\(xHandle)")
    }

    static var buyMeACoffeeURL: URL? {
        buyMeACoffee.isEmpty ? nil : URL(string: "https://buymeacoffee.com/\(buyMeACoffee)")
    }

    /// A mailto: link with the app and macOS version already filled in.
    static func feedbackURL(appVersion: String) -> URL? {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = feedbackEmail
        c.queryItems = [
            URLQueryItem(name: "subject", value: "SideKick feedback"),
            URLQueryItem(name: "body", value: "\n\n—\nSideKick \(appVersion), macOS \(os)"),
        ]
        return c.url
    }
}
