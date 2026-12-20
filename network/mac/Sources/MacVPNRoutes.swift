import Foundation

/// Darwin wg-quick performs its endpoint bypass and gateway monitoring for /0 routes.
/// Windows intentionally uses /1 routes to allow LAN RDP. Keep the conversion Mac-only.
enum MacVPNRoutes {
    static func normalise(_ config: String) -> String {
        config.components(separatedBy: "\n").map { line in
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "allowedips" else { return line }
            let routes = Set(parts[1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            return routes == Set(["0.0.0.0/1", "128.0.0.0/1", "::/1", "8000::/1"]) ? "AllowedIPs = 0.0.0.0/0, ::/0" : line
        }.joined(separator: "\n")
    }
}
