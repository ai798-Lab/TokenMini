import Foundation

struct ProductModelPair: Hashable, Sendable {
    let product: ToolKind
    let model: String
}

/// Cost supplied by a tool may itself be an estimate. Only explicit billed records belong in billedUSD.
struct WorkbenchAmount: Sendable {
    var tokens = 0
    var records = 0
    var tokenRecords = 0
    var cachedInput = 0
    var measuredInput = 0
    var unpriced = 0
    var billedUSD = 0.0
    var billedRecords = 0
    var reportedUSD = 0.0
    var reportedRecords = 0
    var estimatedUSD = 0.0
    var costUSD: Double { billedUSD + reportedUSD + estimatedUSD }
    var estimatedRecords: Int { records - unpriced - reportedRecords - billedRecords }

    mutating func record(_ event: PricedEvent, types: Set<TokenType>, cost: Double) {
        tokens += event.tokens(types)
        records += 1
        if event.hasTokenCounts { tokenRecords += 1 }
        if event.hasCacheBreakdown && (types.isEmpty || types.isSuperset(of: [.input, .cacheRead, .cacheWrite])) {
            cachedInput += event.cacheRead
            measuredInput += event.input + event.cacheRead + event.cacheWrite
        }
        if !event.hasPrice(for: types) {
            unpriced += 1
        } else if event.reportedCostUSD != nil && (types.isEmpty || types.count == TokenType.allCases.count) {
            if event.isBilledCost {
                billedUSD += cost
                billedRecords += 1
            } else {
                reportedUSD += cost
                reportedRecords += 1
            }
        } else {
            estimatedUSD += cost
        }
    }

    static func += (lhs: inout Self, rhs: Self) {
        lhs.tokens += rhs.tokens
        lhs.records += rhs.records
        lhs.tokenRecords += rhs.tokenRecords
        lhs.cachedInput += rhs.cachedInput
        lhs.measuredInput += rhs.measuredInput
        lhs.unpriced += rhs.unpriced
        lhs.billedUSD += rhs.billedUSD
        lhs.billedRecords += rhs.billedRecords
        lhs.reportedUSD += rhs.reportedUSD
        lhs.reportedRecords += rhs.reportedRecords
        lhs.estimatedUSD += rhs.estimatedUSD
    }
}

/// Both views are projections of the same metered records; changing the axis cannot change the total.
struct WorkbenchBreakdown: Sendable {
    let pairs: [ProductModelPair: WorkbenchAmount]
    private(set) var products: [ToolKind: WorkbenchAmount] = [:]
    private(set) var models: [String: WorkbenchAmount] = [:]
    private(set) var total = WorkbenchAmount()

    init(pairs: [ProductModelPair: WorkbenchAmount] = [:]) {
        self.pairs = pairs
        for (pair, amount) in pairs {
            products[pair.product, default: WorkbenchAmount()] += amount
            models[pair.model, default: WorkbenchAmount()] += amount
            total += amount
        }
    }
}
