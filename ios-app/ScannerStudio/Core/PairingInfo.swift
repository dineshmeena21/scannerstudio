import Foundation

struct PairingInfo: Codable, Equatable {
    let host: String
    let port: Int
    let code: String
    let secure: Bool

    var address: String { "\(host):\(port)" }

    var socketURL: URL {
        var parts = URLComponents()
        parts.scheme = secure ? "wss" : "ws"
        parts.host = host
        parts.port = port
        parts.path = "/scan"
        parts.queryItems = [URLQueryItem(name: "code", value: code)]
        // Every constructor below validates this same host, port and code.
        return parts.url!
    }

    static func manual(host: String, port: String, code: String) -> PairingInfo? {
        make(host: host, port: Int(port.trimmingCharacters(in: .whitespacesAndNewlines)), code: code)
    }

    private static func make(host: String, port: Int?, code: String, secure: Bool = false) -> PairingInfo? {
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let port, (1...65535).contains(port),
              code.range(of: "^[A-HJ-NP-Z2-9]{8}$", options: .regularExpression) != nil,
              isLocalHost(host) else { return nil }
        return PairingInfo(host: host, port: port, code: code, secure: secure)
    }

    static func parse(_ input: String) -> PairingInfo? {
        guard let parts = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
              parts.user == nil, parts.password == nil, parts.fragment == nil else { return nil }
        var query = [String: String]()
        for item in parts.queryItems ?? [] {
            let key = item.name.lowercased()
            guard query[key] == nil, let value = item.value else { return nil }
            query[key] = value
        }
        guard let code = query["code"] else { return nil }
        switch parts.scheme?.lowercased() {
        case "http", "https":
            guard ["/pair", "/api"].contains(parts.path), let host = parts.host else { return nil }
            return make(host: host, port: parts.port ?? 17891, code: code, secure: parts.scheme?.lowercased() == "https")
        case "phonescanner":
            guard parts.host?.lowercased() == "pair", parts.path.isEmpty,
                  let host = query["host"] else { return nil }
            let port = query["port"].map { Int($0) } ?? 17891
            return make(host: host, port: port, code: code)
        default:
            return nil
        }
    }

    // Matches the current receiver's IPv4 QR URLs. Local host names also work.
    // Public addresses, credentials and arbitrary web links are never pairing targets.
    static func isLocalHost(_ host: String) -> Bool {
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        if octets.count == 4, octets.allSatisfy({ !$0.isEmpty && $0.allSatisfy({ $0.isASCII && $0.isNumber }) }) {
            let nums = octets.compactMap { Int($0) }
            guard nums.count == 4, nums.allSatisfy({ (0...255).contains($0) }),
                  zip(octets, nums).allSatisfy({ String($0.0) == String($0.1) }) else { return false }
            return nums[0] == 10 || (nums[0] == 172 && (16...31).contains(nums[1])) ||
                (nums[0] == 192 && nums[1] == 168) || (nums[0] == 169 && nums[1] == 254)
        }
        guard host.count <= 253,
              host.range(of: "^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)*$", options: .regularExpression) != nil,
              host != "localhost", host.contains(where: { $0.isLetter }) else { return false }
        return !host.contains(".") || host.hasSuffix(".local")
    }
}
