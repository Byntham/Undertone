import AppKit

signal(SIGPIPE, SIG_IGN)
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.mainMenu = MainMenu.make()
NSApplication.shared.run()
