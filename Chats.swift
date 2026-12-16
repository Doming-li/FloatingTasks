import SwiftUI
import SQLite3

struct Chat: Identifiable, Sendable {
    let id: String
    let title: String
    let project: String
    let client: String
    let updated: Date
    var link: String { "codex://threads/" + id }

    static func recent() throws -> [Chat] {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let files = try FileManager.default.contentsOfDirectory(atPath:dir.path)
        guard let name = files.filter({ $0.range(of:"^state_[0-9]+[.]sqlite$",options:.regularExpression) != nil })
            .sorted(by: { $0.localizedStandardCompare($1) == .orderedDescending }).first else { throw CocoaError(.fileNoSuchFile) }
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(dir.appendingPathComponent(name).path,&db,SQLITE_OPEN_READONLY,nil) == SQLITE_OK else {
            throw CocoaError(.fileReadUnknown)
        }
        sqlite3_busy_timeout(db,1000)
        let query = """
            SELECT id,substr(coalesce(nullif(name,''),nullif(title,''),'未命名对话'),1,160),
                   cwd,originator,updated_at
            FROM threads WHERE archived=0 AND source='vscode'
            ORDER BY updated_at DESC
            """
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db,query,-1,&statement,nil) == SQLITE_OK else { throw CocoaError(.fileReadCorruptFile) }
        func string(_ index:Int32) -> String {
            guard let value = sqlite3_column_text(statement,index) else { return "" }
            return String(cString:value)
        }
        var result = [Chat]()
        while true {
            let rc = sqlite3_step(statement)
            if rc == SQLITE_DONE { return result }
            guard rc == SQLITE_ROW else { throw CocoaError(.fileReadUnknown) }
            guard UUID(uuidString:string(0)) != nil else { continue }
            let project = (string(2) as NSString).lastPathComponent
            let title = string(1).replacingOccurrences(of:"\n",with:" ")
            result.append(Chat(id:string(0),title:title,project:project,
                               client:string(3) == "codex_vscode" ? "VS Code" : "Codex",
                               updated:Date(timeIntervalSince1970:sqlite3_column_double(statement,4))))
        }
    }
}

func chatURL(_ raw:String) -> URL? {
    guard let url = URL(string:raw.trimmingCharacters(in:.whitespacesAndNewlines)),
          url.user == nil, url.password == nil, url.port == nil, let host = url.host?.lowercased() else { return nil }
    let parts = url.path.split(separator:"/")
    if url.scheme == "codex", host == "threads", parts.count == 1, UUID(uuidString:String(parts[0])) != nil {
        return URL(string:"codex://threads/" + parts[0])
    }
    if url.scheme == "https", ["chatgpt.com","chat.openai.com"].contains(host), parts.count >= 2,
       ["c","share"].contains(String(parts[parts.count-2])) { return url }
    return nil
}

struct ChatPicker: View {
    @ObservedObject var board: Board
    @State private var query = ""
    @State private var chats: [Chat] = []
    @State private var loading = true
    @State private var failed = false
    @FocusState private var searching: Bool
    var matches: [Chat] {
        chats.filter { query.isEmpty || [$0.project,$0.title,$0.client].joined(separator:" ").localizedCaseInsensitiveContains(query) }
    }
    func select(_ link:String, title:String, project:String?) {
        if var task = board.editing {
            task.link = link
            task.project = project
            board.editing = task
        } else if let existing = board.data.items.first(where: { $0.link == link && !$0.done }) {
            board.editing = existing
        } else {
            let draft = board.input.trimmingCharacters(in:.whitespacesAndNewlines)
            guard board.change("已从对话添加", { state in
                state.add(draft.isEmpty ? title : draft,urgent:board.draftUrgent)
                let i = state.items.count - 1
                state.items[i].link = link
                state.items[i].project = project
            }) else { return }
            board.history = false
            board.clearDraft()
        }
        board.picking = false
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(board.editing == nil ? "从对话添加任务" : "关联对话").font(.title3.bold())
                    .frame(maxWidth:.infinity,alignment:.leading).overlay { DragHandle() }
                Button("返回") { board.picking = false }.keyboardShortcut(.cancelAction)
            }
            if board.editing == nil {
                HStack {
                    Text("新任务优先级")
                    Spacer()
                    PriorityChoice(urgent:$board.draftUrgent)
                }
            }
            TextField("搜索项目、标题，或粘贴 ChatGPT 对话链接",text:$query).textFieldStyle(.roundedBorder).focused($searching)
            if let url = chatURL(query) {
                Button("关联这条对话") { select(url.absoluteString,title:"继续 ChatGPT 对话",project:nil) }.buttonStyle(.borderedProminent)
            } else if loading {
                ProgressView().controlSize(.small)
            } else if matches.isEmpty {
                Text(failed ? "暂时无法读取本地记录，可以粘贴对话链接。" : "没有匹配的对话").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:0) {
                        ForEach(matches) { chat in
                            Button { select(chat.link,title:chat.title,project:chat.project) } label: {
                                VStack(alignment:.leading,spacing:4) {
                                    Text(chat.title).lineLimit(2).multilineTextAlignment(.leading)
                                    HStack {
                                        Text(chat.project).lineLimit(1)
                                        Text(chat.client)
                                        Spacer()
                                        Text(chat.updated,style:.relative)
                                    }.font(.caption).foregroundStyle(.secondary)
                                }.padding(.vertical,8).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                            }.buttonStyle(.plain).help(chat.title)
                            Divider()
                        }
                    }
                }
            }
            Spacer(minLength:0)
            Text(board.error.isEmpty ? "仅查本机 Codex 历史。网页版请粘贴对话地址。" : board.error).font(.caption).foregroundStyle(.secondary)
        }.padding(16).task {
            searching = true
            do { chats = try await Task.detached { try Chat.recent() }.value }
            catch { failed = true }
            loading = false
        }
    }
}
