import Foundation

struct ExchangeSymbol: Identifiable, Equatable {
    var symbol: String
    var market: MarketType
    var baseAsset: String
    var quoteAsset: String

    var id: String {
        "\(market.rawValue):\(symbol)"
    }

    var pairText: String {
        "\(baseAsset)/\(quoteAsset)"
    }

    func matches(_ query: String) -> Bool {
        matches(normalizedQuery: query.normalizedSymbol)
    }

    private func matches(normalizedQuery: String) -> Bool {
        normalizedQuery.isEmpty
            || symbol.contains(normalizedQuery)
            || baseAsset.contains(normalizedQuery)
            || quoteAsset.contains(normalizedQuery)
            || pairText.normalizedSymbol.contains(normalizedQuery)
    }

    static func search(_ symbols: [ExchangeSymbol], query: String, watchlist: [WatchSymbol]) -> [ExchangeSymbol] {
        let normalizedQuery = query.normalizedSymbol
        let excluded = Set(watchlist.map(\.cacheKey))
        var results: [ExchangeSymbol] = []
        for symbol in symbols where symbol.matches(normalizedQuery: normalizedQuery) && !excluded.contains(symbol.id) {
            results.append(symbol)
            if results.count == 12 { break }
        }
        return results
    }
}
