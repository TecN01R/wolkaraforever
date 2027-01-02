// The JIT helper's work: connect back to the app, then enable JIT for the app's process with
// StikJIT (device reachability, developer disk image, universal script). StikJIT's calls are
// synchronous and blocking, so they run in order on one serial queue, as its guide requires.
import Foundation
import StikJIT

// Visible in the device's system log (process WolkaraJITHelper); never pairing data.
private func helperLog(_ message: String) { NSLog("WolkaraJITHelper: %@", message) }

/// The pairing file's copies on disk. Leaving the process skips every `defer`, so they are also removed before that,
/// and when a request arrives, for a helper that iOS ended.
private enum PairingCopies {
    static func newURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("pairing-\(UUID().uuidString).plist")
    }
    static func removeAll() {
        let folder = FileManager.default.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix("pairing-") && file.pathExtension == "plist" {
            do { try FileManager.default.removeItem(at: file) } catch {
                helperLog("a pairing copy could not be removed: \(error.localizedDescription)")
            }
        }
    }
}

/// The extension's principal class: receives the app's XPC endpoint and serves one worker.
@objc(WKJITRequestHandler)
final class JITRequestHandler: NSObject, NSExtensionRequestHandling {
    // The connections this process serves; kept alive for the life of the helper.
    private static var connections: [NSXPCConnection] = []

    func beginRequest(with context: NSExtensionContext) {
        helperLog("request received with \(context.inputItems.count) item(s)")
        // Same string as WK_JIT_ENDPOINT_KEY in WKJITProtocol.h.
        guard let item = context.inputItems.first as? NSExtensionItem,
              let endpoint = item.userInfo?["WKJITEndpoint"] as? NSXPCListenerEndpoint else {
            helperLog("the request carried no endpoint; cancelling")
            context.cancelRequest(withError: NSError(domain: "WolkaraForever.JIT", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The JIT request carried no endpoint.",
            ]))
            return
        }
        let connection = NSXPCConnection(listenerEndpoint: endpoint)
        connection.remoteObjectInterface = NSXPCInterface(with: WKJITHostEvents.self)
        connection.exportedInterface = NSXPCInterface(with: WKJITWorker.self)
        connection.exportedObject = JITWorker(connection: connection)
        // The app ended the request or went away: nothing is left to do in this process.
        connection.invalidationHandler = {
            PairingCopies.removeAll()
            exit(0)
        }
        connection.resume()
        Self.connections.append(connection)
        // The app's listener hears of this connection only when a message arrives on it.
        let host = connection.remoteObjectProxyWithErrorHandler { error in
            helperLog("could not reach the app: \(error.localizedDescription)")
        } as? WKJITHostEvents
        host?.helperReady()
        helperLog("connected back to the app")
    }
}

final class JITWorker: NSObject, WKJITWorker {
    private let queue = DispatchQueue(label: "wolkaraforever.jit.helper")
    private weak var connection: NSXPCConnection?

    init(connection: NSXPCConnection) {
        self.connection = connection
    }

    private var host: WKJITHostEvents? {
        connection?.remoteObjectProxyWithErrorHandler { _ in } as? WKJITHostEvents
    }

    func enableJIT(forProcess pid: Int32, pairingFile: Data, reply: @escaping (String?) -> Void) {
        helperLog("enable JIT requested for pid \(pid)")
        queue.async { [self] in
            let fileManager = FileManager.default
            // The pairing file exists on disk only for the length of this call.
            PairingCopies.removeAll()
            let pairingURL = PairingCopies.newURL()
            do {
                try pairingFile.write(to: pairingURL, options: [.atomic, .completeFileProtection])
                defer { try? fileManager.removeItem(at: pairingURL) }
                // The developer disk image cache: this helper's own Library, kept across launches.
                let cache = fileManager.urls(for: .libraryDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("StikJIT", isDirectory: true)
                try fileManager.createDirectory(at: cache, withIntermediateDirectories: true)
                try StikJIT.enableJIT(
                    targetPID: pid,
                    pairingFile: pairingURL,
                    ddiPaths: DDIPaths.default(in: cache),
                    script: .universal,
                    preparationProgress: { [weak self] stage in self?.host?.jitStage(Self.describe(stage)) },
                    progress: { [weak self] line in self?.host?.jitLog(line) }
                )
                helperLog("JIT script finished")
                reply(nil)
            } catch {
                helperLog("failed: \(error.localizedDescription)")
                reply(error.localizedDescription)
            }
        }
    }

    private static func describe(_ stage: StikJIT.PreparationStage) -> String {
        switch stage {
        case .checkingReachability: return "Reaching the device through LocalDevVPN"
        case .checkingDDI: return "Checking the developer disk image"
        case .downloadingDDI(let fraction, let status):
            return "Downloading the developer disk image \(Int(fraction * 100)) % \(status)"
        case .mountingDDI(let fraction): return "Mounting the developer disk image \(Int(fraction * 100)) %"
        case .verifyingDDI: return "Verifying the developer disk image"
        case .ready: return "Attaching to the app"
        @unknown default: return "Preparing the device"
        }
    }
}
