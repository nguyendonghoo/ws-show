import Foundation

// WS Show MCP server (stdio, JSON-RPC 2.0, one message per line).
// Lets an agent build a show: import media, write the script (cues, loops, audio, music lanes), check it.
// The WS Show app reloads show.json by itself when it changes.

let serverVersion = "1.0.0"

func out(_ obj: [String: Any]) {
    var o = obj; o["jsonrpc"] = "2.0"
    if let d = try? JSONSerialization.data(withJSONObject: o, options: [.withoutEscapingSlashes]) {
        FileHandle.standardOutput.write(d); FileHandle.standardOutput.write("\n".data(using: .utf8)!)
    }
}

struct ToolError: Error { let message: String }

func jsonText(_ v: Any) -> String {
    let d = (try? JSONSerialization.data(withJSONObject: v, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
    return String(data: d, encoding: .utf8) ?? ""
}
func encodeText<T: Encodable>(_ v: T) -> String {
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return String(data: (try? e.encode(v)) ?? Data(), encoding: .utf8) ?? ""
}

func path(_ s: String) -> URL { URL(fileURLWithPath: (s as NSString).expandingTildeInPath).standardizedFileURL }

func openStore(_ args: [String: Any]) throws -> (ShowStore, Show) {
    guard let p = args["show"] as? String else { throw ToolError(message: "missing \"show\" (path to the .wsshow folder)") }
    let store = ShowStore(folder: path(p))
    guard FileManager.default.fileExists(atPath: store.showURL.path) else { throw ToolError(message: "no show at \(p) — use create_show first") }
    try store.ensureDirs()
    return (store, try store.load())
}

func mediaList(_ show: Show) -> [[String: Any]] {
    show.media.map { m in
        var d: [String: Any] = ["name": m.name, "kind": m.kind.rawValue, "file": (m.path as NSString).lastPathComponent, "id": m.id.uuidString]
        if let du = m.duration { d["seconds"] = (du * 10).rounded() / 10 }
        if m.linked { d["linked"] = true }
        return d
    }
}

// MARK: tools

let scriptSchemaHelp = """
script = {"tabs":[{"name":"Lễ chính","sections":[{"name":"Đón khách",
  "cues":[{"media":["clip1","clip2"],"mode":"loop"},
          {"media":[{"name":"clip5","volume":0.6,"muted":false}],"mode":"once","endAction":"next","transition":"crossfade","transitionSeconds":1,"music":"lower"},
          {"media":["slide1","slide2"],"mode":"hold"}],
  "music":{"tracks":["nhac-nen"],"mode":"loop","volume":0.5,"muted":false,"autoStart":true,"stopOnEnter":false}}]}]}
Rules: a cue is one media (single) or several (a group that plays in sequence; loop groups loop seamlessly). A cue is all videos or all images; audio files only go in a section's "music".
mode: loop | once | hold (hold = images only, operator steps with GO — use for Q&A / quiz / slides). Defaults: single video once, images/groups loop.
endAction (when a once-cue ends): next | returnToLoop | holdLastFrame (default) | black | logo.
transition: cut | crossfade (default) | fadeThroughBlack; transitionSeconds 0–10 (default 1).
music (what the section's background music does while this cue is on): keep (default) | lower | off.
imageSeconds: seconds per image in an auto-advancing image group (default 5).
volume 0–1 per cell (video's own sound), muted true/false. emergency:true marks the one backup background cue.
Section "music": tracks play in order; mode once|loop; autoStart = starts when the section starts; stopOnEnter = entering this section stops any music.
Media are matched by name, file name or id (see get_show).
"""

let tools: [[String: Any]] = [
    ["name": "create_show",
     "description": "Create a new empty show folder (<name>.wsshow) inside a parent folder. Returns its path.",
     "inputSchema": ["type": "object", "properties": [
        "parent": ["type": "string", "description": "Folder to create the show in"],
        "name": ["type": "string", "description": "Show name, e.g. \"Gala 2027\""]], "required": ["parent", "name"]]],
    ["name": "get_show",
     "description": "Read a show: its media library (names, kinds, durations) and the current script in the same format set_script takes. Call this first.",
     "inputSchema": ["type": "object", "properties": ["show": ["type": "string", "description": "Path to the .wsshow folder"]], "required": ["show"]]],
    ["name": "import_media",
     "description": "Import video (mp4/mov/m4v), image (jpg/png/heic) and audio (mp3/m4a/aac/wav/aiff) files into the show. Folders are scanned (not recursive). Files are copied into the show unless link=true. Media with the same file name already in the show are skipped. Returns the library.",
     "inputSchema": ["type": "object", "properties": [
        "show": ["type": "string"],
        "paths": ["type": "array", "items": ["type": "string"], "description": "Files and/or folders"],
        "link": ["type": "boolean", "description": "Link instead of copy (default false = copy, safer)"],
        "prefix": ["type": "string", "description": "Added in front of every imported name, e.g. \"game2-\". Use it when two folders contain the same file names."]], "required": ["show", "paths"]]],
    ["name": "import_pdf",
     "description": "Split a PDF into page images and add them as a new section holding one hold-mode image group (operator steps page by page with GO). Good for quiz / Q&A / slides.",
     "inputSchema": ["type": "object", "properties": [
        "show": ["type": "string"], "file": ["type": "string"],
        "tab": ["type": "string", "description": "Tab name to add the section to (created if missing)"],
        "section": ["type": "string", "description": "Section name (default: PDF file name)"]], "required": ["show", "file", "tab"]]],
    ["name": "set_script",
     "description": "Write the script. mode \"replace\" (default) replaces all tabs; \"append\" adds sections to tabs with the same name and adds new tabs. Validates everything first; on any error nothing is written and every problem is listed.\n" + scriptSchemaHelp,
     "inputSchema": ["type": "object", "properties": [
        "show": ["type": "string"],
        "script": ["type": "object", "description": "See tool description"],
        "mode": ["type": "string", "enum": ["replace", "append"]]], "required": ["show", "script"]]],
    ["name": "remove_media",
     "description": "Delete media from the show (and every cue/music track that uses it). Copied files are deleted from the show folder.",
     "inputSchema": ["type": "object", "properties": [
        "show": ["type": "string"], "names": ["type": "array", "items": ["type": "string"]]], "required": ["show", "names"]]],
    ["name": "rename_media",
     "description": "Give media short, readable names (shown on every cell for the operator), e.g. {\"gift-of-music-tiet-muc_03-hai-lam\": \"TM 03 · Hải Lâm\"}. The script keeps working (cues point to media by id).",
     "inputSchema": ["type": "object", "properties": [
        "show": ["type": "string"], "renames": ["type": "object", "description": "old name → new name"]], "required": ["show", "renames"]]],
    ["name": "check_show",
     "description": "Check the show for problems: missing files, empty sections, unused media, once-cues with nothing after them. Run after set_script.",
     "inputSchema": ["type": "object", "properties": ["show": ["type": "string"]], "required": ["show"]]],
]

func call(_ name: String, _ a: [String: Any]) async throws -> String {
    switch name {
    case "create_show":
        guard let parent = a["parent"] as? String, let n = a["name"] as? String, !n.isEmpty else { throw ToolError(message: "parent and name are required") }
        let store = try ShowStore.create(named: n, in: path(parent))
        let s = Show(name: n)
        try store.save(s)
        return jsonText(["show": store.folder.path, "next": "import_media, then set_script"])

    case "get_show":
        let (store, show) = try openStore(a)
        let spec = try JSONSerialization.jsonObject(with: JSONEncoder().encode(scriptSpec(from: show)))
        return jsonText(["show": store.folder.path, "name": show.name, "media": mediaList(show), "script": spec])

    case "import_media":
        var (store, show) = try openStore(a)
        guard let paths = a["paths"] as? [String], !paths.isEmpty else { throw ToolError(message: "paths is required") }
        var files: [URL] = []; var skipped: [String] = []
        for p in paths {
            let u = path(p); var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir) else { throw ToolError(message: "not found: \(p)") }
            if isDir.boolValue {
                let list = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? []
                for f in list.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
                    if Importer.kind(of: f) != nil { files.append(f) } else if !f.lastPathComponent.hasPrefix(".") { skipped.append(f.lastPathComponent) }
                }
            } else if Importer.kind(of: u) != nil { files.append(u) }
            else { skipped.append(u.lastPathComponent) }
        }
        let prefix = a["prefix"] as? String ?? ""
        func finalName(_ u: URL) -> String { (prefix + u.deletingPathExtension().lastPathComponent).lowercased() }
        var seen: [String: String] = [:]
        for f in files {
            if let other = seen[finalName(f)] { throw ToolError(message: "two files would get the same name \"\(finalName(f))\": \(other) and \(f.path). Import them in separate calls with different \"prefix\" values.") }
            seen[finalName(f)] = f.path
        }
        let existing = Set(show.media.map { $0.name.lowercased() })
        let dupes = files.filter { existing.contains(finalName($0)) }
        files.removeAll { existing.contains(finalName($0)) }
        var items = try await Importer(store: store).importFiles(files, link: (a["link"] as? Bool) ?? false)
        for i in items.indices { items[i].name = prefix + items[i].name }
        show.media += items
        try store.save(show)
        return jsonText(["imported": items.map(\.name), "alreadyInShow": dupes.map(\.lastPathComponent),
                         "skippedUnsupported": skipped, "media": mediaList(show)])

    case "import_pdf":
        var (store, show) = try openStore(a)
        guard let f = a["file"] as? String, let tabName = a["tab"] as? String else { throw ToolError(message: "file and tab are required") }
        var (items, section) = try Importer(store: store).importPDF(path(f), targetSize: CGSize(width: 1920, height: 1080), show: show)
        if let n = a["section"] as? String, !n.isEmpty { section.name = n }
        show.media += items
        if let i = show.tabs.firstIndex(where: { $0.name == tabName }) { show.tabs[i].sections.append(section) }
        else { show.tabs.append(ScriptTab(id: UUID(), name: tabName, sections: [section])) }
        try store.save(show)
        return jsonText(["section": section.name, "pages": items.map(\.name)])

    case "set_script":
        var (store, show) = try openStore(a)
        guard let raw = a["script"] else { throw ToolError(message: "script is required") }
        let data = try JSONSerialization.data(withJSONObject: raw)
        let spec: ScriptSpec
        do { spec = try JSONDecoder().decode(ScriptSpec.self, from: data) }
        catch { throw ToolError(message: "script does not match the format: \(error)\n\n" + scriptSchemaHelp) }
        do { show = try applyScript(spec, to: show, replace: (a["mode"] as? String ?? "replace") != "append") }
        catch let e as EditError { throw ToolError(message: "Nothing was written. Fix these:\n" + e.message) }
        try store.save(show)
        let cues = show.tabs.reduce(0) { $0 + $1.sections.reduce(0) { $0 + $1.blocks.count } }
        return jsonText(["saved": true, "tabs": show.tabs.map(\.name), "cues": cues, "problems": lint(show, store)])

    case "remove_media":
        var (store, show) = try openStore(a)
        guard let names = a["names"] as? [String] else { throw ToolError(message: "names is required") }
        var removed: [String] = []
        for n in names {
            guard let m = findMedia(n, in: show) else { throw ToolError(message: "unknown media \"\(n)\"") }
            show = removeMedia(m.id, from: show)
            if !m.linked { try? FileManager.default.removeItem(at: store.url(for: m)) }
            try? FileManager.default.removeItem(at: store.thumbsDir.appendingPathComponent("\(m.id).jpg"))
            removed.append(m.name)
        }
        try store.save(show)
        return jsonText(["removed": removed])

    case "rename_media":
        var (store, show) = try openStore(a)
        guard let r = a["renames"] as? [String: String] else { throw ToolError(message: "renames must be an object old → new") }
        var errs: [String] = []
        for (old, new) in r {
            guard let m = findMedia(old, in: show), let i = show.media.firstIndex(where: { $0.id == m.id }) else { errs.append("unknown media \"\(old)\""); continue }
            let n = new.trimmingCharacters(in: .whitespaces)
            if n.isEmpty { errs.append("empty new name for \"\(old)\""); continue }
            show.media[i].name = n
        }
        let lower = show.media.map { $0.name.lowercased() }
        for d in Set(lower) where lower.filter({ $0 == d }).count > 1 { errs.append("duplicate name after renaming: \"\(d)\"") }
        guard errs.isEmpty else { throw ToolError(message: "Nothing was renamed:\n" + errs.joined(separator: "\n")) }
        try store.save(show)
        return jsonText(["renamed": r.count])

    case "check_show":
        let (store, show) = try openStore(a)
        let p = lint(show, store)
        return jsonText(["ok": p.isEmpty, "problems": p])

    default:
        throw ToolError(message: "unknown tool \(name)")
    }
}

func lint(_ show: Show, _ store: ShowStore) -> [String] {
    var p: [String] = []
    for m in show.media where !FileManager.default.fileExists(atPath: store.url(for: m).path) { p.append("missing file: \(m.name)") }
    var used = Set<UUID>()
    for t in show.tabs {
        if t.sections.isEmpty { p.append("tab \"\(t.name)\" is empty") }
        for (si, s) in t.sections.enumerated() {
            if s.blocks.isEmpty && s.music == nil { p.append("\(t.name) › \(s.name): empty section") }
            for b in s.blocks { b.cells.forEach { used.insert($0.media) } }
            s.music?.tracks.forEach { used.insert($0) }
            if let lane = s.music, lane.tracks.isEmpty, !lane.stopOnEnter { p.append("\(t.name) › \(s.name): music has no tracks") }
            let isLastSection = si == t.sections.count - 1
            if isLastSection, let last = s.blocks.last, last.settings.playMode == .once, last.settings.endAction == .next {
                p.append("\(t.name) › \(s.name): last cue ends with \"next\" but nothing follows")
            }
        }
    }
    for m in show.media where !used.contains(m.id) { p.append("not used in the script: \(m.name)") }
    return p
}

// MARK: JSON-RPC loop

@main
struct WSShowMCP {
    static func main() async {
        while let line = readLine(strippingNewline: true) {
            guard !line.isEmpty, let msg = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any] else { continue }
            let id = msg["id"]
            let method = msg["method"] as? String ?? ""
            let params = msg["params"] as? [String: Any] ?? [:]
            guard let id else { continue }          // notification
            switch method {
            case "initialize":
                out(["id": id, "result": [
                    "protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                    "capabilities": ["tools": [:]],
                    "serverInfo": ["name": "wsshow", "version": serverVersion],
                    "instructions": "Builds WS Show event-video shows. Flow: create_show (or use an existing .wsshow path) → import_media (videos, images, music) → get_show to see media names → set_script → check_show. The WS Show app picks up changes by itself."]])
            case "ping":
                out(["id": id, "result": [:]])
            case "tools/list":
                out(["id": id, "result": ["tools": tools]])
            case "tools/call":
                let name = params["name"] as? String ?? ""
                let args = params["arguments"] as? [String: Any] ?? [:]
                do {
                    let text = try await call(name, args)
                    out(["id": id, "result": ["content": [["type": "text", "text": text]]]])
                } catch let e as ToolError {
                    out(["id": id, "result": ["content": [["type": "text", "text": e.message]], "isError": true]])
                } catch {
                    out(["id": id, "result": ["content": [["type": "text", "text": "\(error)"]], "isError": true]])
                }
            default:
                out(["id": id, "error": ["code": -32601, "message": "method not found: \(method)"]])
            }
        }
    }
}
