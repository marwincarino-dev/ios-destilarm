import SwiftUI
import UIKit

/// The app's orange. It is darker in light mode so text and icons stay readable on white.
/// `AccentColor` in the app's asset catalog uses the same values.
nonisolated extension Color {
    static let brand = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 0.624, blue: 0.039, alpha: 1)
            : UIColor(red: 0.722, green: 0.29, blue: 0, alpha: 1)
    })

    /// Behind white button text, in both appearances.
    static let brandFill = Color(red: 0.722, green: 0.29, blue: 0)
}
