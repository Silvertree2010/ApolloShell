import AppKit
import ApolloShellCore
import ApplicationServices
import CoreGraphics
import SwiftUI

/// Befehle der App aus ihrer Menueleiste, siehe `DockCommandFilter`.
enum DockAppCommands {
    struct Command {
        let title: String
        let kind: DockCommandKind
        let element: AXUIElement
    }

    /// Die Befehle der App fuers Dock-Menue: neue Fenster und die
    /// Einstellungen.
    ///
    /// Gelesen werden zwei Menues der Menueleiste - das App-Menue (dort
    /// stehen die Einstellungen) und das erste danach (File/Ablage, dort die
    /// neuen Fenster). Was ein Eintrag ist, entscheidet `DockCommandFilter`
    /// am Tastenkuerzel und erst dann am Text.
    @MainActor
    static func commands(pid: pid_t) -> [Command] {
        guard AXIsProcessTrusted() else { return [] }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let barValue = AX.copy(app, kAXMenuBarAttribute),
              CFGetTypeID(barValue) == AXUIElementGetTypeID()
        else { return [] }
        let bar = unsafeDowncast(barValue, to: AXUIElement.self)
        // 0 = Apple-Menue, 1 = App-Menue, 2 = File/Ablage (kitty: Shell).
        let menus = AX.elements(bar, kAXChildrenAttribute)
        var commands: [Command] = []
        var seen: Set<String> = []
        for index in [1, 2] where menus.count > index {
            guard let menu = AX.elements(menus[index], kAXChildrenAttribute).first else { continue }
            let items = AX.elements(menu, kAXChildrenAttribute)
            for item in items {
                guard let title = AX.string(item, kAXTitleAttribute),
                      (AX.copy(item, kAXEnabledAttribute) as? NSNumber)?.boolValue ?? false,
                      let kind = DockCommandFilter.kind(title: title, shortcut: shortcut(of: item)),
                      seen.insert(title).inserted
                else { continue }
                commands.append(Command(title: title, kind: kind, element: item))
            }
        }
        // Erst die neuen Fenster, dann die Einstellungen - wie im Dock-Menue
        // von Apple, wo die Befehle der App in dieser Reihenfolge stehen.
        return commands.filter { $0.kind == .newItem } + commands.filter { $0.kind == .settings }
    }

    @MainActor
    static func plainNewWindow(pid: pid_t) -> Command? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let v = AX.copy(app, kAXMenuBarAttribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        let menus = AX.elements(unsafeDowncast(v, to: AXUIElement.self), kAXChildrenAttribute)
        for i in [1, 2] where menus.count > i {
            guard let menu = AX.elements(menus[i], kAXChildrenAttribute).first else { continue }
            for item in AX.elements(menu, kAXChildrenAttribute) {
                let sub = AX.elements(item, kAXChildrenAttribute).first
                for x in sub.map({ AX.elements($0, kAXChildrenAttribute) }) ?? [item] {
                    guard let k = shortcut(of: x), k.modifiers == 0, k.character.uppercased() == "N",
                          (AX.copy(x, kAXEnabledAttribute) as? NSNumber)?.boolValue ?? false else { continue }
                    return Command(title: AX.string(x, kAXTitleAttribute) ?? "", kind: .newItem, element: x)
                }
            }
        }
        return nil
    }

    /// Das Tastenkuerzel eines Menuepunkts, `nil` wenn er keines hat.
    @MainActor
    private static func shortcut(of item: AXUIElement) -> MenuShortcut? {
        guard let character = AX.string(item, kAXMenuItemCmdCharAttribute), !character.isEmpty else { return nil }
        let modifiers = (AX.copy(item, kAXMenuItemCmdModifiersAttribute) as? NSNumber)?.intValue ?? 0
        return MenuShortcut(character: character, modifiers: modifiers)
    }

    /// App nach vorne, dann den Menuepunkt auswaehlen - wie ueber ihre
    /// Menueleiste, das neue Fenster kommt also auf dem aktuellen Schreibtisch.
    @MainActor
    static func press(_ command: Command, of app: NSRunningApplication) {
        app.activate()
        AXUIElementPerformAction(command.element, kAXPressAction as CFString)
    }
}
