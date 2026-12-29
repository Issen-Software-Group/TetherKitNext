import AppKit
import SwiftUI
import TetherKitNextIPC
import TetherKitNextUIModel

/// Owns the main window as a plain AppKit `NSWindow`.
///
/// Why not a SwiftUI `Window` scene (AGENTS.md pitfall 29): with a `MenuBarExtra` alongside, SwiftUI recreates
/// a closed `Window` scene whenever the windowless app is activated, which clicking the menu bar item does,
/// and dismissing the resurrected window after the fact still let it flash. With no window scene SwiftUI has
/// nothing to resurrect. Presentation also becomes deterministic: the window exists from
/// `applicationDidFinishLaunching`, also for bare `swift run` binaries, and `applicationShouldHandleReopen`
/// (Dock / Finder double-click in menu-bar-only mode) reaches us. SwiftUI still renders everything inside an
/// `NSHostingController` with toolbar and title bridging, so `.toolbar` / `.navigationTitle` in ContentView
/// keep working.
///
/// Closing: `isReleasedWhenClosed = false`, so the red button, File ▸ Close (⌘W) and `close()` only order the
/// window out. The SwiftUI view tree is dropped while the window is closed (AppModel.showsWindowContent, AGENTS.md
/// pitfall 52) and rebuilt by `present()`; AppDelegate's window notifications drop the app to the `.accessory` policy
/// (menu-bar-only mode).
///
/// Size stability: `sizingOptions = [.minSize]` makes the hosting controller push only the content's minimum
/// size into the window. By default it also publishes the preferred (intrinsic) size, and pages differ in
/// intrinsic height, so switching pages would resize the window, which macOS 26 animates in step with the
/// content change. It is set before the controller becomes the window's content, so the first layout already
/// uses it.
@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    /// Set once at launch by AppDelegate; nil only before that.
    private(set) static var shared: MainWindowController?

    private let model: AppModel
    private let window: NSWindow

    /// Frame autosave name: the window reopens where the user left it.
    private static let autosaveName = "TetherKitNextMainWindow"

    static func install(model: AppModel) -> MainWindowController {
        if let shared { return shared }
        let controller = MainWindowController(model: model)
        shared = controller
        return controller
    }

    private init(model: AppModel) {
        self.model = model

        let hosting = NSHostingController(rootView: MainWindowRoot(model: model))
        hosting.sizingOptions = [.minSize]
        hosting.sceneBridgingOptions = [.toolbars, .title]

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0,
                                width: Design.Window.defaultWidth,
                                height: Design.Window.defaultHeight),
            styleMask: [.titled, .closable, .miniaturizable, .resizable,
                        .fullSizeContentView],
            backing: .buffered,
            defer: false)
        window.title = "TetherKitNext"
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: Design.Window.minWidth,
                                       height: Design.Window.minHeight)
        window.contentViewController = hosting
        // contentViewController adopts the controller's view size; put the design size back before restoring any
        // saved frame.
        window.setContentSize(NSSize(width: Design.Window.defaultWidth,
                                     height: Design.Window.defaultHeight))
        window.center()
        window.setFrameAutosaveName(Self.autosaveName)
        // A saved frame can be smaller than the content allows (another version, another display setup).
        if window.frame.width < Design.Window.minWidth || window.frame.height < Design.Window.minHeight {
            window.setContentSize(NSSize(width: Design.Window.defaultWidth, height: Design.Window.defaultHeight))
            window.center()
        }

        super.init()
        window.delegate = self
    }

    var isVisible: Bool { window.isVisible || window.isMiniaturized }

    /// Shows the window and brings the app forward. Idempotent: safe from launch, the menu bar panel, and Dock /
    /// Finder reopen alike. `pane` selects a page; nil keeps the last one.
    func present(_ pane: Pane? = nil) {
        if let pane {
            UserDefaults.standard.set(pane.rawValue, forKey: PreferenceKey.selectedPane)
        }
        model.mainWindowWillShow()
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        if window.isMiniaturized {
            window.deminiaturize(nil)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// File ▸ Close (⌘W). A minimized main window is never key, so `NSApp.keyWindow?.performClose` alone would do
    /// nothing for it; fall back to closing the main window when nothing else is key.
    func closeFrontWindow() {
        if let key = NSApp.keyWindow {
            key.performClose(nil)
        } else if window.isMiniaturized {
            window.close()
        }
    }

    // MARK: NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) {
        model.windowDidAppear()
    }

    func windowWillClose(_ notification: Notification) {
        model.mainWindowDidClose()
    }

    func windowDidMiniaturize(_ notification: Notification) {
        model.windowDidDisappear()
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        model.windowDidAppear()
    }
}

/// The SwiftUI content of the main window.
private struct MainWindowRoot: View {
    var model: AppModel

    var body: some View {
        ZStack {
            // A closed window keeps no view tree (AppModel.showsWindowContent): hidden SwiftUI views still re-run
            // layout on every poll.
            if model.showsWindowContent {
                ContentView(model: model)
            }
        }
        .frame(minWidth: Design.Window.minWidth, minHeight: Design.Window.minHeight)
        // Rebuild on a language switch (SwiftUI cannot see the global string table change;
        // docs/GUI-ARCHITECTURE.md).
        .id(model.languageRevision)
    }
}
