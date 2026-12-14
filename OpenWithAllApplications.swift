import AppKit
import ApplicationServices
import Foundation

// No polling. Finder window events trigger a bounded series of attempts.
// Workspace launch/termination notifications reconnect the Finder observer.
func log(_ message: String) {
    let now = Date()
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "Europe/Madrid")!
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    let offset = formatter.timeZone.secondsFromGMT(for: now) / 3600
    print("\(formatter.string(from: now)) GMT\(offset >= 0 ? "+" : "")\(offset) | \(message)")
    fflush(stdout)
}

func attr(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func text(_ element: AXUIElement, _ name: String) -> String {
    attr(element, name) as? String ?? ""
}

func walk(_ element: AXUIElement, _ depth: Int = 0) -> [AXUIElement] {
    guard depth < 8 else { return [element] }
    if ["AXTable", "AXOutline", "AXRow", "AXBrowser"].contains(text(element, "AXRole")) { return [element] }
    return [element] + (attr(element, "AXChildren") as? [AXUIElement] ?? []).flatMap { walk($0, depth + 1) }
}

func matchingPopup() -> AXUIElement? {
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return nil }
    let services = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.appkit.xpc.openAndSavePanelService").filter {
        $0.localizedName == "Open and Save Panel Service (Finder)"
    }
    guard services.count == 1, let service = services.first else { return nil }
    let app = AXUIElementCreateApplication(service.processIdentifier)
    guard text(app, "AXTitle") == "Finder", let window = attr(app, "AXFocusedWindow"), CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
    let elements = walk(window as! AXUIElement)
    guard elements.contains(where: { text($0, "AXRole") == "AXStaticText" && text($0, "AXValue").hasPrefix("Choose an application to open") }),
          elements.contains(where: { text($0, "AXRole") == "AXStaticText" && text($0, "AXValue") == "Enable:" }),
          elements.contains(where: { text($0, "AXRole") == "AXCheckBox" && text($0, "AXTitle") == "Always Open With" }) else { return nil }
    let candidates = elements.filter { text($0, "AXRole") == "AXPopUpButton" && text($0, "AXValue") == "Recommended Applications" }
    return candidates.count == 1 ? candidates.first : nil
}

func changeSelection(_ popup: AXUIElement) {
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return }
    log("Dialogo identificado")
    let opened = AXUIElementPerformAction(popup, kAXPressAction as CFString)
    guard opened == .success else { log("ERROR AXPress desplegable: \(opened.rawValue)"); return }
    for _ in 0..<10 {
        Thread.sleep(forTimeInterval: 0.2)
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { log("Interrumpido: cambio de foco"); return }
        let items = walk(popup).filter { text($0, "AXRole") == "AXMenuItem" && text($0, "AXTitle") == "All Applications" }
        if items.count == 1, let item = items.first {
            let result = AXUIElementPerformAction(item, kAXPressAction as CFString)
            Thread.sleep(forTimeInterval: 0.5)
            let final = text(popup, "AXValue")
            log(result == .success && final == "All Applications" ? "EXITO: All Applications" : "ERROR: AXPress \(result.rawValue), valor final: \(final)")
            return
        }
    }
    log("ERROR: opcion no localizada; el menu puede quedar abierto")
}

final class Monitor {
    private var observer: AXObserver?
    private var finderPID: pid_t?
    private var pending: Timer?
    private var tokens: [NSObjectProtocol] = []
    private var attempts = 0

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.bundleIdentifier == "com.apple.finder" else { return }
                self?.connect()
            })
        }
        connect()
    }

    func connect() {
        let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first { !$0.isTerminated }
        if let finder = finder, finder.processIdentifier == finderPID, observer != nil { return }
        pending?.invalidate()
        pending = nil
        if let old = observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(old), .commonModes)
        }
        observer = nil
        finderPID = nil
        guard let finder = finder else { log("Esperando a Finder"); return }
        var newObserver: AXObserver?
        let result = AXObserverCreate(finder.processIdentifier, { _, _, _, context in
            guard let context = context else { return }
            Unmanaged<Monitor>.fromOpaque(context).takeUnretainedValue().windowEvent()
        }, &newObserver)
        guard result == .success, let newObserver = newObserver else { log("ERROR AXObserver: \(result.rawValue)"); return }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        let status = AXObserverAddNotification(newObserver, app, "AXWindowCreated" as CFString, Unmanaged.passUnretained(self).toOpaque())
        guard status == .success else { log("ERROR registro: \(status.rawValue)"); return }
        observer = newObserver
        finderPID = finder.processIdentifier
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(newObserver), .commonModes)
        log("ESCUCHANDO Finder PID \(finder.processIdentifier)")
    }

    func windowEvent() {
        pending?.invalidate()
        attempts = 0
        schedule(after: 0.8)
    }

    private func schedule(after delay: TimeInterval) {
        pending = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.pending = nil
            self.attempts += 1
            if let popup = matchingPopup() {
                changeSelection(popup)
            } else if self.attempts < 3 {
                self.schedule(after: 0.4)
            }
        }
    }
}

log("Inicio OpenWithAllApplications")
guard AXIsProcessTrusted() else {
    log("ERROR: ejecutable sin permiso de accesibilidad")
    exit(0)
}
let monitor = Monitor()
monitor.start()
withExtendedLifetime(monitor) { RunLoop.main.run() }
