import Foundation
import CoreFoundation
import CryptoKit

/// Whitelists the accounting fields of official receipts. Unknown structures never turn into zero usage.
enum ProductQuotaReceipts {
    typealias Object = [String: Any]
    static let maxBytes = 512 * 1024

    struct Reading {
        let snapshot: ProductQuotaSnapshot
        var identity: String?
    }

    static func read(_ data: Data, for connection: ProductQuotaConnection, now: Date) throws -> Reading {
        guard data.count <= maxBytes, let root = try? JSONSerialization.jsonObject(with: data) as? Object,
              connection.source.supports(connection.tool) else { throw ProductQuotaFailure.malformed }
        var meters: [ProductQuotaMeter]
        var identity: String?
        var available: Bool?
        switch connection.source {
        case .openCodeGo:
            guard let usage = root["usage"] as? Object else { throw ProductQuotaFailure.malformed }
            meters = [("rolling", "5h"), ("weekly", "weekly"), ("monthly", "monthly")].map { key, label in
                guard let row = usage[key] as? Object, let status = row["status"] as? String,
                      ["ok", "rate-limited"].contains(status), let used = percent(row["percent"]),
                      status != "rate-limited" || used == 100, let reset = date(row["resetsAt"]) else {
                    return ProductQuotaMeter(label: period(label))
                }
                return .init(label: period(label), percentLeft: 100 - used, resetsAt: reset)
            }
        case .deepSeek:
            guard let balance = try? DeepSeekAccountReader.parseBalance(data, now: now) else { throw ProductQuotaFailure.malformed }
            available = balance.available
            meters = balance.amounts.map {
                .init(label: L10n.text("账户余额"), unit: $0.currency, remaining: Double($0.total))
            }
        case .kimi, .kimiGlobal: meters = try kimi(root)
        case .mimo: meters = try mimo(root)
        case .tencent:
            let result = try TencentProductQuota.parse(root, plan: connection.tencentPlan)
            meters = result.meters
            available = result.available
        case .miniMaxCN, .miniMaxGlobal: meters = try miniMax(root, now: now)
        case .zaiCN, .zaiGlobal: meters = try zai(root)
        case .antigravity: meters = try antigravity(root)
        case .ark:
            let reading = try ark(root, plan: connection.arkPlan, profile: connection.account)
            identity = reading.identity
            meters = reading.meters
        case .file:
            return try local(root, connection: connection, now: now)
        }
        guard !meters.isEmpty, meters.count <= 128, meters.contains(where: { $0.valueText != nil }) else {
            throw ProductQuotaFailure.malformed
        }
        if let previous = connection.accountID, previous != identity { throw ProductQuotaFailure.identity }
        return Reading(snapshot: .init(asOf: now, validUntil: now.addingTimeInterval(900),
                                       meters: meters, available: available), identity: identity)
    }

    static func text(_ value: Any?, limit: Int = 100) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, text.count <= limit,
              text.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        return text
    }

    static func number(_ value: Any?) -> Double? {
        let result: Double?
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { result = n.doubleValue }
        else if let s = value as? String, s.count <= 48 { result = Double(s) }
        else { result = nil }
        return result.flatMap { $0.isFinite ? $0 : nil }
    }

    private static func percent(_ value: Any?) -> Double? { number(value).flatMap { (0...100).contains($0) ? $0 : nil } }

    static func date(_ value: Any?) -> Date? {
        guard let s = value as? String, s.count <= 48 else { return nil }
        return ClaudeQuotaReader.parseISO(s)
    }

    private static func timestamp(_ value: Any?) -> Date? {
        if let stamp = date(value) { return stamp }
        guard let raw = number(value), raw > 0, raw < 10_000_000_000_000 else { return nil }
        return Date(timeIntervalSince1970: raw > 10_000_000_000 ? raw / 1000 : raw)
    }

    private static func period(_ name: String) -> String {
        switch name {
        case "5h": return L10n.text("5 小时额度")
        case "weekly": return L10n.text("本周额度")
        case "monthly": return L10n.text("月度额度")
        default: return name
        }
    }

    // Kimi returns counts and newer named ratio pools. Counts with the same reset take precedence:
    // some provider responses have returned a zero used_ratio alongside an exhausted count window.
    private static func kimi(_ root: Object) throws -> [ProductQuotaMeter] {
        var result: [ProductQuotaMeter] = []
        var aggregateCount: Int?
        var fiveHourCount: Int?
        func countWindow(_ row: Object, label: String) -> ProductQuotaMeter? {
            guard let total = number(row["limit"]), total > 0 else { return nil }
            let left = number(row["remaining"]) ?? number(row["used"]).map { total - $0 }
            guard let left, (0...total).contains(left) else { return nil }
            return .init(label: label, unit: L10n.text("次"), remaining: left, total: total,
                         resetsAt: date(row["resetTime"] ?? row["reset_time"]))
        }
        if let overall = root["usage"] as? Object, let row = countWindow(overall, label: L10n.text("套餐额度")) {
            aggregateCount = result.count
            result.append(row)
        }
        for limit in (root["limits"] as? [Object] ?? []).prefix(32) {
            guard let window = limit["window"] as? Object, let detail = limit["detail"] as? Object else { continue }
            let unit = window["timeUnit"] as? String
            let duration = number(window["duration"])
            let name = unit == "TIME_UNIT_MINUTE" && duration == 300 ? period("5h") : L10n.text("限额窗口")
            if let row = countWindow(detail, label: name) {
                if unit == "TIME_UNIT_MINUTE" && duration == 300 { fiveHourCount = result.count }
                result.append(row)
            }
        }
        if let pools = root["usages"] as? Object {
            for (key, label) in [("limit_5h", "5h"), ("limit_7d", "weekly"), ("limit_month_total", "monthly")] {
                guard let row = pools[key] as? Object, let used = number(row["used_ratio"]), (0...1).contains(used),
                      let reset = date(row["reset_time"]) else { continue }
                let countIndex = key == "limit_5h" ? fiveHourCount : key == "limit_7d" ? aggregateCount : nil
                if let index = countIndex, result[index].resetsAt.map({ abs($0.timeIntervalSince(reset)) < 2 }) == true {
                    let old = result[index]
                    result[index] = .init(label: period(label), unit: old.unit, remaining: old.remaining, total: old.total, resetsAt: old.resetsAt)
                } else {
                    result.append(.init(label: period(label), percentLeft: (1 - used) * 100, resetsAt: reset))
                }
            }
        }
        return result
    }

    private static func miniMax(_ root: Object, now: Date) throws -> [ProductQuotaMeter] {
        guard let status = root["base_resp"] as? Object, number(status["status_code"]) == 0,
              let rows = root["model_remains"] as? [Object], rows.count <= 64 else { throw ProductQuotaFailure.malformed }
        var meters: [ProductQuotaMeter] = []
        for row in rows {
            guard let name = text(row["model_name"]) else { continue }
            let shared = name.caseInsensitiveCompare("general") == .orderedSame
            let group = !shared && (name.contains(where: \.isWhitespace) || !isLiteralModelID(name))
            let modelIDs = shared || group ? nil : [name]
            let modelGroup = group ? name : nil
            for (key, window, end, duration) in [("current_interval", "5h", "end_time", "remains_time"),
                                                 ("current_weekly", "weekly", "weekly_end_time", "weekly_remains_time")] {
                let status = number(row[key + "_status"])
                guard status != 3 else { continue }
                let reset = timestamp(row[end]) ?? number(row[duration]).flatMap {
                    $0 >= 0 && $0 <= 366 * 86_400_000 ? now.addingTimeInterval($0 / 1000) : nil
                }
                let label = (shared ? L10n.text("套餐共享") : name) + " · " + period(window)
                if let left = percent(row[key + "_remaining_percent"]) {
                    meters.append(.init(label: label, percentLeft: status == 2 ? 0 : left, resetsAt: reset, modelIDs: modelIDs, modelGroup: modelGroup))
                } else if let total = number(row[key + "_total_count"]), total > 0,
                          let left = number(row[key + "_usage_count"]), (0...total).contains(left) {
                    // The raw remains API's legacy "usage_count" is requests remaining.
                    meters.append(.init(label: label, unit: L10n.text("次"), remaining: status == 2 ? 0 : left,
                                        total: total, resetsAt: reset, modelIDs: modelIDs, modelGroup: modelGroup))
                } else if status == 2 {
                    meters.append(.init(label: label, percentLeft: 0, resetsAt: reset, modelIDs: modelIDs, modelGroup: modelGroup))
                }
            }
        }
        return meters
    }

    private static func mimo(_ root: Object) throws -> [ProductQuotaMeter] {
        guard root["object"] as? String == "token_plan", let quota = root["quota"] as? Object,
              let period = root["period"] as? Object, let startText = text(period["start_at"]), let endText = text(period["end_at"]),
              let start = date(startText.replacingOccurrences(of: " ", with: "T") + "Z"),
              let end = date(endText.replacingOccurrences(of: " ", with: "T") + "Z"), end > start,
              let total = number(quota["total_credits"]), total >= 0,
              let remaining = number(quota["remaining_credits"]), (0...total).contains(remaining) else {
            throw ProductQuotaFailure.malformed
        }
        return [.init(label: text(root["plan_code"]) ?? "Token Plan", unit: "Credits", remaining: remaining,
                      total: total > 0 ? total : nil, periodStart: start, periodEnd: end)]
    }

    private static func zai(_ root: Object) throws -> [ProductQuotaMeter] {
        guard root["success"] as? Bool != false, let data = root["data"] as? Object,
              let rows = data["limits"] as? [Object], rows.count <= 64 else { throw ProductQuotaFailure.malformed }
        return rows.compactMap { row in
            let type = row["type"] as? String, unit = number(row["unit"]), quantity = number(row["number"])
            let label: String
            switch (type, unit, quantity) {
            case ("TOKENS_LIMIT", 3, 5): label = period("5h")
            case ("TOKENS_LIMIT", 6, _): label = period("weekly")
            case ("TIME_LIMIT", 5, 1): label = "MCP · " + period("monthly")
            default: return nil
            }
            guard let used = percent(row["percentage"]) else { return .init(label: label) }
            let reset = timestamp(row["nextResetTime"])
            if type == "TIME_LIMIT", let total = number(row["usage"]), total > 0,
               let count = number(row["currentValue"]), (0...total).contains(count) {
                return .init(label: label, unit: L10n.text("次"), remaining: total - count, total: total, percentLeft: 100 - used, resetsAt: reset)
            }
            return .init(label: label, percentLeft: 100 - used, resetsAt: reset)
        }
    }

    private static func antigravity(_ root: Object) throws -> [ProductQuotaMeter] {
        guard root["status"] as? String == "SUCCESS", let cmd = root["command"] as? Object,
              cmd["name"] as? String == "usage", let data = cmd["data"] as? Object,
              let groups = data["groups"] as? [Object], groups.count <= 32 else { throw ProductQuotaFailure.cli }
        var meters: [ProductQuotaMeter] = []
        for group in groups {
            guard let groupName = text(group["name"]), let buckets = group["buckets"] as? [Object], buckets.count <= 32 else { continue }
            for row in buckets where row["disabled"] as? Bool != true {
                guard let window = text(row["window"]) ?? text(row["name"]) else { continue }
                let label = groupName + " · " + period(window)
                let reset = date(row["reset_time"]).flatMap { $0.timeIntervalSince1970 > 0 ? $0 : nil }
                if let left = number(row["remaining_fraction"]), (0...1).contains(left) {
                    meters.append(.init(label: label, percentLeft: left * 100, resetsAt: reset, modelGroup: groupName))
                } else if let left = number(row["remaining_amount"]), left >= 0 {
                    meters.append(.init(label: label, unit: L10n.text("次"), remaining: left, resetsAt: reset, modelGroup: groupName))
                } else {
                    meters.append(.init(label: label, modelGroup: groupName))
                }
            }
        }
        return meters
    }

    private static func ark(_ root: Object, plan: ArkQuotaPlan?, profile: String) throws -> (identity: String, meters: [ProductQuotaMeter]) {
        guard let plan, let viewer = root["viewer"] as? Object, text(viewer["profile"]) == profile,
              let account = text(viewer["account_id"]), let rows = root["items"] as? [Object],
              let row = rows.first(where: { $0["product"] as? String == plan.rawValue }) else { throw ProductQuotaFailure.identity }
        guard row["subscribed"] as? Bool == true else { throw ProductQuotaFailure.noPlan }
        guard row["error"] == nil, let raw = row["periods"] as? [Object], raw.count <= 32 else { throw ProductQuotaFailure.malformed }
        let identity = [account, text(viewer["user_id"]) ?? "", text(row["seat_id"]) ?? ""].joined(separator: "|")
        let hash = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        let meters: [ProductQuotaMeter] = raw.compactMap { p in
            guard let label = text(p["label"]) else { return nil }
            let name = plan.rawValue + " · " + period(label), reset = date(p["reset_at"]), left = percent(p["percent"]).map { 100 - $0 }
            if [.agent, .agentTeam].contains(plan), let total = number(p["total"]), total > 0,
               let used = number(p["used"]), used >= 0 {
                return .init(label: name, unit: "AFP", remaining: max(0, total - used), total: total, percentLeft: left, resetsAt: reset)
            }
            return .init(label: name, percentLeft: left, resetsAt: reset)
        }
        return (hash, meters)
    }

    private static func local(_ root: Object, connection: ProductQuotaConnection, now: Date) throws -> Reading {
        guard number(root["version"]) == 1,
              let product = text(root["product"]), let identity = text(root["account"]),
              let asOf = date(root["asOf"]), asOf <= now.addingTimeInterval(60),
              let until = date(root["validUntil"]), until > asOf,
              let rows = root["meters"] as? [Object], (1...64).contains(rows.count) else { throw ProductQuotaFailure.malformed }
        guard product == connection.tool.rawValue, connection.accountID == nil || identity == connection.accountID else {
            throw ProductQuotaFailure.identity
        }
        let meters: [ProductQuotaMeter] = try rows.map { row in
            guard let name = text(row["label"]), let unit = text(row["unit"], limit: 20) else { throw ProductQuotaFailure.malformed }
            let modelIDs = try localModelIDs(row["models"])
            let left = number(row["remaining"]), total = number(row["total"]), reset = date(row["resetsAt"])
            let start = date(row["periodStart"]), end = date(row["periodEnd"])
            guard let left, total.map({ $0 > 0 && left <= $0 }) ?? true,
                  unit != "%" || ((0...100).contains(left) && (total == nil || total == 100)),
                  row["resetsAt"] == nil || reset != nil,
                  row["total"] == nil || total != nil, row["periodStart"] == nil || start != nil,
                  row["periodEnd"] == nil || end != nil,
                  start == nil || end == nil || start! < end! else { throw ProductQuotaFailure.malformed }
            return unit == "%" ? .init(label: name, percentLeft: left, resetsAt: reset, periodStart: start, periodEnd: end, modelIDs: modelIDs)
                : .init(label: name, unit: unit, remaining: left, total: total, resetsAt: reset, periodStart: start, periodEnd: end, modelIDs: modelIDs)
        }
        return Reading(snapshot: .init(asOf: asOf, validUntil: until, meters: meters), identity: identity)
    }

    private static func isLiteralModelID(_ value: String) -> Bool {
        text(value, limit: 256) == value && value.rangeOfCharacter(from: CharacterSet(charactersIn: "*?[]{}")) == nil
    }

    private static func localModelIDs(_ value: Any?) throws -> [String]? {
        guard let value else { return nil }
        guard let values = value as? [String], (1...64).contains(values.count),
              values.allSatisfy(isLiteralModelID) else { throw ProductQuotaFailure.malformed }
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
