import Foundation
import CoreGraphics
let opts: CGWindowListOption = [.optionAll]
let list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID) as! [[String: Any]]
for w in list {
    let owner = w[kCGWindowOwnerName as String] as? String ?? ""
    let name = w[kCGWindowName as String] as? String ?? ""
    let id = w[kCGWindowNumber as String] as? Int ?? 0
    let layer = w[kCGWindowLayer as String] as? Int ?? 0
    let b = w[kCGWindowBounds as String] as? [String: Any] ?? [:]
    let width = b["Width"] as? Int ?? 0
    let height = b["Height"] as? Int ?? 0
    let on = w[kCGWindowIsOnscreen as String] as? Bool ?? false
    if owner.hasPrefix("Playdate") || owner == "loginwindow" {
        print("\(id)\t\(owner)\t\(name)\t\(width)x\(height)\tlayer=\(layer)\ton=\(on)")
    }
}
