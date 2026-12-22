import AppKit

@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let bar = NSMenu()
        add(
            "Undertone", to: bar,
            [
                ("Hide Undertone", #selector(NSApplication.hide(_:)), "h"),
                ("Quit Undertone", #selector(NSApplication.terminate(_:)), "q"),
            ])
        add(
            "Edit", to: bar,
            [
                ("Undo", Selector(("undo:")), "z"),
                ("Cut", #selector(NSText.cut(_:)), "x"),
                ("Copy", #selector(NSText.copy(_:)), "c"),
                ("Paste", #selector(NSText.paste(_:)), "v"),
                ("Select All", #selector(NSText.selectAll(_:)), "a"),
            ])
        add(
            "Window", to: bar,
            [
                ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
                ("Close", #selector(NSWindow.performClose(_:)), "w"),
            ])
        return bar
    }

    private static func add(_ title: String, to bar: NSMenu, _ items: [(String, Selector, String)])
    {
        let menu = NSMenu(title: title)
        for (title, action, key) in items {
            menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        let parent = NSMenuItem()
        parent.submenu = menu
        bar.addItem(parent)
    }
}
