import Cocoa
import SwiftUI
import Carbon.HIToolbox

final class BoardWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// Keep the glass background and SwiftUI surface sized by the same window bounds.
final class BoardSurface: NSView {
    private let glass: NSView
    func updateGlass(active: Bool) {
        if #available(macOS 26, *), let effect = glass as? NSGlassEffectView {
            effect.style = active ? .regular : .clear
        }
    }
    let host: NSHostingView<Panel>
    init(board: Board, frame: NSRect) {
        if #available(macOS 26, *) {
            let effect = NSGlassEffectView()
            effect.style = .clear
            effect.cornerRadius = 26
            glass = effect
        } else {
            let blur = NSVisualEffectView()
            blur.material = .hudWindow
            blur.blendingMode = .behindWindow
            blur.state = .active
            glass = blur
        }
        host = NSHostingView(rootView:Panel(board:board))
        super.init(frame:frame)
        // Clip both sibling layers, including the active glass effect, at the outer edge.
        wantsLayer = true
        layer?.cornerRadius = 26
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        focusRingType = .none
        host.focusRingType = .none
        host.sizingOptions = []
        for view in [glass as NSView,host as NSView] {
            addSubview(view)
            view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo:leadingAnchor),
                view.trailingAnchor.constraint(equalTo:trailingAnchor),
                view.topAnchor.constraint(equalTo:topAnchor),
                view.bottomAnchor.constraint(equalTo:bottomAnchor)
            ])
        }
    }
    required init?(coder:NSCoder) { fatalError() }
}

struct DragHandle: NSViewRepresentable {
    final class Grip: NSView {
        override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds,cursor:.openHand) }
        private var grabPoint = NSPoint.zero
        override var mouseDownCanMoveWindow: Bool { false }
        override func mouseDown(with event:NSEvent) {
            grabPoint = event.locationInWindow
        }
        override func mouseDragged(with event:NSEvent) {
            guard let window else { return }
            let point = window.convertPoint(toScreen:event.locationInWindow)
            window.setFrameOrigin(NSPoint(x:point.x - grabPoint.x,y:point.y - grabPoint.y))
        }
        override func mouseUp(with event:NSEvent) {
            (NSApp.delegate as? Delegate)?.refit()
        }
    }
    func makeNSView(context:Context) -> Grip { Grip() }
    func updateNSView(_ view:Grip,context:Context) {}
}

final class Delegate:NSObject, NSApplicationDelegate, NSWindowDelegate {
    let board = Board()
    let window = BoardWindow(contentRect:NSRect(x:0,y:0,width:370,height:492),styleMask:[.borderless],backing:.buffered,defer:false)
    private var status: NSStatusItem?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification:Notification) {
        if let url = Bundle.main.url(forResource:"AppIcon",withExtension:"icns"), let icon = NSImage(contentsOf:url) {
            NSApp.applicationIconImage = icon
        }
        window.title = "任务看板"
        window.isOpaque = false
        window.backgroundColor = .clear
        window.delegate = self
        window.hasShadow = false
        window.isMovableByWindowBackground = false
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.level = board.pinned ? .floating : .normal
        window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        board.window = window
        window.contentView = BoardSurface(board:board,frame:window.contentLayoutRect)
        if let area = NSScreen.main?.visibleFrame {
            window.setFrameTopLeftPoint(NSPoint(x:area.maxX-388,y:area.maxY-26))
        }
        window.setFrameAutosaveName("FloatingTasksLocation")
        board.fitWindow()
        NotificationCenter.default.addObserver(self,selector:#selector(refit),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        setupMenu()
        setupShortcut()
        NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            let modifiers = event.modifierFlags.intersection([.control,.option,.command,.shift])
            if event.keyCode == kVK_Escape && modifiers.isEmpty,
               let self, event.window === self.window,
               (self.window.firstResponder as? NSTextView)?.hasMarkedText() != true {
                self.board.back()
                return nil
            }
            if event.keyCode == kVK_ANSI_N && modifiers == [.control,.option] {
                self?.newTask()
                return nil
            }
            return event
        }
        board.onUpdate = { [weak self] in self?.updateStatus() }
        board.onAlert = { [weak self] in
            guard let self else { return }
            self.window.orderFrontRegardless()
            NSApp.requestUserAttention(.informationalRequest)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(recheck),name:NSWorkspace.didWakeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(recheck),name:NSNotification.Name.NSSystemClockDidChange,object:nil)
        board.schedule()
        board.show()
    }
    @objc func refit() { board.fitWindow() }
    func windowDidBecomeKey(_ notification: Notification) { setFocus(true) }
    func windowDidResignKey(_ notification: Notification) { setFocus(false) }

    private func setFocus(_ active: Bool) {
        board.updateFocus(active)
        (window.contentView as? BoardSurface)?.updateGlass(active:active)
    }

    func windowDidMove(_ notification:Notification) {
        NSObject.cancelPreviousPerformRequests(withTarget:self,selector:#selector(refitAfterDrag),object:nil)
        perform(#selector(refitAfterDrag),with:nil,afterDelay:0.12)
    }
    @objc func refitAfterDrag() {
        if NSEvent.pressedMouseButtons & 1 != 0 {
            perform(#selector(refitAfterDrag),with:nil,afterDelay:0.12)
        } else { board.fitWindow() }
    }
    @objc func recheck() { board.schedule(); board.fitWindow() }
    @objc func goBack() { board.back() }
    @objc func saveTask() {
        if !board.picking && !board.quickEntry && board.editing != nil { board.saveRequest += 1 }
    }
    @objc func resetWindow() {
        guard let screen = NSScreen.main else { return }
        let area = screen.visibleFrame
        window.setFrameTopLeftPoint(NSPoint(x:area.midX-window.frame.width/2,y:area.midY+window.frame.height/2))
        board.show()
    }
    @objc func newTask() { board.show(add:true) }
    @objc func toggleWindow() {
        if window.isVisible { window.orderOut(nil) } else { board.show() }
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        board.show()
        return true
    }
    func updateStatus() {
        let button = status?.button
        let task = board.due.first ?? board.data.current ?? board.data.queue.first
        button?.toolTip = task?.title ?? "任务看板"
        button?.image = NSImage(systemSymbolName:board.due.isEmpty ? "checklist":"bell.badge.fill",accessibilityDescription:"任务看板")
    }
    func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status = item
        item.button?.target = self
        item.button?.action = #selector(toggleWindow)
        let menu = NSMenu()
        let main = NSMenuItem()
        menu.addItem(main)
        let submenu = NSMenu()
        submenu.addItem(withTitle:"返回上一级",action:#selector(goBack),keyEquivalent:"[").target = self
        submenu.addItem(withTitle:"保存任务",action:#selector(saveTask),keyEquivalent:"s").target = self
        submenu.addItem(withTitle:"将看板移回屏幕中央",action:#selector(resetWindow),keyEquivalent:"0").target = self
        submenu.addItem(.separator())
        submenu.addItem(withTitle:"快速记录",action:#selector(newTask),keyEquivalent:"n").target = self
        submenu.addItem(withTitle:"隐藏看板",action:#selector(toggleWindow),keyEquivalent:"w").target = self
        submenu.addItem(withTitle:"退出任务看板",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        main.submenu = submenu
        let edit = NSMenuItem()
        menu.addItem(edit)
        edit.submenu = NSMenu(title:"编辑")
        for (title,action,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.submenu?.addItem(withTitle:title,action:Selector(action),keyEquivalent:key)
        }
        NSApp.mainMenu = menu
    }
    func setupShortcut() {
        var spec = EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _,event,_ in
            var key = EventHotKeyID()
            guard let event, GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&key) == noErr,
                  key.signature == 0x46544244 else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async { (NSApp.delegate as? Delegate)?.newTask() }
            return noErr
        },1,&spec,nil,&handler)
        guard result == noErr else { return }
        board.shortcut = RegisterEventHotKey(UInt32(kVK_ANSI_N),UInt32(controlKey | optionKey),
            EventHotKeyID(signature:0x46544244,id:1),GetApplicationEventTarget(),0,&hotKey) == noErr
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = Delegate()
app.delegate = delegate
app.run()
