import Combine
import Foundation
import Network

final class WiFiTransferService: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var port: UInt16 = 8080
    @Published private(set) var pin: String = ""
    @Published private(set) var addressText: String = ""
    @Published private(set) var statusMessage: String = ""
    @Published private(set) var uploadedCount = 0

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "horizon.wifi.transfer")
    private weak var library: LibraryService?

    func start(library: LibraryService) {
        self.library = library
        if isRunning { return }
        uploadedCount = 0
        statusMessage = "Starting server..."
        pin = String(format: "%04d", Int.random(in: 0...9999))
        port = 8080
        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            let listener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port) ?? .any)
            self.listener = listener
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    DispatchQueue.main.async {
                        self.isRunning = true
                        self.addressText = "http://\(Self.localIPv4Address() ?? "127.0.0.1"):\(self.port)/?pin=\(self.pin)"
                        self.statusMessage = "Open the address on a computer or phone on the same Wi-Fi network."
                    }
                case .failed(let error):
                    DispatchQueue.main.async {
                        self.isRunning = false
                        self.statusMessage = "Server failed: \(error.localizedDescription)"
                    }
                    self.stop()
                case .cancelled:
                    DispatchQueue.main.async {
                        self.isRunning = false
                    }
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            listener.start(queue: queue)
        } catch {
            isRunning = false
            statusMessage = "Could not start server: \(error.localizedDescription)"
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        statusMessage = "Server stopped."
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveRequest(on: connection, buffer: Data())
    }

    private func receiveRequest(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1_048_576) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var accumulated = buffer
            if let data { accumulated.append(data) }

            guard let headerRange = accumulated.range(of: Data("\r\n\r\n".utf8)) else {
                if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self.receiveRequest(on: connection, buffer: accumulated)
                }
                return
            }

            let headerData = accumulated.subdata(in: 0..<headerRange.lowerBound)
            let headerText = String(data: headerData, encoding: .utf8) ?? ""
            let lines = headerText.components(separatedBy: "\r\n")
            guard let requestLine = lines.first else {
                self.sendResponse(on: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Bad Request".utf8))
                return
            }
            let requestParts = requestLine.split(separator: " ")
            guard requestParts.count >= 2 else {
                self.sendResponse(on: connection, status: "400 Bad Request", contentType: "text/plain", body: Data("Bad Request".utf8))
                return
            }
            let method = String(requestParts[0])
            let target = String(requestParts[1])
            var headers: [String: String] = [:]
            for line in lines.dropFirst() {
                guard let colon = line.firstIndex(of: ":") else { continue }
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
            let contentLength = Int(headers["content-length"] ?? "0") ?? 0
            let bodyStart = headerRange.upperBound
            let currentBody = accumulated.subdata(in: bodyStart..<accumulated.count)
            if currentBody.count < contentLength {
                if isComplete || error != nil {
                    connection.cancel()
                } else {
                    self.receiveRequest(on: connection, buffer: accumulated)
                }
                return
            }

            let body = currentBody.prefix(contentLength)
            self.route(method: method, target: target, headers: headers, body: Data(body), connection: connection)
        }
    }

    private func route(method: String, target: String, headers: [String: String], body: Data, connection: NWConnection) {
        let components = URLComponents(string: "http://localhost\(target)")
        let queryItems = components?.queryItems ?? []
        let suppliedPin = queryItems.first(where: { $0.name == "pin" })?.value ?? headers["x-horizon-pin"] ?? ""
        guard suppliedPin == pin, !pin.isEmpty else {
            sendResponse(on: connection, status: "401 Unauthorized", contentType: "text/plain", body: Data("Invalid PIN".utf8))
            return
        }
        let path = components?.path ?? "/"

        if method == "GET", path == "/" || path == "/upload" {
            sendResponse(on: connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(uploadPage().utf8))
        } else if method == "POST", path == "/upload" {
            let rawName = queryItems.first(where: { $0.name == "name" })?.value ?? headers["x-filename"] ?? "upload.bin"
            let safeName = URL(fileURLWithPath: rawName).lastPathComponent
            let ext = (safeName as NSString).pathExtension
            guard !body.isEmpty, body.count <= 500 * 1024 * 1024, MetadataExtractor.isSupportedExtension(ext) else {
                sendResponse(on: connection, status: "415 Unsupported Media Type", contentType: "text/plain", body: Data("Unsupported or empty file".utf8))
                return
            }
            let uploadDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("HorizonUploads", isDirectory: true)
            try? FileManager.default.createDirectory(at: uploadDirectory, withIntermediateDirectories: true)
            let destination = uploadDirectory.appendingPathComponent("\(UUID().uuidString)-\(safeName)")
            do {
                try body.write(to: destination, options: .atomic)
                Task { @MainActor [weak self] in
                    guard let self, let library = self.library else { return }
                    await library.importFiles([destination], mode: .copy)
                    try? FileManager.default.removeItem(at: destination)
                    self.uploadedCount += 1
                }
                sendResponse(on: connection, status: "200 OK", contentType: "text/plain", body: Data("OK".utf8))
            } catch {
                sendResponse(on: connection, status: "500 Internal Server Error", contentType: "text/plain", body: Data("Save failed".utf8))
            }
        } else {
            sendResponse(on: connection, status: "404 Not Found", contentType: "text/plain", body: Data("Not Found".utf8))
        }
    }

    private func sendResponse(on connection: NWConnection, status: String, contentType: String, body: Data) {
        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: \(contentType)\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Connection: close\r\n\r\n"
        var response = Data(header.utf8)
        response.append(body)
        connection.send(content: response, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func uploadPage() -> String {
        """
        <!doctype html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Horizon Wi-Fi Import</title>
        <style>
        :root { color-scheme: dark; }
        body { margin: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; background: #000; color: #f5f5f7; }
        main { max-width: 560px; margin: 0 auto; padding: 48px 24px; }
        h1 { font-size: 28px; margin: 0 0 8px; letter-spacing: -0.02em; }
        p { color: #a1a1a8; line-height: 1.5; }
        .drop { border: 1px solid rgba(255,255,255,0.16); border-radius: 16px; padding: 32px 20px; text-align: center; background: #111113; margin-top: 24px; }
        input[type=file] { color: #f5f5f7; }
        button { margin-top: 18px; border: 0; border-radius: 999px; padding: 12px 22px; font-weight: 600; background: #22C55E; color: #04150A; }
        #status { margin-top: 18px; font-size: 14px; color: #4ADE80; white-space: pre-line; }
        </style>
        </head>
        <body>
        <main>
        <h1>Upload to Horizon</h1>
        <p>Choose audio files from this device. They will be copied into Horizon and scanned on your iPhone or iPad.</p>
        <div class="drop">
        <input id="files" type="file" multiple accept="audio/*,.flac,.dsf,.dff,.ape,.wv,.mpc,.ogg,.opus,.tta,.mka,.wma,.m4b">
        <br>
        <button id="send" type="button">Upload to Horizon</button>
        </div>
        <div id="status"></div>
        <script>
        const pin = new URLSearchParams(location.search).get('pin') || '';
        const status = document.getElementById('status');
        document.getElementById('send').addEventListener('click', async () => {
          const files = Array.from(document.getElementById('files').files);
          if (!files.length) { status.textContent = 'Choose at least one file.'; return; }
          let done = 0;
          for (const file of files) {
            status.textContent = `Uploading ${done + 1} of ${files.length}: ${file.name}...`;
            const response = await fetch(`/upload?pin=${encodeURIComponent(pin)}&name=${encodeURIComponent(file.name)}`, { method: 'POST', body: file });
            if (!response.ok) { status.textContent += `\\nFailed: ${file.name}`; } else { done += 1; }
          }
          status.textContent = `Uploaded ${done} of ${files.length} file(s). Horizon will add them to the library.`;
        });
        </script>
        </main>
        </body>
        </html>
        """
    }

    private static func localIPv4Address() -> String? {
        var address: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let family = interface.ifa_addr.pointee.sa_family
            guard family == UInt8(AF_INET) else { continue }
            let name = String(cString: interface.ifa_name)
            guard name == "en0" || name == "en1" else { continue }
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                interface.ifa_addr,
                socklen_t(interface.ifa_addr.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            if result == 0 {
                address = String(cString: hostname)
                break
            }
        }
        return address
    }
}
