import SwiftUI
import AppKit
import EyeCore

enum EyeStyle {
    static let accent = Color(red: 0.20, green: 0.43, blue: 0.36)
    static func colors(_ theme: String) -> [Color] {
        switch theme {
        case "ocean": return [Color(red: 0.10, green: 0.25, blue: 0.34), Color(red: 0.03, green: 0.10, blue: 0.17)]
        case "night": return [Color(red: 0.23, green: 0.20, blue: 0.31), Color(red: 0.08, green: 0.07, blue: 0.13)]
        default: return [Color(red: 0.16, green: 0.31, blue: 0.26), Color(red: 0.04, green: 0.13, blue: 0.11)]
        }
    }
}

