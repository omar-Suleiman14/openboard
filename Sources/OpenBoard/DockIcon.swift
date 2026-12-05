import AppKit
import SwiftUI

enum DockIcon {
    private static var shown: (style: AppIconStyle, look: AppIconLook)?
    private static var observers: [NSObjectProtocol] = []

    private static var defaults = UserDefaults.standard

    static func follow(_ defaults: UserDefaults) {
        Self.defaults = defaults
        refresh()
        observers = [
            NotificationCenter.default.addObserver(
                forName: UserDefaults.didChangeNotification, object: defaults, queue: .main
            ) { _ in MainActor.assumeIsolated { refresh() } },
        ]
    }

    private static func refresh() {
        apply(defaults.choice(SettingKey.appIcon, default: AppIconStyle.standard),
              look: defaults.choice(SettingKey.appIconLook, default: AppIconLook.light))
    }

    private static func apply(_ style: AppIconStyle, look: AppIconLook) {
        guard shown?.style != style || shown?.look != look else { return }
        shown = (style, look)
        NSApp.applicationIconImage = render(AppIconCanvas(style: style, isDark: look.isDark))
    }

    private static func render(_ icon: some View) -> NSImage? {
        let side = 128
        let pixels = side * 2
        return autoreleasepool {
            let renderer = ImageRenderer(content: icon.frame(width: CGFloat(side), height: CGFloat(side)))
            renderer.scale = 2
            guard let rendered = renderer.cgImage,
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return nil }
            context.draw(rendered, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
            return context.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: side, height: side)) }
        }
    }
}
