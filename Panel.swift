import SwiftUI
import Cocoa

private let accent = Color(nsColor:.systemBlue)
private extension View {
    func frost(_ radius: CGFloat, shade: Double = 0.24) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        let tint = Color(red:0.055,green:0.082,blue:0.11)
        return self
            .background(LinearGradient(colors:[tint.opacity(shade * 0.42),tint.opacity(shade * 0.64)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing),in:shape)
            .background {
                if #available(macOS 26, *) {
                    shape.fill(.clear).glassEffect(.clear,in:shape).opacity(0.12)
                } else {
                    shape.fill(.white.opacity(0.06))
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.83),.white.opacity(0.08),.white.opacity(0.48)],
                    startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.9).allowsHitTesting(false)
            }
    }
}
private func whenText(_ date: Date) -> String {
    let day = Calendar.current.isDateInToday(date) ? "" : date.formatted(.dateTime.month(.twoDigits).day(.twoDigits)) + " "
    return day + date.formatted(date:.omitted,time:.shortened)
}

private extension TaskGroup {
    var tint: Color {
        switch self {
        case .urgent: Color(red:1,green:0.31,blue:0.30)
        case .regular: Color(red:1,green:0.82,blue:0.08)
        case .completed: Color(red:0.16,green:0.61,blue:1)
        }
    }
}

struct PriorityChoice: View {
    @Binding var urgent: Bool
    var body: some View {
        HStack(spacing:1) {
            ForEach([false,true],id:\.self) { high in
                let selected = urgent == high
                let label = high ? "紧急" : "普通"
                Button { urgent = high } label: {
                    HStack(spacing:4) {
                        Circle().fill(high ? TaskGroup.urgent.tint : TaskGroup.regular.tint)
                            .frame(width:7,height:7)
                        Text(label).font(.system(size:11,weight:.semibold))
                    }.foregroundStyle(selected ? Color.black.opacity(0.84) : .white)
                        .padding(.horizontal,7).frame(height:23)
                        .background(selected ? Color.white.opacity(0.96) : .clear,in:Capsule())
                        .contentShape(Capsule())
                }.buttonStyle(.plain).accessibilityLabel("优先级" + label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help("优先级设为" + label)
            }
        }.padding(2).background(.black.opacity(0.21),in:Capsule()).fixedSize()
    }
}

struct Tool: View {
    var symbol: String
    var hint: String
    var action: () -> Void
    @State private var hover = false
    init(_ symbol:String,_ hint:String,_ action:@escaping () -> Void) {
        self.symbol = symbol
        self.hint = hint
        self.action = action
    }
    var body: some View {
        Button(action:action) {
            Image(systemName:symbol).frame(width:26,height:26)
                .background(.primary.opacity(hover ? 0.1 : 0),in:RoundedRectangle(cornerRadius:7))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).help(hint).accessibilityLabel(hint).onHover { hover = $0 }
    }
}

struct TaskEditor: View {
    @ObservedObject var board: Board
    @State private var task: Todo
    @State private var date: Date
    @State private var prompt: Prompt?
    private enum Prompt { case leave, remove }
    init(board: Board, item: Todo) {
        self.board = board
        _task = State(initialValue:item)
        _date = State(initialValue:item.reminder ?? Date().addingTimeInterval(1800))
    }
    var original: Todo? { board.data.items.first { $0.id == task.id } }
    var valid: Bool { !task.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    func leave() {
        if prompt != nil { prompt = nil }
        else if task != original { prompt = .leave }
        else { board.editing = nil }
    }
    func save(finish: Bool = false) {
        guard valid, original != nil else { return }
        task.title = task.title.trimmingCharacters(in:.whitespacesAndNewlines)
        let end = Date()
        let message = finish ? "完成于 " + end.formatted(date:.omitted,time:.standard) : "已保存修改"
        guard board.change(message, { state in
            if let i = state.items.firstIndex(where: { $0.id == task.id }) { state.items[i] = task }
            if finish { state.complete(task.id,at:end) }
        }) else { return }
        prompt = nil
        if finish, let saved = original {
            task = saved
            board.editing = saved
        } else { board.editing = nil }
    }
    func remove() {
        guard let original else { return }
        if board.change("已删除任务", { state in
            state.lastDeleted = original
            state.items.removeAll { $0.id == original.id }
            if state.focus == original.id { state.focus = nil }
        }) { board.editing = nil }
    }
    func timestamp(_ title:String, _ value:Date?, empty:String) -> some View {
        HStack {
            Text(title).foregroundStyle(.white.opacity(0.85))
            Spacer()
            Text(value?.formatted(date:.numeric,time:.standard) ?? empty).monospacedDigit()
        }.font(.callout)
    }
    var header: some View {
        HStack {
            Button { leave() } label: { Label("返回",systemImage:"chevron.left") }
                .help("返回上一级 (Esc)")
            Text("任务详情").font(.headline).frame(maxWidth:.infinity).frame(height:32).overlay { DragHandle() }
            Button("保存") { save() }.disabled(!valid).buttonStyle(.borderedProminent).tint(accent).help("保存并返回 (⌘S)")
        }.frame(height:34)
    }
    var reminders: some View {
        VStack(alignment:.leading,spacing:10) {
            Toggle("提醒我",isOn:Binding(get:{task.reminder != nil},set:{task.reminder = $0 ? date : nil})).toggleStyle(.switch)
            HStack {
                ForEach([10,30,60],id:\.self) { minutes in
                    Button("\(minutes) 分钟后") {
                        date = Date().addingTimeInterval(Double(minutes * 60))
                        task.reminder = date
                    }
                }
            }
            if task.reminder != nil {
                DatePicker("提醒时间",selection:Binding(get:{ date },set:{date = $0; task.reminder = $0}),displayedComponents:[.date,.hourAndMinute]).labelsHidden()
                if date <= Date() { Text("已到时间，保存后立即提醒").foregroundStyle(.orange) }
            }
            Text("看板运行时会浮出提醒，点 × 隐藏后也有效。").font(.caption).foregroundStyle(.white.opacity(0.82))
        }
    }
    var fields: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("任务").font(.headline)
            TextField("要做什么",text:$task.title,axis:.vertical).lineLimit(1...3)
            if !valid { Text("请填写任务名称").font(.caption) }
            if !task.done {
                HStack {
                    Text("优先级").font(.headline)
                    Spacer()
                    PriorityChoice(urgent:Binding(get:{task.urgent == true},set:{ task.urgent = $0 ? true : nil }))
                }
            }
            Text("做到哪了").font(.headline)
            TextField("切回来时，下一步从哪里继续？",text:Binding(get:{task.note ?? ""},set:{task.note = $0.isEmpty ? nil : $0}),axis:.vertical).lineLimit(2...4)
            HStack {
                Button(task.link == nil ? "关联 GPT 对话" : "更换对话") { board.picking = true }
                if task.link != nil {
                    Button("打开") { board.openChat(task) }
                    Button("解除关联") { task.link = nil; task.project = nil }
                }
            }
            if !task.done { reminders }
        }.textFieldStyle(.roundedBorder).frame(maxWidth:.infinity,alignment:.leading).padding(4)
    }
    @ViewBuilder var footer: some View {
        if let prompt {
            VStack(spacing:8) {
                Text(prompt == .leave ? "退出前要保存修改吗？" : "确认删除这件任务吗？").font(.headline)
                HStack {
                    Button("继续编辑") { self.prompt = nil }
                    if prompt == .leave {
                        Button("不保存") { board.editing = nil }
                        Button("保存并返回") { save() }.disabled(!valid).buttonStyle(.borderedProminent).tint(accent)
                    } else {
                        Button("确认删除",role:.destructive,action:remove)
                    }
                }
            }.frame(maxWidth:.infinity).padding(8).frost(14)
        } else {
            HStack {
                Button(board.mode == .summary ? "返回统计浮窗" : "返回列表",action:leave)
                Spacer()
                if !task.done {
                    Button("结束任务") { save(finish:true) }.disabled(!valid)
                } else {
                    Button("恢复待办") { board.reopen(task) }
                        .disabled(!valid).help("保存当前修改并恢复为未完成")
                }
                Tool("trash","删除任务") { prompt = .remove }
            }.frame(height:32)
        }
    }
    var body: some View {
        VStack(spacing:9) {
            header.layoutPriority(2)
            VStack(spacing:4) {
                timestamp("开始时间",task.startedAt,empty:task.done || task.paused == true || board.data.focus == task.id ? "未记录" : "尚未开始")
                if task.done { timestamp("完成时间",task.completedAt,empty:"未记录") }
            }.padding(10).frost(14)
            ScrollView { fields }.scrollBounceBehavior(.basedOnSize)
            if !board.error.isEmpty { Text(board.error).font(.caption) }
            Divider()
            footer.fixedSize(horizontal:false,vertical:true).layoutPriority(2)
        }.padding(15)
        .buttonStyle(.bordered)
        .tint(.white)
        .onChange(of:board.editing) { _,updated in
            guard let updated else { return }
            task.link = updated.link
            task.project = updated.project
        }
        .onChange(of:board.backRequest) { _,_ in leave() }
        .onChange(of:board.saveRequest) { _,_ in if prompt != .remove { save() } }
    }
}

struct Panel: View {
    @ObservedObject var board: Board
    @FocusState private var typing: Bool
    var current: Todo? { board.data.current }
    var queue: [Todo] { board.data.queue }
    var next: Todo? { current ?? queue.first }
    var warning: Todo? { board.due.first }
    func submit() {
        let text = board.input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if board.change("已添加待办", { $0.add(text,urgent:board.draftUrgent) }) {
            board.clearDraft()
            if board.quickEntry { board.quickEntry = false }
            else { board.history = false; typing = true }
        }
    }
    func edit(_ task:Todo) {
        board.editing = task
    }
    var header: some View {
        HStack(spacing:3) {
            VStack(alignment:.leading,spacing:1) {
                Text("任务看板").font(.system(size:17,weight:.semibold))
                Text("\(queue.count + (current == nil ? 0 : 1)) 项未完成").font(.caption).foregroundStyle(.white.opacity(0.85))
            }.padding(.leading,5).frame(maxWidth:.infinity,alignment:.leading).overlay { DragHandle() }
            Tool("bubble.left.and.bubble.right","从 GPT 对话添加任务") { board.picking = true }
                .frame(width:35,height:35).frost(18)
            Tool(board.pinned ? "pin.fill":"pin",board.pinned ? "取消置顶":"置顶",board.pin)
                .foregroundStyle(board.pinned ? accent : .white)
                .frame(width:35,height:35).background(board.pinned ? Color.white : .black.opacity(0.22),in:Circle())
            Tool("arrow.down.right.and.arrow.up.left","收起为任务列表") { board.resize(.list) }
                .frame(width:35,height:35).frost(18)
            Tool("xmark","隐藏到菜单栏") { board.window?.orderOut(nil) }
                .frame(width:35,height:35).frost(18)
        }.foregroundStyle(.white).shadow(color:.black.opacity(0.12),radius:1,y:1)
    }
    func alert(_ task: Todo) -> some View {
        HStack(spacing:6) {
            Image(systemName:"bell.fill").foregroundStyle(.orange)
            Text(task.title).lineLimit(2).frame(maxWidth:.infinity,alignment:.leading).help(task.title)
            Button("稍后 10 分") { board.remind(task,at:Date().addingTimeInterval(600)) }
            Button("现在做") { board.start(task,acknowledge:true) }
        }.controlSize(.small).padding(9).background(.orange.opacity(0.14),in:RoundedRectangle(cornerRadius:10))
    }
    var focusCard: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:6) {
                if let task = next {
                    Circle().fill(task.group.tint).frame(width:8,height:8)
                } else {
                    Image(systemName:"arrow.right.circle")
                }
                Text((next?.group == .urgent ? "紧急 · " : "") + (current == nil ? "下一步":"正在做"))
                    .font(.system(size:12,weight:.semibold)).lineLimit(1)
                Spacer()
                if let task = next {
                    if task.link != nil {
                        Tool("bubble.left.and.bubble.right.fill","回到原对话") { board.openChat(task) }
                    }
                    if let date = task.reminder { Text(whenText(date)).font(.caption) }
                    Tool(task.reminder == nil ? "bell":"bell.fill","设置提醒") { edit(task) }
                    if current != nil {
                        Tool("pause.fill","暂停并放回队首") {
                            board.change("已暂停") { state in
                                if let i = state.items.firstIndex(where:{$0.id == task.id}) {
                                    var paused = state.items.remove(at:i)
                                    paused.paused = true
                                    state.items.insert(paused,at:0)
                                    state.focus = nil
                                }
                            }
                        }
                    }
                }
            }.foregroundStyle(.white.opacity(0.92)).frame(height:23)
            if let task = next {
                HStack(spacing:10) {
                    Button { edit(task) } label: {
                        VStack(alignment:.leading,spacing:5) {
                            if let project = task.project { Text(project).font(.caption).foregroundStyle(.white.opacity(0.82)).lineLimit(1) }
                            Text(task.title).font(.system(size:17,weight:.semibold)).lineLimit(3)
                            Text(task.note.flatMap { $0.isEmpty ? nil : $0 } ?? "＋ 记下下一步")
                                .foregroundStyle(.white.opacity(0.82)).font(.system(size:12)).lineLimit(2)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(task.title)
                    Button { current == nil ? board.start(task) : board.finish(task) } label: {
                        Image(systemName:current == nil ? "play.fill":"checkmark").font(.system(size:15,weight:.bold))
                            .foregroundStyle(accent).frame(width:37,height:37).background(.white,in:Circle())
                    }.buttonStyle(.plain).help(current == nil ? "开始":"完成").accessibilityLabel(current == nil ? "开始":"完成")
                }
            } else {
                Text(board.data.finished.isEmpty ? "先记下最重要的一件事" : "待办已清空").font(.system(size:17,weight:.semibold))
                Button { board.picking = true } label: {
                    Label("从 GPT 对话添加",systemImage:"bubble.left.and.bubble.right")
                }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.9)).font(.callout)
            }
        }.padding(.horizontal,17).padding(.vertical,13).frost(23,shade:0.26)
    }
    var composer: some View {
        HStack(spacing:6) {
            TextField("添加待办",text:$board.input,prompt:Text("记一件事，回车添加").foregroundColor(.white.opacity(0.83)))
                .textFieldStyle(.plain).focused($typing).onSubmit(submit)
            PriorityChoice(urgent:$board.draftUrgent)
            Button(action:submit) {
                Image(systemName:"plus").font(.system(size:13,weight:.semibold))
                    .foregroundStyle(accent).frame(width:27,height:27).background(.white,in:Circle())
            }.buttonStyle(.plain).accessibilityLabel("添加任务").help("添加任务（回车）")
                .disabled(board.input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }.padding(.leading,15).padding(.trailing,9).frame(height:45)
            .frost(23,shade:0.22)
            .overlay(Capsule().stroke(typing && board.isKey ? Color.white.opacity(0.86) : .clear,lineWidth:1.25).allowsHitTesting(false))
            .onChange(of:board.capture) { _,_ in typing = true }
    }
    func row(_ task:Todo) -> some View {
        HStack(alignment:.top,spacing:5) {
            Tool(task.done ? "checkmark.circle.fill":"circle",task.done ? "取消完成":"完成任务") { task.done ? board.reopen(task) : board.finish(task) }
                .font(.system(size:16)).foregroundStyle(task.group.tint)
            Button { edit(task) } label: {
                VStack(alignment:.leading,spacing:3) {
                    Text((task.group == .urgent ? "紧急 · " : "") + task.title).strikethrough(task.done).lineLimit(2).foregroundStyle(task.done ? Color.white.opacity(0.72) : .white)
                    if let note = task.note, !note.isEmpty { Text(note).lineLimit(1).font(.caption).foregroundStyle(.white.opacity(0.82)) }
                    HStack(spacing:8) {
                        if let project = task.project { Text(project).lineLimit(1).foregroundStyle(.white.opacity(0.82)) }
                        if task.paused == true { Text("上次暂停").foregroundStyle(accent) }
                        if let date = task.reminder { Label(whenText(date),systemImage:"bell").foregroundStyle(.white.opacity(0.82)) }
                        if let date = task.completedAt { Text("完成于 " + whenText(date)).foregroundStyle(.white.opacity(0.82)) }
                    }.font(.caption)
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.top,4).contentShape(Rectangle())
            }.buttonStyle(.plain).help(task.title)
            if task.link != nil { Tool("bubble.left","回到原对话") { board.openChat(task) }.foregroundStyle(accent) }
            if task.done {
                Button("恢复待办") { board.reopen(task) }
                    .font(.system(size:12,weight:.medium)).buttonStyle(.plain)
                    .padding(.horizontal,9).frame(height:26).background(.white.opacity(0.18),in:Capsule())
                    .fixedSize().help("恢复为未完成，保留原优先级")
            } else {
                Tool("bell","设置提醒") { edit(task) }.foregroundStyle(.white.opacity(0.82))
                Tool("play.fill","切换到这件事") { board.start(task) }.foregroundStyle(.white)
            }
        }.padding(.vertical,5)
    }
    var list: some View {
        let rows = board.history ? board.data.finished : queue
        return VStack(spacing:7) {
            HStack(spacing:4) {
                ForEach([false,true],id:\.self) { done in
                    Button {
                        board.history = done
                    } label: {
                        Text(done ? "已完成  \(board.data.finished.count)" : "待办  \(queue.count)")
                            .font(.system(size:12,weight:.semibold))
                            .padding(.horizontal,12).padding(.vertical,5)
                            .foregroundStyle(board.history == done ? Color.black.opacity(0.8) : .white)
                            .background(board.history == done ? Color.white.opacity(0.95) : .clear,in:Capsule())
                    }.buttonStyle(.plain)
                }
                Spacer()
                if board.history, let deleted = board.data.lastDeleted {
                    Menu {
                        Button("恢复「\(deleted.title)」") { board.restoreDeleted() }
                    } label: { Label("最近删除",systemImage:"trash") }
                    .menuStyle(.borderlessButton).fixedSize()
                }
            }
            ScrollView {
                LazyVStack(spacing:0) {
                    ForEach(rows) { task in row(task); Divider().opacity(0.6) }
                    if rows.isEmpty {
                        Image(systemName:board.history ? "checkmark.circle":"tray").font(.system(size:22)).foregroundStyle(.white.opacity(0.72)).padding(.top,6)
                        Text(board.history ? "完成的任务会留在这里":"暂无其他待办").font(.callout).foregroundStyle(.white.opacity(0.82)).padding(.top,6)
                    }
                }
            }.id(board.history)
        }.padding(10).frost(23,shade:0.20)
    }
    func miniRow(_ task: Todo) -> some View {
        let running = current?.id == task.id
        let late = (task.reminder ?? .distantFuture) <= board.now
        let status = late ? "到点了" : running ? "正在做" : task.paused == true ? "已暂停" : "待办"
        let line = task.done ? task.completedAt.map { "完成于 " + whenText($0) } ?? "已完成"
            : (task.group == .urgent ? "紧急 · " : "") + status
        return HStack(spacing:5) {
            Circle().fill(task.group.tint)
                .frame(width:7,height:7)
            Button { edit(task) } label: {
                VStack(alignment:.leading,spacing:2) {
                    Text(task.title).font(.system(size:13,weight:.semibold)).lineLimit(1)
                    Text(line).lineLimit(1)
                        .font(.caption).foregroundStyle(.white.opacity(0.83))
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help(task.title)
            if task.link != nil { Tool("bubble.left","回到原对话") { board.openChat(task) } }
            if task.done {
                Button("恢复待办") { board.reopen(task) }.buttonStyle(.plain)
                    .font(.callout.weight(.medium)).padding(.horizontal,8).frame(height:26)
                    .background(.white.opacity(0.17),in:Capsule()).fixedSize()
            } else {
                if late { Tool("clock.arrow.circlepath","10 分钟后提醒") { board.remind(task,at:Date().addingTimeInterval(600)) } }
                if !running || late {
                    Tool("play.fill","开始任务") { board.start(task,acknowledge:late) }
                }
                Tool("checkmark.circle","结束任务") { board.finish(task) }.font(.title3)
            }
        }.padding(.horizontal,11).frame(height:46).frost(17,shade:running ? 0.34 : 0.18)
    }
    var mini: some View {
        let tasks = board.miniTasks
        return VStack(spacing:4) {
            HStack(spacing:3) {
                Label("\(board.listFilter?.name ?? "任务")  \(tasks.count)",systemImage:"line.3.horizontal").font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth:.infinity,alignment:.leading).frame(height:26).overlay { DragHandle() }
                if board.listFilter != nil {
                    Tool("line.3.horizontal.decrease.circle.fill","清除筛选，查看全部待办") { board.listFilter = nil }
                }
                Tool("plus","快速添加") { board.show(add:true) }
                Tool("arrow.down.right.and.arrow.up.left","收起为统计浮窗") { board.resize(.summary) }
                Tool("arrow.up.left.and.arrow.down.right","展开完整看板") { board.resize(.full) }
                Tool("xmark","隐藏到菜单栏") { board.window?.orderOut(nil) }
            }.padding(.horizontal,6)
            ScrollView {
                LazyVStack(spacing:5) {
                    if tasks.isEmpty, let filter = board.listFilter {
                        Button { board.listFilter = nil } label: {
                            Text("暂无\(filter.name)任务 · 查看全部待办").font(.callout)
                                .frame(maxWidth:.infinity).frame(height:46).frost(17)
                        }.buttonStyle(.plain)
                    } else if tasks.isEmpty {
                        Button { board.show(add:true) } label: {
                            Label("记一件事",systemImage:"plus").frame(maxWidth:.infinity).frame(height:46).frost(17)
                        }.buttonStyle(.plain)
                    }
                    ForEach(tasks) { task in miniRow(task) }
                }
            }.scrollBounceBehavior(.basedOnSize).id(board.listFilter)
            .frame(maxHeight:CGFloat(max(1,min(tasks.count,5)) * 51 - 5))
            compactMessage
        }.padding(10)
    }
    @ViewBuilder var compactMessage: some View {
        if !board.error.isEmpty {
            Text(board.error).font(.caption).lineLimit(1).minimumScaleFactor(0.8).help(board.error)
                .frame(height:22)
        } else if !board.undoText.isEmpty {
            HStack {
                Text(board.undoText).lineLimit(1)
                Spacer()
                Button("撤销",action:board.undo).buttonStyle(.plain)
            }.font(.caption).padding(.horizontal,8).frame(height:22)
        }
    }
    func counter(_ group: TaskGroup, count: Int) -> some View {
        Button { board.resize(.list,filter:group) } label: {
            VStack(spacing:1) {
                HStack(spacing:5) {
                    Circle().fill(group.tint).frame(width:9,height:9)
                        .overlay(Circle().strokeBorder(.white.opacity(0.32),lineWidth:0.6))
                    Text(String(count)).font(.system(size:17,weight:.bold,design:.rounded))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                }
                Text(group.name).font(.system(size:10,weight:.medium)).foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1).minimumScaleFactor(0.85)
            }.frame(width:group == .regular ? 62 : 45,height:42).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(group.name) \(count) 项")
            .help("查看\(group.name)任务")
    }
    var summary: some View {
        let counts = board.data.counts
        return VStack(spacing:0) {
            HStack(spacing:2) {
                Image(systemName:"line.3.horizontal")
                    .font(.system(size:11,weight:.semibold)).foregroundStyle(.white.opacity(0.8))
                    .frame(width:22,height:36).overlay { DragHandle() }.help("拖动浮窗")
                ForEach(TaskGroup.allCases,id:\.self) { group in
                    counter(group,count:counts[group,default:0])
                }
                Spacer(minLength:0)
                Tool("plus","快速添加") { board.show(add:true) }
                Tool("arrow.up.left.and.arrow.down.right","展开任务列表") { board.resize(.list) }
                    .frame(width:30,height:30).background(.white.opacity(0.16),in:Circle())
            }.padding(.horizontal,10).frame(height:54)
            compactMessage.padding(.horizontal,15).padding(.bottom,4)
        }
    }
    var body: some View {
        GeometryReader { area in
            contents.frame(width:area.size.width,height:area.size.height,alignment:.top)
        }
        .task(id:board.preferredSize) {
            await Task.yield()
            if !Task.isCancelled { board.fitWindow() }
        }
    }
    var contents: some View {
        Group {
            if let task = board.editing {
                TaskEditor(board:board,item:task).id(task.id)
            } else if board.mode == .summary {
                summary
            } else if board.mode == .list {
                mini
            } else {
                VStack(spacing:10) {
                    header
                    if let task = warning { alert(task) }
                    focusCard
                    composer
                    list
                    if !board.error.isEmpty {
                        Text(board.error).foregroundStyle(.red)
                    } else if !board.undoText.isEmpty {
                        HStack { Text(board.undoText); Spacer(); Button("撤销",action:board.undo).foregroundStyle(accent) }
                            .buttonStyle(.plain).font(.callout)
                    } else {
                        HStack {
                            Text(board.shortcut ? "⌃⌥N  快速记录" : "菜单栏可快速记录")
                            Spacer()
                            Text("点标题编辑或设置提醒")
                        }.font(.caption).foregroundStyle(.white).shadow(color:.black.opacity(0.32),radius:1,y:0.5)
                    }
                }.padding(14)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
            .opacity(board.picking || board.quickEntry ? 0 : 1)
            .allowsHitTesting(!board.picking)
            .accessibilityHidden(board.picking)
            .overlay { if board.picking { ChatPicker(board:board) } }
            .allowsHitTesting(!board.quickEntry)
            .accessibilityHidden(board.quickEntry)
            .overlay {
                if board.quickEntry {
                    VStack(spacing:14) {
                        HStack {
                            Text("快速记录").font(.headline).frame(maxWidth:.infinity,alignment:.leading).overlay { DragHandle() }
                            Button("返回") { board.quickEntry = false }
                        }
                        composer
                        if !board.error.isEmpty { Text(board.error) }
                    }.padding(18).background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
                        .padding(12).onAppear { typing = true }
                }
            }
            .foregroundStyle(.white)
            .environment(\.colorScheme,.dark)
            .background {
                let strong = board.mode != .full || board.editing != nil || board.picking
                let shade = board.isKey ? (strong ? 0.56 : 0.47) : (strong ? 0.35 : 0.23)
                LinearGradient(colors:[Color(red:0.06,green:0.09,blue:0.12).opacity(shade),
                                       Color(red:0.08,green:0.1,blue:0.12).opacity(shade - 0.05)],
                               startPoint:.topLeading,endPoint:.bottomTrailing)
                    .animation(.easeInOut(duration:0.16),value:board.isKey)
            }
            .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
            .overlay { RoundedRectangle(cornerRadius:26,style:.continuous).strokeBorder(.white.opacity(0.38),lineWidth:1).allowsHitTesting(false) }
            .tint(accent)
    }
}
