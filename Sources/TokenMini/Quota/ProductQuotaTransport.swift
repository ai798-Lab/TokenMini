import Foundation
import Darwin
import Security
import LocalAuthentication

/// An account key is scoped to one user-created connection, independent of the displayed account name.
enum ProductQuotaKeychain {
    private struct Binding: Codable, Equatable {
        let connectionID: UUID
        let product: ToolKind
        let source: ProductQuotaSource
        let account: String
        let endpoint: String
        let region: TencentQuotaRegion?
        let plan: TencentQuotaPlan?

        init(_ connection: ProductQuotaConnection) throws {
            guard connection.source.supports(connection.tool), let endpoint = connection.source.endpoint else { throw ProductQuotaFailure.identity }
            connectionID = connection.id
            product = connection.tool
            source = connection.source
            account = connection.account
            self.endpoint = endpoint.absoluteString
            region = connection.tencentRegion
            plan = connection.tencentPlan
        }
    }

    private struct Entry: Codable {
        let binding: Binding
        let key: String
    }

    private static func query(_ id: UUID) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "TokenMini.ProductQuota.v1",
         kSecAttrAccount: id.uuidString]
    }

    static func dataForStorage(_ key: String, connection: ProductQuotaConnection) throws -> Data {
        guard (4...10_000).contains(key.utf8.count),
              key.utf8.allSatisfy({ (33...126).contains($0) }) else { throw ProductQuotaFailure.credential }
        var secrets = [key]
        if connection.source == .tencent {
            guard let bytes = Data(base64Encoded: key),
                  let credentials = try? JSONDecoder().decode(TencentProductQuota.Credentials.self, from: bytes),
                  (try? credentials.packed()) != nil else { throw ProductQuotaFailure.credential }
            secrets += [credentials.secretID, credentials.secretKey, credentials.temporaryToken]
        }
        guard !secrets.contains(where: { !$0.isEmpty && connection.account.contains($0) }) else { throw ProductQuotaFailure.account }
        return try JSONEncoder().encode(Entry(binding: Binding(connection), key: key))
    }

    static func validatedKey(in data: Data, connection: ProductQuotaConnection) throws -> String {
        // A legacy unbound key has no trusted destination. Reconnecting explicitly replaces it.
        guard let entry = try? JSONDecoder().decode(Entry.self, from: data) else { throw ProductQuotaFailure.credential }
        guard entry.binding == (try Binding(connection)) else { throw ProductQuotaFailure.identity }
        return entry.key
    }

    static func save(_ key: String, connection: ProductQuotaConnection) throws {
        var item = query(connection.id)
        item[kSecValueData] = try dataForStorage(key, connection: connection)
        item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw ProductQuotaFailure.credential }
    }

    static func read(_ connection: ProductQuotaConnection) throws -> String {
        var q = query(connection.id)
        let context = LAContext()
        context.interactionNotAllowed = true
        q[kSecUseAuthenticationContext] = context
        q[kSecUseAuthenticationUI] = kSecUseAuthenticationUISkip
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var value: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess,
              let data = value as? Data else { throw ProductQuotaFailure.credential }
        return try validatedKey(in: data, connection: connection)
    }

    static func remove(_ id: UUID) throws {
        let status = SecItemDelete(query(id) as CFDictionary)
        guard [errSecSuccess, errSecItemNotFound].contains(status) else { throw ProductQuotaFailure.credential }
    }
}

enum ProductQuotaTransport {
    static func fetch(_ connection: ProductQuotaConnection) async throws -> ProductQuotaReceipts.Reading {
        try Task.checkCancellation()
        guard connection.source.supports(connection.tool) else { throw ProductQuotaFailure.identity }
        let data: Data
        if connection.source.endpoint != nil {
            let key = try ProductQuotaKeychain.read(connection)
            data = try await request(source: connection.source, key: key, tencentRegion: connection.tencentRegion, tencentPlan: connection.tencentPlan)
        } else if connection.source == .file {
            guard let path = connection.filePath else { throw ProductQuotaFailure.file }
            data = try localData(at: URL(fileURLWithPath: path))
        } else {
            data = try cli(connection)
        }
        return try ProductQuotaReceipts.read(data, for: connection, now: Date())
    }

    /// One explicitly chosen regular JSON file. Refuse symlinks, special files and oversized receipts.
    static func localData(at url: URL) throws -> Data {
        guard url.isFileURL, url.pathExtension.lowercased() == "json" else { throw ProductQuotaFailure.file }
        let fd = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { throw ProductQuotaFailure.file }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var statInfo = stat()
        guard fstat(fd, &statInfo) == 0, (statInfo.st_mode & S_IFMT) == S_IFREG,
              statInfo.st_size <= ProductQuotaReceipts.maxBytes,
              let data = try? handle.read(upToCount: ProductQuotaReceipts.maxBytes + 1),
              data.count <= ProductQuotaReceipts.maxBytes else { throw ProductQuotaFailure.file }
        return data
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    static func urlRequest(source: ProductQuotaSource, key: String,
                           tencentRegion: TencentQuotaRegion? = nil, tencentPlan: TencentQuotaPlan? = nil) throws -> URLRequest {
        guard let endpoint = source.endpoint else { throw ProductQuotaFailure.malformed }
        if source == .tencent {
            guard let tencentRegion, let tencentPlan else { throw ProductQuotaFailure.malformed }
            return try TencentProductQuota.request(key: key, region: tencentRegion, plan: tencentPlan)
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let raw = [.zaiCN, .zaiGlobal].contains(source)
        request.setValue(raw ? key : "Bearer " + key, forHTTPHeaderField: "Authorization")
        request.httpShouldHandleCookies = false
        return request
    }

    static func request(source: ProductQuotaSource, key: String, tencentRegion: TencentQuotaRegion? = nil,
                        tencentPlan: TencentQuotaPlan? = nil, configuration: URLSessionConfiguration = .ephemeral) async throws -> Data {
        let request = try urlRequest(source: source, key: key, tencentRegion: tencentRegion, tencentPlan: tencentPlan)
        return try await readAccountRequest(request, configuration: configuration)
    }

    static func readAccountRequest(_ request: URLRequest, configuration: URLSessionConfiguration = .ephemeral) async throws -> Data {
        try Task.checkCancellation()
        let endpoints = ProductQuotaSource.allCases.compactMap(\.endpoint).map(\.absoluteString)
        let allowed = endpoints + ["https://api.anthropic.com/api/oauth/usage", "https://api.deepseek.com/models"]
        guard let endpoint = request.url?.absoluteString, allowed.contains(endpoint) else { throw ProductQuotaFailure.identity }
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 25
        let session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.url == request.url else { throw ProductQuotaFailure.connection }
            switch http.statusCode {
            case 200: break
            case 401, 403: throw ProductQuotaFailure.denied
            case 429: throw ProductQuotaFailure.rateLimit
            default: throw ProductQuotaFailure.connection
            }
            guard response.expectedContentLength <= ProductQuotaReceipts.maxBytes else { throw ProductQuotaFailure.malformed }
            var data = Data()
            for try await byte in bytes {
                guard data.count < ProductQuotaReceipts.maxBytes else { throw ProductQuotaFailure.malformed }
                data.append(byte)
            }
            return data
        } catch let failure as ProductQuotaFailure { throw failure }
        catch { throw ProductQuotaFailure.connection }
    }

    static func cliArguments(_ connection: ProductQuotaConnection) throws -> [String] {
        switch connection.source {
        case .antigravity: return ["usage", "--json"]
        case .ark:
            guard let plan = connection.arkPlan, validProfile(connection.account) else { throw ProductQuotaFailure.account }
            return ["usage", "plan", "--product", plan.rawValue, "--profile", connection.account, "--format", "json"]
        default: throw ProductQuotaFailure.cli
        }
    }

    static func validProfile(_ profile: String) -> Bool {
        let bytes = Array(profile.utf8)
        return !bytes.isEmpty && bytes.count <= 64 && bytes.first != 45
            && bytes.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45, 46, 95].contains($0) }
    }

    /// Run only an already-installed native CLI with fixed arguments. No prompt, shell, package launcher or updater.
    static func installedCLI(_ source: ProductQuotaSource) -> URL? {
        guard let command = source.command else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var paths = [home + "/.local/bin/" + command, "/opt/homebrew/bin/" + command, "/usr/local/bin/" + command]
        if source == .ark {
            #if arch(arm64)
            let arch = "arm64"
            #else
            let arch = "amd64"
            #endif
            for prefix in [home + "/.npm-global", "/opt/homebrew", "/usr/local"] {
                let package = prefix + "/lib/node_modules/@volcengine/ark-cli/"
                for folder in ["bin", "node_modules/@volcengine/ark-cli-darwin-" + (arch == "amd64" ? "x64" : arch) + "/bin"] {
                    paths.append(package + folder + "/arkcli-darwin-" + arch)
                }
            }
        }
        let headers: Set<Data> = [Data([0xcf, 0xfa, 0xed, 0xfe]), Data([0xfe, 0xed, 0xfa, 0xcf]),
                                  Data([0xca, 0xfe, 0xba, 0xbe]), Data([0xca, 0xfe, 0xba, 0xbf])]
        return paths.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath() }.first { url in
            guard FileManager.default.isExecutableFile(atPath: url.path),
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                  let handle = try? FileHandle(forReadingFrom: url) else { return false }
            defer { try? handle.close() }
            return (try? handle.read(upToCount: 4)).map(headers.contains) == true
        }
    }

    private static func cli(_ connection: ProductQuotaConnection) throws -> Data {
        guard let executable = installedCLI(connection.source) else { throw ProductQuotaFailure.cli }
        if connection.source == .antigravity {
            let version = try runCLI(executable, arguments: ["--version"])
            guard supportsAntigravityUsage(version) else { throw ProductQuotaFailure.cli }
        }
        return try runCLI(executable, arguments: cliArguments(connection))
    }

    static func supportsAntigravityUsage(_ version: Data) -> Bool {
        guard version.count <= 1024, let text = String(data: version, encoding: .utf8),
              let match = text.range(of: #"(?<![0-9.])[0-9]+\.[0-9]+\.[0-9]+(?![0-9.])"#, options: .regularExpression) else { return false }
        let parts = text[match].split(separator: ".").compactMap { Int($0) }
        return parts.count == 3 && !parts.lexicographicallyPrecedes([1, 5, 22])
    }

    private static func runCLI(_ executable: URL, arguments: [String]) throws -> Data {
        try Task.checkCancellation()
        let process = Process(), pipe = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
        // Neither foreign provider secrets nor a project-specific environment follow the child.
        process.environment = ["HOME": FileManager.default.homeDirectoryForCurrentUser.path,
                               "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "NO_COLOR": "1",
                               "AGY_CLI_DISABLE_AUTO_UPDATE": "true", "ARKCLI_NO_UPDATE_NOTIFIER": "1",
                               "ARKCLI_NO_TUI": "1"]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardOutput = pipe
        let handle = pipe.fileHandleForReading, fd = handle.fileDescriptor
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw ProductQuotaFailure.cli }
        do { try process.run() } catch { throw ProductQuotaFailure.cli }
        defer {
            if process.isRunning { _ = Darwin.kill(process.processIdentifier, SIGKILL) }
            try? handle.close()
        }
        try? pipe.fileHandleForWriting.close()
        let deadline = ProcessInfo.processInfo.systemUptime + 20
        var buffer = [UInt8](repeating: 0, count: 8192), data = Data()
        while ProcessInfo.processInfo.systemUptime < deadline {
            if Task.isCancelled { throw CancellationError() }
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count > 0 {
                guard count + data.count <= ProductQuotaReceipts.maxBytes else { throw ProductQuotaFailure.malformed }
                data.append(contentsOf: buffer.prefix(count))
            } else if count == 0, !process.isRunning {
                guard process.terminationStatus == 0 else { throw ProductQuotaFailure.cli }
                return data
            } else {
                if count < 0 && ![EAGAIN, EINTR].contains(errno) { throw ProductQuotaFailure.cli }
                usleep(25_000)
            }
        }
        throw ProductQuotaFailure.cli
    }
}
