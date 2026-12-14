import AppKit

/// Presents an NSTouchBar on top of whatever app is frontmost.
///
/// Honesty corner: the NSTouchBar API itself is official AppKit, but Apple
/// never shipped a public way for a *background* app to put content on the
/// Touch Bar. Every Touch Bar customizer (Pock, MTMR, …) uses these same
/// two AppKit class methods, which have been stable since macOS 10.14.
/// We look them up at runtime and quietly do nothing if a future macOS
/// removes them — ClaudeStrip degrades, it never crashes.
enum SystemModalTouchBar {
    private static let presentSelector =
        NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
    private static let dismissSelector =
        NSSelectorFromString("dismissSystemModalTouchBar:")
    /// Placement 1 takes the whole Touch Bar: no Control Strip beside it and
    /// no ✕ close box (tapping that hid the bar behind ClaudeStrip's back).
    private static let fullWidthPlacement = 1

    private typealias PresentFunction =
        @convention(c) (AnyClass, Selector, NSTouchBar, Int, NSString?) -> Void

    static func present(_ bar: NSTouchBar) {
        // Three arguments, one of them an Int, so `perform` can't make this call.
        guard let method = class_getClassMethod(NSTouchBar.self, presentSelector) else { return }
        let presentFunction = unsafeBitCast(method_getImplementation(method), to: PresentFunction.self)
        presentFunction(NSTouchBar.self, presentSelector, bar, fullWidthPlacement, nil)
    }

    static func dismiss(_ bar: NSTouchBar) {
        guard (NSTouchBar.self as AnyObject).responds(to: dismissSelector) else { return }
        _ = (NSTouchBar.self as AnyObject).perform(dismissSelector, with: bar)
    }
}
