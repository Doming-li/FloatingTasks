import Cocoa
import SwiftUI

enum TaskGroup: CaseIterable {
    case urgent, regular, completed
    var name: String {
        switch self {
        case .urgent: "紧急"
        case .regular: "待办/进行中"
        case .completed: "已完成"
        }
    }
}

struct Todo: Identifiable, Codable, Equatable {
    var id = UUID()
    var title: String
    var done = false
    // An absent priority in an older board is an ordinary task.
    var urgent: Bool?
    var group: TaskGroup { done ? .completed : urgent == true ? .urgent : .regular }
    var note: String?
    var link: String?
    var project: String?
    var reminder: Date?
    var paused: Bool?
    var startedAt: Date?
    var completedAt: Date?
}

struct Snapshot: Codable, Equatable {
    var items: [Todo] = []
    var focus: UUID?
    var lastDeleted: Todo?
    var current: Todo? { items.first { $0.id == focus && !$0.done } }
    var queue: [Todo] {
        let waiting = items.filter { !$0.done && $0.id != focus }
        return waiting.filter { $0.group == .urgent } + waiting.filter { $0.group == .regular }
    }
    var counts: [TaskGroup:Int] {
        items.reduce(into:[:]) { $0[$1.group,default:0] += 1 }
    }
    var finished: [Todo] { items.filter(\.done) }

    mutating func start(_ id: UUID) {
        guard id != focus, items.contains(where: { $0.id == id && !$0.done }) else { return }
        if var previous = current {
            previous.paused = true
            items.removeAll { $0.id == previous.id }
            items.insert(previous, at: 0)
        }
        focus = id
        if let index = items.firstIndex(where: { $0.id == id }) {
            items[index].paused = false
            if items[index].startedAt == nil { items[index].startedAt = Date() }
        }
    }

    mutating func add(_ title: String, urgent: Bool = false) {
        let task = Todo(title:title,urgent:urgent ? true : nil)
        let startImmediately = current == nil && queue.isEmpty
        items.append(task)
        if startImmediately { start(task.id) }
    }

    mutating func complete(_ id: UUID, at time: Date = Date()) {
        guard let index = items.firstIndex(where: { $0.id == id && !$0.done }) else { return }
        var task = items.remove(at: index)
        task.done = true
        task.completedAt = time
        task.reminder = nil
        task.paused = false
        if focus == task.id { focus = nil }
        items.insert(task, at: 0)
    }
}

final class Board: ObservableObject {
    @Published private(set) var data = Snapshot()
    enum Mode: String { case full, list, summary = "single" }
    @Published var listFilter: TaskGroup?
    @Published var draftUrgent = UserDefaults.standard.bool(forKey:"draftUrgent") {
        didSet { UserDefaults.standard.set(draftUrgent,forKey:"draftUrgent") }
    }
    @Published private(set) var mode = Mode(rawValue:UserDefaults.standard.string(forKey:"boardMode") ?? "")
        ?? (UserDefaults.standard.bool(forKey:"mini") ? .list : .full)
    private var anchorFrame: NSRect?
    private var lastFittedFrame: NSRect?
    @Published private(set) var isKey = false
    @Published var pinned = !UserDefaults.standard.bool(forKey: "unpinned")
    @Published var history = false
    @Published var picking = false
    @Published var editing: Todo?
    @Published var backRequest = 0
    @Published var saveRequest = 0
    @Published var quickEntry = false
    @Published var input = "" { didSet { UserDefaults.standard.set(input, forKey:"draft") } }
    @Published var error = ""
    @Published var undoText = ""
    @Published var now = Date()
    @Published var capture = 0
    @Published var shortcut = false
    weak var window: NSWindow?
    var onUpdate: (() -> Void)?
    var onAlert: (() -> Void)?
    private var previous: Snapshot?
    private var undoTimer: Timer?
    private var alarm: Timer?
    private var notified = [UUID:Date]()
    private var lastRead: Data?
    private(set) var locked = false
    let file: URL
    init(file: URL = URL.applicationSupportDirectory.appendingPathComponent("FloatingTasks/board.json")) {
        self.file = file
        input = UserDefaults.standard.string(forKey:"draft") ?? ""
        do {
            if FileManager.default.fileExists(atPath:file.path) {
                let bytes = try Data(contentsOf:file)
                data = try JSONDecoder().decode(Snapshot.self, from: bytes)
                lastRead = bytes
                // The previous version saved one snapshot before deleting a task.
                if data.lastDeleted == nil,
                   let backup = try? Data(contentsOf:file.appendingPathExtension("bak")),
                   let old = try? JSONDecoder().decode(Snapshot.self,from:backup),
                   old.items.count == data.items.count + 1,
                   let removed = old.items.first(where: { item in !data.items.contains { $0.id == item.id } }),
                   old.items.filter({ $0.id != removed.id }) == data.items {
                    data.lastDeleted = removed
                }
            }
        } catch {
            locked = true
            self.error = "无法读取任务，原数据已保留"
        }
    }
    var due: [Todo] {
        data.items.filter { !$0.done && ($0.reminder ?? .distantFuture) <= now }
            .sorted { ($0.reminder ?? .distantFuture) < ($1.reminder ?? .distantFuture) }
    }
    func schedule() {
        alarm?.invalidate()
        now = Date()
        let pending = data.items.filter { !$0.done && $0.reminder != nil }
        notified = notified.filter { id, date in pending.contains { $0.id == id && $0.reminder == date } }
        let fresh = due.filter { notified[$0.id] != $0.reminder }
        if !fresh.isEmpty, onAlert != nil {
            for task in fresh { notified[task.id] = task.reminder }
            onAlert?()
        }
        onUpdate?()
        let dates = pending.compactMap(\.reminder).filter { $0 > now }
        guard let next = dates.min() else { return }
        let timer = Timer(fire:next, interval:0, repeats:false) { [weak self] _ in self?.schedule() }
        RunLoop.main.add(timer, forMode:.common)
        alarm = timer
    }
    @discardableResult
    func change(_ message: String = "", _ mutation: (inout Snapshot) -> Void) -> Bool {
        guard !locked else { return false }
        var next = data
        mutation(&next)
        guard next != data else { return true }
        do {
            let fm = FileManager.default
            try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            let existing = fm.fileExists(atPath:file.path) ? try Data(contentsOf:file) : nil
            guard existing == lastRead else {
                error = "文件已在别处更新，请重开看板"
                return false
            }
            let bytes = try JSONEncoder().encode(next)
            if let existing { try existing.write(to:file.appendingPathExtension("bak"),options:.atomic) }
            try bytes.write(to:file,options:.atomic)
            lastRead = bytes
            self.error = ""
        } catch {
            self.error = "保存失败，改动未写入，请重试"
            return false
        }
        undoTimer?.invalidate()
        previous = message.isEmpty ? nil : data
        undoText = message
        data = next
        if !message.isEmpty {
            undoTimer = Timer.scheduledTimer(withTimeInterval:8,repeats:false) { [weak self] _ in
                self?.undoText = ""
                self?.previous = nil
            }
        }
        schedule()
        return true
    }
    func reopen(_ item: Todo) {
        guard item.done, data.finished.contains(where: { $0.id == item.id }) else { return }
        var pending = item
        pending.title = item.title.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !pending.title.isEmpty else { return }
        pending.done = false
        pending.completedAt = nil
        pending.paused = false
        if change("已恢复到待办", { state in
            state.items.removeAll { $0.id == item.id }
            state.items.insert(pending, at:0)
        }) {
            editing = nil
            listFilter = nil
            history = false
        }
    }
    func restoreDeleted() {
        guard var item = data.lastDeleted, !data.items.contains(where: { $0.id == item.id }) else { return }
        if item.reminder.map({ $0 < Date() }) == true { item.reminder = nil }
        if change("已恢复删除的任务", { state in
            state.items.insert(item, at:0)
            state.lastDeleted = nil
        }) { history = item.done }
    }
    func back() {
        if quickEntry { quickEntry = false }
        else if picking { picking = false }
        else if editing != nil { backRequest += 1 }
        else { fitWindow() }
    }
    func undo() {
        guard let previous else { return }
        let restoringCompletion = previous.finished.count > data.finished.count
        if change("", { $0 = previous }) {
            history = restoringCompletion
            if restoringCompletion && mode == .list { listFilter = .completed }
        }
    }
    func finish(_ item: Todo) {
        let end = Date()
        change("完成于 " + end.formatted(date:.omitted,time:.standard)) { state in
            state.complete(item.id, at:end)
        }
    }
    func start(_ task: Todo, acknowledge: Bool = false) {
        change("已切换任务") { state in
            state.start(task.id)
            if acknowledge, let i = state.items.firstIndex(where: { $0.id == task.id }) {
                state.items[i].reminder = nil
            }
        }
        history = false
    }
    func remind(_ item: Todo, at date: Date?) {
        change(date == nil ? "已取消提醒" : "已设置提醒") { state in
            if let index = state.items.firstIndex(where: { $0.id == item.id }) {
                state.items[index].reminder = date
            }
        }
    }
    var visibleMode: Mode {
        editing != nil || picking || quickEntry ? .full : mode
    }
    func clearDraft() {
        input = ""
        draftUrgent = false
        listFilter = nil
    }
    var miniTasks: [Todo] {
        if listFilter == .completed { return data.finished }
        let reminders = due
        let reminded = Set(reminders.map(\.id))
        let others = [data.current].compactMap { $0 } + data.queue
        let tasks = reminders + others.filter { !reminded.contains($0.id) }
        guard let listFilter else { return tasks }
        return tasks.filter { $0.group == listFilter }
    }
    var panelHeight: CGFloat {
        let messageHeight = undoText.isEmpty && error.isEmpty ? 0 : 26
        switch visibleMode {
        case .summary: return CGFloat(54 + messageHeight)
        case .list: return CGFloat(55 + min(5, max(1, miniTasks.count)) * 51 + messageHeight)
        case .full: break
        }
        if quickEntry && editing == nil && !picking { return error.isEmpty ? 148 : 178 }
        if editing != nil || picking { return 510 }
        if !due.isEmpty { return 532 }
        let count = history ? data.finished.count : data.queue.count
        let task = data.current ?? data.queue.first
        let extra = (task?.title.count ?? 0) > 14 || task?.note?.isEmpty == false || task?.project != nil ? 72 : 0
        return CGFloat(min(510, 428 + extra + min(3, max(0, count - 1)) * 44))
    }
    var preferredSize: NSSize {
        let width: CGFloat = switch visibleMode {
        case .summary: 262
        case .list: 314
        case .full: 370
        }
        return NSSize(width:width,height:panelHeight)
    }

    static func fittedFrame(from old: NSRect, size: NSSize, in area: NSRect) -> NSRect {
        let width = min(size.width, area.width)
        let height = min(size.height, area.height)
        let x = old.midX > area.midX ? old.maxX - width : old.minX
        return NSRect(x:max(area.minX,min(x,area.maxX - width)),
                      y:max(area.minY,min(old.maxY,area.maxY) - height),
                      width:width,height:height)
    }
    func fitWindow() {
        guard let window, let screen = window.screen ?? NSScreen.main else { return }
        // Keep the original anchor across temporary screen-edge clamping during edits.
        if window.frame != lastFittedFrame { anchorFrame = window.frame }
        let frame = Self.fittedFrame(from:anchorFrame ?? window.frame,size:preferredSize,in:screen.visibleFrame.insetBy(dx:4,dy:4))
        lastFittedFrame = frame
        if window.frame != frame {
            window.setFrame(frame,display:false)
            window.contentView?.layoutSubtreeIfNeeded()
            window.contentView?.needsDisplay = true
        }
    }
    func resize(_ target: Mode, filter: TaskGroup? = nil) {
        if target == .full { history = listFilter == .completed }
        listFilter = target == .list ? filter : nil
        mode = target
        UserDefaults.standard.set(target.rawValue,forKey:"boardMode")
        fitWindow()
    }
    func show(add: Bool = false) {
        if add && (editing != nil || picking || mode != .full) {
            quickEntry = true
        } else if add {
            history = false
        }
        fitWindow()
        NSApp.activate(ignoringOtherApps:true)
        window?.makeKeyAndOrderFront(nil)
        if add { capture += 1 }
    }
    func openChat(_ task: Todo) {
        guard let url = chatURL(task.link ?? ""), NSWorkspace.shared.open(url) else {
            error = "链接无法打开，请在任务详情中重新关联"
            return
        }
        error = ""
    }
    func updateFocus(_ active: Bool) {
        guard isKey != active else { return }
        isKey = active
    }
    func pin() {
        pinned.toggle()
        UserDefaults.standard.set(!pinned,forKey:"unpinned")
        window?.level = pinned ? .floating : .normal
    }
}
