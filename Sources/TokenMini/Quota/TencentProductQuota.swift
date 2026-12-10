import Foundation
import CryptoKit

enum TencentQuotaRegion: String, Codable, CaseIterable { case guangzhou = "ap-guangzhou", singapore = "ap-singapore" }
enum TencentQuotaPlan: String, Codable, CaseIterable { case personal, hunyuan = "personal-hunyuan" }

/// Tencent Cloud's TC3 signature for exactly one read-only TokenHub action. The signed request never transmits SecretKey.
enum TencentProductQuota {
    struct Credentials: Codable {
        let secretID: String
        let secretKey: String
        let temporaryToken: String
        func packed() throws -> String {
            guard secretID.hasPrefix("AKID"), (8...160).contains(secretID.count), (8...256).contains(secretKey.count),
                  temporaryToken.utf8.count <= 6000,
                  [secretID, secretKey, temporaryToken].allSatisfy({ $0.utf8.allSatisfy { (33...126).contains($0) } }) else {
                throw ProductQuotaFailure.credential
            }
            return try JSONEncoder().encode(self).base64EncodedString()
        }
    }

    static func request(key: String, region: TencentQuotaRegion, plan: TencentQuotaPlan, now: Date = Date()) throws -> URLRequest {
        guard let bytes = Data(base64Encoded: key), let credentials = try? JSONDecoder().decode(Credentials.self, from: bytes),
              (try? credentials.packed()) != nil else { throw ProductQuotaFailure.credential }
        let host = "tokenhub.tencentcloudapi.com", headers = "content-type;host"
        let body = Data("{\"ProductType\":\"\(plan.rawValue)\"}".utf8)
        let canonical = "POST\n/\n\ncontent-type:application/json\nhost:" + host + "\n\n" + headers + "\n" + hex(SHA256.hash(data: body))
        let timestamp = String(Int(now.timeIntervalSince1970))
        let date = String(ISO8601DateFormatter().string(from: now).prefix(10))
        let scope = date + "/tokenhub/tc3_request"
        let stringToSign = "TC3-HMAC-SHA256\n" + timestamp + "\n" + scope + "\n" + hex(SHA256.hash(data: Data(canonical.utf8)))
        func sign(_ value: String, key: Data) -> Data {
            Data(HMAC<SHA256>.authenticationCode(for: Data(value.utf8), using: SymmetricKey(data: key)))
        }
        let dateKey = sign(date, key: Data(("TC3" + credentials.secretKey).utf8))
        let signKey = sign("tc3_request", key: sign("tokenhub", key: dateKey))
        let auth = "TC3-HMAC-SHA256 Credential=" + credentials.secretID + "/" + scope
            + ", SignedHeaders=" + headers + ", Signature=" + hex(sign(stringToSign, key: signKey))
        var request = URLRequest(url: URL(string: "https://" + host + "/")!)
        request.httpMethod = "POST"
        request.httpBody = body
        request.httpShouldHandleCookies = false
        for (name, value) in ["Authorization": auth, "Content-Type": "application/json", "X-TC-Region": region.rawValue,
                               "X-TC-Timestamp": timestamp, "X-TC-Action": "DescribeTokenPlanPersonalPackage", "X-TC-Version": "2026-03-22"] {
            request.setValue(value, forHTTPHeaderField: name)
        }
        if !credentials.temporaryToken.isEmpty { request.setValue(credentials.temporaryToken, forHTTPHeaderField: "X-TC-Token") }
        return request
    }

    private static func hex(_ bytes: some Sequence<UInt8>) -> String { bytes.map { String(format: "%02x", $0) }.joined() }

    static func parse(_ root: ProductQuotaReceipts.Object, plan: TencentQuotaPlan?) throws -> (meters: [ProductQuotaMeter], available: Bool) {
        typealias R = ProductQuotaReceipts
        guard let plan, let response = root["Response"] as? R.Object else { throw ProductQuotaFailure.malformed }
        if let error = response["Error"] as? R.Object {
            let code = error["Code"] as? String ?? ""
            if code.hasPrefix("AuthFailure") || code.hasPrefix("UnauthorizedOperation") { throw ProductQuotaFailure.denied }
            throw ProductQuotaFailure.connection
        }
        guard response["ProductType"] as? String == plan.rawValue else { throw ProductQuotaFailure.identity }
        guard let status = response["PackageStatus"] as? String else { throw ProductQuotaFailure.malformed }
        if status == "unpurchased" { throw ProductQuotaFailure.noPlan }
        guard let total = R.number(response["TotalCredits"]), total > 0, let used = R.number(response["TotalUsed"]),
              used >= 0 else { throw ProductQuotaFailure.malformed }
        let meter = ProductQuotaMeter(label: plan.rawValue, unit: "Credits", remaining: max(0, total - used), total: total,
                                     periodStart: R.date(response["StartTime"]), periodEnd: R.date(response["ExpireTime"]))
        var meters = [meter]
        if let cycle = R.number(response["CycleCredits"]), cycle > 0 {
            // The API supplies the cycle's allocation but only lifetime consumption; no cycle balance can be derived.
            meters.append(.init(label: L10n.text("本期额度"), unit: "Credits", total: cycle, periodEnd: R.date(response["PeriodEndDate"])))
        }
        return (meters, status == "active")
    }
}
