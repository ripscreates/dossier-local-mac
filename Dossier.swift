import Cocoa
import UniformTypeIdentifiers

final class LocalApp: NSObject, NSApplicationDelegate {
    let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Dossier Local")
    let child = Process()
    let output = Pipe(), input = Pipe()
    var queued = Data()
    var started = false, quitting = false
    var window: NSWindow!
    let status = NSTextField(labelWithString: "Starting Dossier Local…")
    func item(_ menu:NSMenu,_ title:String,_ action:Selector,_ key:String="") {
        let i = menu.addItem(withTitle:title,action:action,keyEquivalent:key)
        i.target = self
    }
    func applicationDidFinishLaunching(_ note: Notification) {
        umask(0o077)
        let bar = NSMenu(), menu = NSMenu(title:"Dossier Local")
        let appItem = NSMenuItem()
        bar.addItem(appItem)
        appItem.submenu = menu
        item(menu,"Open Dossier",#selector(showBrowser),"o")
        item(menu,"Choose Local Model…",#selector(pickModel))
        item(menu,"Show Data Folder",#selector(revealData))
        menu.addItem(.separator())
        item(menu,"Quit Dossier Local",#selector(quit),"q")
        NSApp.mainMenu = bar
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:390,height:105),styleMask:[.titled],backing:.buffered,defer:false)
        window.title = "Dossier Local"
        let spinner = NSProgressIndicator()
        spinner.style = .spinning
        spinner.frame = NSRect(x:24,y:38,width:30,height:30)
        spinner.startAnimation(nil)
        status.frame = NSRect(x:68,y:55,width:310,height:22)
        status.font = .boldSystemFont(ofSize:14)
        let subtitle = NSTextField(labelWithString:"Your browser will open when ready.")
        subtitle.frame = NSRect(x:68,y:30,width:310,height:20)
        subtitle.textColor = .secondaryLabelColor
        for view in [spinner,status,subtitle] { window.contentView?.addSubview(view) }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        if !FileManager.default.fileExists(atPath: config.path) {
            pickModel()
        }
        child.executableURL = root.appendingPathComponent("node")
        child.currentDirectoryURL = root
        child.arguments = [root.appendingPathComponent("launcher.mjs").path]
        child.environment = ["HOME":NSHomeDirectory(),"TMPDIR":NSTemporaryDirectory(),"PATH":"/usr/bin:/bin:/usr/sbin:/sbin"]
        child.standardInput = input
        child.standardOutput = output
        let logfile = root.appendingPathComponent("startup.log")
        FileManager.default.createFile(atPath: logfile.path, contents:nil,attributes:[.posixPermissions:0o600])
        child.standardError = (try? FileHandle(forWritingTo:logfile)) ?? FileHandle.nullDevice
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { self?.receive(data) }
        }
        child.terminationHandler = { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {
                guard let self, !self.quitting else {return}
                self.problem("Dossier stopped unexpectedly. Open startup.log in the Dossier Local support folder for details.",true)
            }
        }
        do {try child.run()} catch {problem(error.localizedDescription,true)}
    }
    func problem(_ msg:String,_ fatal:Bool) {
        if fatal {quitting = true}
        let dialog = NSAlert()
        dialog.messageText = fatal ? "Dossier couldn’t start" : "Dossier Local"
        dialog.informativeText = msg
        dialog.addButton(withTitle:"OK")
        if fatal {dialog.addButton(withTitle:"Show Support Folder")}
        if dialog.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.open(root) }
        if fatal {NSApp.terminate(nil)}
    }
    func receive(_ data:Data) {
        queued.append(data)
        while let n = queued.firstIndex(of:10) {
            let line = String(decoding:queued[..<n],as:UTF8.self)
            queued.removeSubrange(...n)
            if line.hasPrefix("open http://127.0.0.1:43731/api/desktop/browser-sign-in?code="), let url = URL(string:String(line.dropFirst(5))) {
                started=true
                window.orderOut(nil)
                if !NSWorkspace.shared.open(url) {problem("Choose a default web browser, then open Dossier Local again.",false)}
            } else if line.hasPrefix("warn ") {problem(String(line.dropFirst(5)),false)}
              else if line.hasPrefix("error ") {problem(String(line.dropFirst(6)),true)}
        }
    }
    private var config: URL { root.appendingPathComponent("Data/model.json") }

    private func saveModel(_ url: URL?) throws {
        let value: Any = url.map { $0.path as Any } ?? NSNull()
        let data = try JSONSerialization.data(withJSONObject: ["path": value])
        try data.write(to: config, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: config.path)
    }

    @objc func pickModel() {
        NSApp.activate(ignoringOtherApps: true)
        let firstRun = !FileManager.default.fileExists(atPath: config.path)
        let stored = try? Data(contentsOf: config)
        let settings = stored.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let previous = settings?["path"] as? String
        let alert = NSAlert()
        alert.messageText = "Choose a local AI model"
        let hint = "Use a GGUF chat model that fits in memory. The file stays in place. You can change it from the Dock menu."
        if let path = previous {
            alert.informativeText = "Saved model\n" + path + "\n\n" + hint
        } else {
            alert.informativeText = hint + " You can also edit your profile and track applications without AI."
        }
        alert.addButton(withTitle: "Choose GGUF…")
        alert.addButton(withTitle: "Use Without AI")
        if !firstRun { alert.addButton(withTitle: "Cancel") }
        let choice = alert.runModal()
        var selected: URL?
        if choice == .alertFirstButtonReturn {
            let panel = NSOpenPanel()
            panel.title = "Select a local GGUF chat model"
            panel.prompt = "Use Model"
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.showsHiddenFiles = true
            if let type = UTType(filenameExtension: "gguf") { panel.allowedContentTypes = [type] }
            if let path = previous { panel.directoryURL = URL(fileURLWithPath: path).deletingLastPathComponent() }
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do {
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                guard url.pathExtension.lowercased() == "gguf",
                      !url.lastPathComponent.lowercased().hasPrefix("mmproj"),
                      try handle.read(upToCount: 4) == Data("GGUF".utf8) else {
                    problem("Choose the main GGUF model file. The previous selection is unchanged.", false)
                    return
                }
            } catch { problem(error.localizedDescription, false); return }
            selected = url
        } else if choice != .alertSecondButtonReturn { return }
        do { try saveModel(selected) }
        catch { problem(error.localizedDescription, false); return }
        if child.isRunning {
            let notice = NSAlert()
            notice.messageText = "Model preference saved"
            notice.informativeText = "The change takes effect next time you open Dossier Local. Finish any active tasks before quitting."
            notice.addButton(withTitle: "Keep Running")
            notice.addButton(withTitle: "Quit Now")
            if notice.runModal() == .alertSecondButtonReturn { quit() }
        }
    }

    @objc func showBrowser() {
        if started && child.isRunning {try? input.fileHandleForWriting.write(contentsOf:Data("open\n".utf8))}
        else {window.makeKeyAndOrderFront(nil)}
    }
    @objc func quit() {NSApp.terminate(nil)}
    @objc func revealData() {NSWorkspace.shared.open(root.appendingPathComponent("Data"))}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        showBrowser()
        return false
    }
    func applicationDockMenu(_ sender:NSApplication) -> NSMenu? {
        let menu = NSMenu()
        item(menu,"Open Dossier",#selector(showBrowser))
        item(menu,"Choose Local Model…",#selector(pickModel))
        item(menu,"Show Data Folder",#selector(revealData))
        return menu
    }
    func applicationWillTerminate(_ note:Notification) {
        quitting=true
        if child.isRunning {
            try? input.fileHandleForWriting.close()
            for _ in 0..<60 {
                if !child.isRunning {break}
                Thread.sleep(forTimeInterval:0.1)
            }
            if child.isRunning {child.terminate()}
        }
    }
}
let app = NSApplication.shared
let client = LocalApp()
app.setActivationPolicy(.regular)
app.delegate = client
app.run()
