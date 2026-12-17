import Foundation
import Security
import XCTest
@testable import Candlebar

final class ModelTests: XCTestCase {
    private var baselineSuite = ""
    private var baselineDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        baselineSuite = "CandlebarModelTests.\(UUID().uuidString)"
        baselineDefaults = UserDefaults(suiteName: baselineSuite)!
    }

    override func tearDown() {
        baselineDefaults.removePersistentDomain(forName: baselineSuite)
        super.tearDown()
    }

    func testWatchSymbolNormalization() {
        XCTAssertEqual(" btc/usdt ".normalizedSymbol, "BTCUSDT")
        XCTAssertEqual("eth-usdt".normalizedSymbol, "ETHUSDT")
    }

    func testPriceMovementComparesPreviousAndCurrentPrice() {
        XCTAssertEqual(PriceMovement(previous: 1, current: 2), .up)
        XCTAssertEqual(PriceMovement(previous: 2, current: 1), .down)
        XCTAssertEqual(PriceMovement(previous: 2, current: 2), .flat)
        XCTAssertEqual(PriceMovement(previous: nil, current: 2), .flat)
    }

    func testPriceFormatterUsesConfiguredDecimalPlaces() {
        XCTAssertEqual(CandleFormat.price(Decimal(string: "123.4567"), decimalPlaces: 3), "123.457")
        XCTAssertEqual(CandleFormat.price(Decimal(string: "123.4567"), decimalPlaces: 0), "123")
    }

    func testAppPreferencesDecodeOldPayloadDefaultsNewDisplayPreferences() throws {
        let json = """
        {
          "watchlist": [
            {
              "id": "00000000-0000-0000-0000-000000000001",
              "symbol": "BTCUSDT",
              "market": "spot"
            }
          ],
          "defaultSymbolID": null,
          "compactMenuBar": false,
          "hideBalances": false,
          "pixelTheme": true,
          "priceDecimalPlaces": 2
        }
        """
        let preferences = try JSONDecoder().decode(AppPreferences.self, from: Data(json.utf8))

        XCTAssertEqual(preferences.watchlist.first?.symbol, "BTCUSDT")
        XCTAssertFalse(preferences.hideLowValueAccounts)
        XCTAssertEqual(preferences.headerIntradayInterval, .fifteenMinutes)
        XCTAssertEqual(preferences.watchlistIntradayInterval, .fifteenMinutes)
        XCTAssertEqual(preferences.headerChartDisplayMode, .fullDay)
        XCTAssertEqual(preferences.language, .english)
        XCTAssertFalse(preferences.showSidebar)
        XCTAssertEqual(preferences.sidebarEdge, .right)
        XCTAssertEqual(preferences.sidebarVerticalPosition, 0.5)
        XCTAssertTrue(preferences.showAccountRing)
    }

    func testSidebarRailFrameHugsRightEdgeAndFitsScreen() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)

        let expanded = SidebarLayout.railFrame(
            visibleFrame: visible, itemCount: 4, edge: .right, verticalPosition: 0.5,
        )
        XCTAssertEqual(expanded.width, SidebarLayout.railWidth)
        XCTAssertEqual(expanded.maxX, visible.maxX)
        XCTAssertEqual(expanded.midY, visible.midY, accuracy: 1)

        // A watchlist taller than the screen must still fit inside it.
        let crowded = SidebarLayout.railFrame(
            visibleFrame: visible, itemCount: 30, edge: .right, verticalPosition: 0.5,
        )
        XCTAssertEqual(crowded.height, visible.height)
    }

    func testSidebarRailFrameDocksToLeftEdge() {
        let visible = NSRect(x: 100, y: 50, width: 1440, height: 900)
        let left = SidebarLayout.railFrame(
            visibleFrame: visible, itemCount: 4, edge: .left, verticalPosition: 0.5,
        )
        XCTAssertEqual(left.minX, visible.minX)
    }

    func testSidebarVerticalPositionRoundTripsThroughRailOrigin() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)

        let top = SidebarLayout.railFrame(
            visibleFrame: visible, itemCount: 3, edge: .right, verticalPosition: 0,
        )
        XCTAssertEqual(top.maxY, visible.maxY, accuracy: 1)

        let bottom = SidebarLayout.railFrame(
            visibleFrame: visible, itemCount: 3, edge: .right, verticalPosition: 1,
        )
        XCTAssertEqual(bottom.minY, visible.minY, accuracy: 1)

        for position in [0.0, 0.25, 0.5, 1.0] {
            let frame = SidebarLayout.railFrame(
                visibleFrame: visible, itemCount: 3, edge: .right, verticalPosition: position,
            )
            XCTAssertEqual(
                SidebarLayout.verticalPosition(railFrame: frame, visibleFrame: visible),
                position,
                accuracy: 0.01,
            )
        }
    }

    func testSidebarDragResolvesEdgeAndStaysOnScreen() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)

        XCTAssertEqual(SidebarLayout.resolvedEdge(railCenterX: 100, visibleFrame: visible), .left)
        XCTAssertEqual(SidebarLayout.resolvedEdge(railCenterX: 1300, visibleFrame: visible), .right)

        let offScreen = NSRect(x: -400, y: -400, width: 68, height: 300)
        let clamped = SidebarLayout.clampedDragFrame(offScreen, visibleFrame: visible)
        XCTAssertEqual(clamped.minX, visible.minX)
        XCTAssertEqual(clamped.minY, visible.minY)
        XCTAssertLessThanOrEqual(
            SidebarLayout.clampedDragFrame(NSRect(x: 5000, y: 5000, width: 68, height: 300), visibleFrame: visible).maxX,
            visible.maxX,
        )
    }

    func testSidebarRemembersDockedScreenAndFallsBackWhenUnplugged() {
        let screens: [UInt32?] = [1, 7, 12]

        XCTAssertEqual(SidebarLayout.resolvedScreenIndex(preferredNumber: 7, screenNumbers: screens), 1)
        XCTAssertNil(SidebarLayout.resolvedScreenIndex(preferredNumber: 99, screenNumbers: screens))
        XCTAssertNil(SidebarLayout.resolvedScreenIndex(preferredNumber: nil, screenNumbers: screens))
    }

    func testSidebarBubbleFrameSitsBesideRailOnEitherEdge() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = CGSize(width: 330, height: 260)

        let rightRail = SidebarLayout.railFrame(
            visibleFrame: visible, itemCount: 6, edge: .right, verticalPosition: 0.5,
        )
        let right = SidebarLayout.bubbleFrame(
            railFrame: rightRail, itemIndex: 0, bubbleSize: size, visibleFrame: visible, edge: .right,
        )
        XCTAssertEqual(right.maxX, rightRail.minX - SidebarLayout.bubbleGap)
        XCTAssertEqual(right.width, size.width)
        XCTAssertEqual(right.height, size.height)

        let leftRail = SidebarLayout.railFrame(
            visibleFrame: visible, itemCount: 6, edge: .left, verticalPosition: 0.5,
        )
        let left = SidebarLayout.bubbleFrame(
            railFrame: leftRail, itemIndex: 0, bubbleSize: size, visibleFrame: visible, edge: .left,
        )
        XCTAssertEqual(left.minX, leftRail.maxX + SidebarLayout.bubbleGap)

        // A short screen forces the bubble to be clamped rather than centered.
        let shortScreen = NSRect(x: 0, y: 0, width: 1440, height: 300)
        let shortRail = SidebarLayout.railFrame(
            visibleFrame: shortScreen, itemCount: 6, edge: .right, verticalPosition: 0.5,
        )
        let clamped = SidebarLayout.bubbleFrame(
            railFrame: shortRail, itemIndex: 5, bubbleSize: size, visibleFrame: shortScreen, edge: .right,
        )
        XCTAssertGreaterThanOrEqual(clamped.minY, shortScreen.minY + SidebarLayout.bubbleGap)
        XCTAssertLessThanOrEqual(clamped.maxY, shortScreen.maxY - SidebarLayout.bubbleGap)
    }

    func testSidebarSparklineNormalizesClosesAndKeepsFlatSeriesVisible() {
        let rising = SidebarLayout.sparklineNormalized(values: [10, 12, 14].map { Decimal($0) })
        XCTAssertEqual(rising, [0, 0.5, 1])

        let flat = SidebarLayout.sparklineNormalized(values: [7, 7, 7].map { Decimal($0) })
        XCTAssertEqual(flat, [0.5, 0.5, 0.5])

        XCTAssertTrue(SidebarLayout.sparklineNormalized(values: []).isEmpty)
    }

    func testPreferencesStoreDistinguishesMissingAndCorruptData() throws {
        try withTemporaryDefaults { defaults in
            let store = PreferencesStore(defaults: defaults)

            XCTAssertEqual(try store.load(), .defaults)

            defaults.set(Data("not-json".utf8), forKey: "candlebar.preferences.v1")
            XCTAssertThrowsError(try store.load())
        }
    }

    func testPreferencesStoreRoundTrips() throws {
        try withTemporaryDefaults { defaults in
            let store = PreferencesStore(defaults: defaults)
            var preferences = AppPreferences.defaults
            preferences.compactMenuBar = true

            try store.save(preferences)

            XCTAssertEqual(try store.load(), preferences)
        }
    }

    func testKeychainReadStatusDistinguishesMissingFromFailure() throws {
        XCTAssertNil(try KeychainService.data(item: nil, status: errSecItemNotFound))

        let expected = Data("credentials".utf8)
        XCTAssertEqual(try KeychainService.data(item: expected as CFData, status: errSecSuccess), expected)

        XCTAssertThrowsError(try KeychainService.data(item: nil, status: errSecAuthFailed))
        XCTAssertThrowsError(try KeychainService.data(item: "unexpected" as CFString, status: errSecSuccess))
    }

    func testKeychainDeleteStatusAllowsMissingButSurfacesFailure() throws {
        XCTAssertNoThrow(try KeychainService.validateDeleteStatus(errSecSuccess))
        XCTAssertNoThrow(try KeychainService.validateDeleteStatus(errSecItemNotFound))
        XCTAssertThrowsError(try KeychainService.validateDeleteStatus(errSecAuthFailed))
    }

    func testKeychainErrorStatusIsLocalized() {
        XCTAssertEqual(LocalizedCopy.apiKeyStatusText("KEYCHAIN ERROR", language: .english), "KEYCHAIN ERROR")
        XCTAssertEqual(LocalizedCopy.apiKeyStatusText("KEYCHAIN ERROR", language: .chinese), "钥匙串错误")
    }

    func testIntradayIntervalSlotsMatchFullTradingDay() {
        XCTAssertEqual(IntradayInterval.fifteenMinutes.slotsPerDay, 96)
        XCTAssertEqual(IntradayInterval.thirtyMinutes.slotsPerDay, 48)
        XCTAssertEqual(IntradayInterval.oneHour.slotsPerDay, 24)
    }

    func testMenuBarLabelIncludesPriceOrExplicitMissingValue() {
        let item = WatchSymbol(symbol: "BTCUSDT", market: .spot)
        let ticker = TickerSnapshot(
            symbol: "BTCUSDT",
            market: .spot,
            lastPrice: Decimal(string: "123.45"),
            updatedAt: Date(timeIntervalSince1970: 100),
            status: .live,
            message: nil,
        )

        XCTAssertEqual(
            MenuBarLabelFormatter.text(item: item, ticker: nil, percentChange: nil, compact: false, decimalPlaces: 2),
            "BTC --",
        )
        XCTAssertEqual(
            MenuBarLabelFormatter.text(
                item: item,
                ticker: ticker,
                percentChange: Decimal(string: "5"),
                compact: false,
                decimalPlaces: 2,
            ),
            "BTC 123.45 +5.00%",
        )
    }

    func testMainPanelAlignmentClampsToTargetDisplayVisibleFrame() {
        let secondaryVisibleFrame = NSRect(x: 1440, y: 0, width: 1440, height: 900)
        let frame = MainPanelLayout.alignedFrame(
            currentFrame: NSRect(x: 0, y: 0, width: 400, height: 590),
            anchorX: 1500,
            topY: 880,
            visibleFrame: secondaryVisibleFrame,
        )

        XCTAssertEqual(frame.origin.x, secondaryVisibleFrame.minX + MainPanelLayout.screenEdgeInset)
        XCTAssertGreaterThanOrEqual(frame.minX, secondaryVisibleFrame.minX)
        XCTAssertLessThanOrEqual(frame.maxX, secondaryVisibleFrame.maxX)
    }

    func testMainPanelKeepsMenuBarGapWithoutTopInset() {
        let visible = NSRect(x: 0, y: 0, width: 1440, height: 900)
        // A status item sitting right under the menu bar anchors the panel top
        // at `visible.maxY - menuBarGap`; nothing may push it further down.
        let topY = visible.maxY - MainPanelLayout.menuBarGap
        let frame = MainPanelLayout.alignedFrame(
            currentFrame: NSRect(x: 0, y: 0, width: 400, height: 590),
            anchorX: visible.midX,
            topY: topY,
            visibleFrame: visible,
        )

        XCTAssertEqual(frame.maxY, topY)
        XCTAssertGreaterThanOrEqual(frame.minY, visible.minY)
    }

    func testTickerFreshness() {
        let ticker = TickerSnapshot(
            symbol: "BTCUSDT",
            market: .spot,
            lastPrice: 100,
            updatedAt: Date(timeIntervalSince1970: 100),
            status: .live,
            message: nil,
        )

        let slow = ticker.applyingFreshness(now: Date(timeIntervalSince1970: 115))
        XCTAssertEqual(slow.status, .warning)
        XCTAssertEqual(slow.message, "SLOW 15S")

        let stale = ticker.applyingFreshness(now: Date(timeIntervalSince1970: 135))
        XCTAssertEqual(stale.status, .stale)
        XCTAssertEqual(stale.message, "STALE 35S")
    }

    func testUTCTradingDayUsesUTCStart() {
        let date = Date(timeIntervalSince1970: 1_788_012_345)
        let start = UTCTradingDay.start(of: date)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = calendar.dateComponents([.hour, .minute, .second], from: start)
        XCTAssertEqual(components.hour, 0)
        XCTAssertEqual(components.minute, 0)
        XCTAssertEqual(components.second, 0)
    }

    func testIntradaySeriesPercentUsesBaselineOpenAndCurrentPrice() {
        let series = IntradaySeries(
            symbol: "BTCUSDT",
            market: .spot,
            dayStart: Date(timeIntervalSince1970: 100),
            candles: [
                IntradayCandle(
                    openTime: Date(timeIntervalSince1970: 100),
                    open: 100,
                    high: 102,
                    low: 99,
                    close: 101,
                ),
            ],
            updatedAt: Date(timeIntervalSince1970: 110),
            status: .live,
            message: nil,
        )

        XCTAssertEqual(series.percentChange(currentPrice: 105), 5)
        XCTAssertEqual(series.percentChange(currentPrice: nil), 1)
    }

    func testBinanceKlinePayloadDecodesArrayShape() throws {
        let json = """
        [
          [
            1788019200000,
            "100.0",
            "110.0",
            "95.0",
            "105.0",
            "999",
            1788020099999
          ]
        ]
        """
        let payloads = try JSONDecoder().decode([BinanceKlinePayload].self, from: Data(json.utf8))

        XCTAssertEqual(payloads.first?.openTime, 1_788_019_200_000)
        XCTAssertEqual(payloads.first?.open, "100.0")
        XCTAssertEqual(payloads.first?.high, "110.0")
        XCTAssertEqual(payloads.first?.low, "95.0")
        XCTAssertEqual(payloads.first?.close, "105.0")
    }

    func testIntradayChartKeepsGapForMissingCandleSlot() {
        let start = Date(timeIntervalSince1970: 1_788_019_200)
        let series = IntradaySeries(
            symbol: "BTCUSDT",
            market: .spot,
            dayStart: start,
            candles: [
                IntradayCandle(
                    openTime: start,
                    open: 100,
                    high: 101,
                    low: 99,
                    close: 100,
                ),
                IntradayCandle(
                    openTime: start.addingTimeInterval(IntradayInterval.fifteenMinutes.seconds * 2),
                    open: 100,
                    high: 103,
                    low: 98,
                    close: 102,
                ),
            ],
            updatedAt: start.addingTimeInterval(IntradayInterval.fifteenMinutes.seconds * 2),
            status: .live,
            message: nil,
        )

        let chart = IntradayChartData(series: series, currentPrice: nil)
        let leadSlots = Array(chart.visibleCandleSlots.prefix(3))

        XCTAssertEqual(chart.visibleCandleSlots.count, 96)
        XCTAssertNotNil(leadSlots[0])
        XCTAssertNil(leadSlots[1])
        XCTAssertNotNil(leadSlots[2])
    }

    func testIntradayChartShowsFullDayCandleSlots() {
        let start = Date(timeIntervalSince1970: 1_788_019_200)
        let latestOpenTime = start.addingTimeInterval(IntradayInterval.fifteenMinutes.seconds * 50)
        let series = IntradaySeries(
            symbol: "BTCUSDT",
            market: .spot,
            dayStart: start,
            candles: [
                IntradayCandle(
                    openTime: start,
                    open: 100,
                    high: 101,
                    low: 99,
                    close: 100,
                ),
                IntradayCandle(
                    openTime: latestOpenTime,
                    open: 100,
                    high: 106,
                    low: 98,
                    close: 105,
                ),
            ],
            updatedAt: latestOpenTime,
            status: .live,
            message: nil,
        )

        let chart = IntradayChartData(series: series, currentPrice: nil)

        XCTAssertEqual(chart.visibleCandleSlots.count, 96)
        XCTAssertEqual(chart.visibleCandleSlots.first??.openTime, start)
        XCTAssertEqual(chart.visibleCandleSlots[50]?.openTime, latestOpenTime)
    }

    func testIntradayChartUsesSeriesIntervalSlots() {
        let start = Date(timeIntervalSince1970: 1_788_019_200)
        let laterOpenTime = start.addingTimeInterval(IntradayInterval.thirtyMinutes.seconds * 20)
        let series = IntradaySeries(
            symbol: "BTCUSDT",
            market: .spot,
            interval: .thirtyMinutes,
            dayStart: start,
            candles: [
                IntradayCandle(
                    openTime: start,
                    open: 100,
                    high: 101,
                    low: 99,
                    close: 100,
                ),
                IntradayCandle(
                    openTime: laterOpenTime,
                    open: 100,
                    high: 106,
                    low: 98,
                    close: 105,
                ),
            ],
            updatedAt: laterOpenTime,
            status: .live,
            message: nil,
        )

        let chart = IntradayChartData(series: series, currentPrice: nil)

        XCTAssertEqual(chart.visibleCandleSlots.count, 48)
        XCTAssertEqual(chart.visibleCandleSlots[20]?.openTime, laterOpenTime)
    }

    func testIntradayChartElapsedDayModeUsesOnlyElapsedSlots() {
        let start = Date(timeIntervalSince1970: 1_788_019_200)
        let latestOpenTime = start.addingTimeInterval(IntradayInterval.fifteenMinutes.seconds * 20)
        let series = IntradaySeries(
            symbol: "BTCUSDT",
            market: .spot,
            dayStart: start,
            candles: [
                IntradayCandle(
                    openTime: start,
                    open: 100,
                    high: 101,
                    low: 99,
                    close: 100,
                ),
                IntradayCandle(
                    openTime: latestOpenTime,
                    open: 100,
                    high: 106,
                    low: 98,
                    close: 105,
                ),
            ],
            updatedAt: latestOpenTime,
            status: .live,
            message: nil,
        )

        let chart = IntradayChartData(series: series, currentPrice: nil, displayMode: .elapsedDay)

        XCTAssertEqual(chart.visibleCandleSlots.count, 21)
        XCTAssertEqual(chart.visibleCandleSlots.first??.openTime, start)
        XCTAssertEqual(chart.visibleCandleSlots.last??.openTime, latestOpenTime)
    }

    func testBinanceKlineQueryUsesSelectedInterval() {
        let item = WatchSymbol(symbol: "BTCUSDT", market: .spot)
        let service = BinanceKlineService()
        let now = Date(timeIntervalSince1970: 1_788_024_600)
        let values = Dictionary(
            uniqueKeysWithValues: service
                .intradayQueryItems(for: item, interval: .oneHour, now: now)
                .map { ($0.name, $0.value ?? "") },
        )

        XCTAssertEqual(values["symbol"], "BTCUSDT")
        XCTAssertEqual(values["interval"], "1h")
        XCTAssertEqual(values["limit"], "24")
    }

    func testIncomeHistoryQueryItemsUseSymbolTypeAndWindow() {
        let service = BinanceAccountService()
        let items = service.incomeHistoryQueryItems(
            symbol: "BTCUSDT",
            incomeType: "REALIZED_PNL",
            startTime: 1_775_116_601_000,
            endTime: 1_782_892_601_000,
        )
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })

        XCTAssertEqual(values["symbol"], "BTCUSDT")
        XCTAssertEqual(values["incomeType"], "REALIZED_PNL")
        XCTAssertEqual(values["startTime"], "1775116601000")
        XCTAssertEqual(values["endTime"], "1782892601000")
        XCTAssertEqual(values["limit"], "1000")
    }

    func testFuturesIncomeUsesNinetyDayNetRealizedPnLAndFundingOnly() async {
        MockURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))

        MockURLProtocol.handler = { request in
            let url = try XCTUnwrap(request.url)
            let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
            let query = Dictionary(uniqueKeysWithValues: components.queryItems?.map { ($0.name, $0.value ?? "") } ?? [])
            MockURLProtocol.record(url: url, query: query)

            let body: String
            switch components.path {
            case "/api/v3/time":
                body = #"{"serverTime":1782892601000}"#
            case "/sapi/v1/asset/wallet/balance":
                body = #"[{"walletName":"Spot","balance":"100","activate":true}]"#
            case "/fapi/v3/positionRisk":
                body = """
                [{
                  "symbol": "BTCUSDT",
                  "positionAmt": "1",
                  "entryPrice": "100",
                  "breakEvenPrice": "99",
                  "markPrice": "110",
                  "unRealizedProfit": "10",
                  "notional": "110",
                  "positionInitialMargin": "22",
                  "liquidationPrice": "50",
                  "leverage": "5",
                  "positionSide": "LONG"
                }]
                """
            case "/fapi/v1/symbolConfig":
                body = #"[{"symbol":"BTCUSDT","leverage":5}]"#
            case "/dapi/v1/positionRisk":
                body = #"[]"#
            case "/fapi/v1/income":
                XCTAssertEqual(query["symbol"], "BTCUSDT")
                XCTAssertEqual(query["startTime"], "1775116601000")
                XCTAssertEqual(query["endTime"], "1782892601000")
                XCTAssertEqual(query["limit"], "1000")
                switch query["incomeType"] {
                case "REALIZED_PNL":
                    body = #"[{"symbol":"BTCUSDT","incomeType":"REALIZED_PNL","income":"340.34","time":1782892600000}]"#
                case "FUNDING_FEE":
                    body = #"[{"symbol":"BTCUSDT","incomeType":"FUNDING_FEE","income":"-29.62","time":1782892600000}]"#
                case "COMMISSION":
                    body = #"[{"symbol":"BTCUSDT","incomeType":"COMMISSION","income":"-1.09","time":1782892600000}]"#
                default:
                    body = #"[]"#
                }
            default:
                XCTFail("Unexpected request path: \(components.path)")
                body = #"{}"#
            }

            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"],
            )!
            return (response, Data(body.utf8))
        }

        let overview = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))

        XCTAssertEqual(overview.positions.first?.realizedPnL, Decimal(string: "309.63"))
        XCTAssertEqual(overview.positions.first?.fundingFee, Decimal(string: "-29.62"))
        XCTAssertEqual(MockURLProtocol.recordedIncomeTypes, ["COMMISSION", "FUNDING_FEE", "REALIZED_PNL"])
    }

    func testAccountTotalIncludesEveryWalletInBinanceOverview() async {
        MockURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))
        MockURLProtocol.handler = { request in
            if request.url?.path == "/sapi/v1/asset/wallet/balance" {
                let url = try XCTUnwrap(request.url)
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
                XCTAssertEqual(query?.first { $0.name == "quoteAsset" }?.value, "USDT")
                XCTAssertEqual(request.httpMethod, "GET")
                let body = #"[{"activate":true,"walletName":"Spot","balance":"1000"},{"activate":true,"walletName":"Funding","balance":"200"},{"activate":true,"walletName":"Earn","balance":"3000"},{"activate":true,"walletName":"USDⓈ-M Futures","balance":"400"},{"activate":true,"walletName":"COIN-M Futures","balance":"500"},{"activate":false,"walletName":"Options","balance":"0"},{"activate":true,"walletName":"New Wallet","balance":"6.25"}]"#
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
            return try Self.incomeStubHandler(request)
        }

        let overview = await service.validate(credentials: StoredAPIKey(apiKey: "wallet-test-key", secret: "secret"))

        XCTAssertEqual(overview.usdEstimatedValue, Decimal(string: "5106.25"))
        XCTAssertEqual(overview.usdtChange, 0)
        XCTAssertEqual(overview.changeBasis, .observation, "A midday baseline must not be labelled Today")
    }

    func testWalletOverviewFailureDoesNotPublishPartialSumAsTotal() async {
        MockURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))
        MockURLProtocol.handler = { request in
            if request.url?.path == "/sapi/v1/asset/wallet/balance" {
                let url = try XCTUnwrap(request.url)
                return (HTTPURLResponse(url: url, statusCode: 403, httpVersion: nil, headerFields: nil)!, Data("{}".utf8))
            }
            return try Self.incomeStubHandler(request)
        }

        let overview = await service.validate(credentials: StoredAPIKey(apiKey: "wallet-test-key", secret: "secret"))

        XCTAssertNil(overview.usdEstimatedValue)
        XCTAssertNil(overview.usdtChange)
        XCTAssertNotEqual(overview.status, .live)
    }

    func testWalletChangesRefreshAgainstPersistedMidnightBaseline() async throws {
        try await assertWalletChanges(baselineTime: 1_782_864_000_000, basis: .utcMidnight)
    }

    func testWalletChangesRefreshAgainstPersistedDaytimeObservation() async throws {
        try await assertWalletChanges(baselineTime: 1_782_864_000_000 + 3_600_000, basis: .observation)
    }

    private func assertWalletChanges(baselineTime: Int64, basis: AccountChangeBasis) async throws {
        MockURLProtocol.reset()
        let suite = "CandlebarWalletTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let baselineStore = AccountBaselineStore(defaults: defaults)
        _ = try baselineStore.baseline(
            wallets: [AccountWallet(name: "Spot", value: 80)],
            apiKey: "key", now: baselineTime,
        )
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: baselineStore)
        MockURLProtocol.handler = Self.incomeStubHandler

        let first = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))
        XCTAssertEqual(first.usdtChange, 20)
        XCTAssertEqual(first.usdtChangePercent, 25)
        XCTAssertEqual(first.wallets.first?.change, 20)
        XCTAssertEqual(first.changeBasis, basis)

        MockURLProtocol.handler = { request in
            if request.url?.path == "/sapi/v1/asset/wallet/balance" {
                let url = try XCTUnwrap(request.url)
                let body = #"[{"walletName":"Spot","balance":"60","activate":true}]"#
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
            }
            return try Self.incomeStubHandler(request)
        }
        let second = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))
        XCTAssertEqual(second.usdtChange, -20)
        XCTAssertEqual(second.usdtChangePercent, -25)
        XCTAssertEqual(second.wallets.first?.change, -20)
        XCTAssertEqual(second.changeBaselineAt, first.changeBaselineAt)
        XCTAssertEqual(second.changeBasis, basis)
    }

    func testMalformedOrEmptyWalletResponsesDoNotSilentlyBecomeZero() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        for body in [
            "[]",
            #"[{"walletName":"Spot","balance":"bad","activate":true}]"#,
            #"[{"walletName":"Spot","balance":"10 USDT","activate":true}]"#,
            #"[{"walletName":"Spot","balance":"1","activate":true},{"walletName":"Spot","balance":"2","activate":true}]"#,
        ] {
            MockURLProtocol.reset()
            MockURLProtocol.handler = { request in
                if request.url?.path == "/sapi/v1/asset/wallet/balance" {
                    let url = try XCTUnwrap(request.url)
                    return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data(body.utf8))
                }
                return try Self.incomeStubHandler(request)
            }
            let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))
            let overview = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))
            XCTAssertNil(overview.usdEstimatedValue)
            XCTAssertEqual(overview.status, .error)
        }
    }

    @MainActor
    func testSummaryRowsUseDailyChangesAndKeepEmptiedWalletVisible() {
        var overview = AccountOverview.notConfigured
        overview.usdEstimatedValue = 200
        overview.usdtChange = 10
        overview.usdtChangePercent = 5
        overview.wallets = [
            AccountWallet(name: "Spot", value: 0, change: -100),
            AccountWallet(name: "Earn", value: 200, change: 110),
            AccountWallet(name: "Funding", value: 0, change: 0),
        ]
        let view = AccountSummaryView(overview: overview, hideBalances: false, hideLowValueAccounts: true, language: .chinese, decimalPlaces: 2)
        XCTAssertEqual(view.rows.map(\.title), ["总计", "现货", "理财"])
        XCTAssertEqual(view.rows.map(\.change), [10, -100, 110])
        overview.usdtChange = nil
        overview.wallets = [AccountWallet(name: "Spot", value: 10)]
        let missing = AccountSummaryView(overview: overview, hideBalances: false, hideLowValueAccounts: true, language: .english, decimalPlaces: 2)
        XCTAssertNil(missing.rows[1].change)
    }

    func testObservationLabelsNeverClaimFullDayChange() {
        let date = Date(timeIntervalSince1970: 1_782_864_000 + 3600)
        XCTAssertEqual(LocalizedCopy.accountChangeColumns(.observation, language: .chinese), "余额 / 观察以来变化 · USDT")
        XCTAssertTrue(LocalizedCopy.accountBaselineText(date, basis: .observation, language: .chinese).contains("非完整今日变化"))
        XCTAssertTrue(LocalizedCopy.accountBaselineText(date, basis: .observation, language: .english).contains("Since 01:00:00 UTC"))
        XCTAssertEqual(LocalizedCopy.accountChangeColumns(.utcMidnight, language: .chinese), "余额 / 今日变化 (UTC) · USDT")
    }

    func testRepeatedAccountRefreshOnlyRefetchesIncomeOverlapWindow() async {
        MockURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))
        MockURLProtocol.handler = Self.incomeStubHandler

        let first = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))
        let firstStartTimes = MockURLProtocol.recordedIncomeStartTimes
        let second = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))
        let secondStartTimes = Array(MockURLProtocol.recordedIncomeStartTimes.dropFirst(firstStartTimes.count))

        XCTAssertEqual(Set(firstStartTimes), ["1775116601000"])
        XCTAssertEqual(Set(secondStartTimes), ["1782892301000"])
        XCTAssertEqual(second.positions.first?.realizedPnL, first.positions.first?.realizedPnL)
        XCTAssertEqual(second.positions.first?.fundingFee, first.positions.first?.fundingFee)
    }

    func testRepeatedIncomeRecordsAreDeduplicatedByTransactionID() async {
        MockURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))
        MockURLProtocol.handler = Self.incomeStubHandler

        _ = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))
        let overview = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))

        XCTAssertEqual(overview.positions.first?.realizedPnL, Decimal(string: "309.63"))
        XCTAssertEqual(overview.positions.first?.fundingFee, Decimal(string: "-29.62"))
    }

    func testChangingAccountDoesNotReuseAnotherAccountsIncomeCache() async {
        MockURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))
        MockURLProtocol.handler = Self.incomeStubHandler
        _ = await service.validate(credentials: StoredAPIKey(apiKey: "first", secret: "secret"))
        let firstCount = MockURLProtocol.recordedIncomeStartTimes.count
        MockURLProtocol.handler = { request in
            if request.url?.path == "/fapi/v1/income" {
                let url = try XCTUnwrap(request.url)
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                MockURLProtocol.record(url: url, query: Dictionary(uniqueKeysWithValues: query.map { ($0.name, $0.value ?? "") }))
                return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, Data("[]".utf8))
            }
            return try Self.incomeStubHandler(request)
        }
        let second = await service.validate(credentials: StoredAPIKey(apiKey: "second", secret: "secret"))
        XCTAssertEqual(second.positions.first?.realizedPnL, 0)
        XCTAssertEqual(Set(MockURLProtocol.recordedIncomeStartTimes.dropFirst(firstCount)), ["1775116601000"])
    }

    func testSigningClockAdvancesDuringSequentialAccountRequests() async {
        MockURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        let service = BinanceAccountService(session: URLSession(configuration: configuration), baselineStore: AccountBaselineStore(defaults: baselineDefaults))
        MockURLProtocol.handler = { request in
            if request.url?.path == "/sapi/v1/asset/wallet/balance" {
                Thread.sleep(forTimeInterval: 0.05)
            }
            if request.url?.path == "/fapi/v3/positionRisk" {
                let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
                let timestamp = query?.first { $0.name == "timestamp" }?.value.flatMap(Int64.init)
                XCTAssertGreaterThanOrEqual(timestamp ?? 0, 1_782_892_601_050)
            }
            return try Self.incomeStubHandler(request)
        }
        _ = await service.validate(credentials: StoredAPIKey(apiKey: "key", secret: "secret"))
    }

    private static let incomeStubHandler: @Sendable (URLRequest) throws -> (HTTPURLResponse, Data) = { request in
        let url = try XCTUnwrap(request.url)
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let query = Dictionary(uniqueKeysWithValues: components.queryItems?.map { ($0.name, $0.value ?? "") } ?? [])
        MockURLProtocol.record(url: url, query: query)

        let body: String
        switch components.path {
        case "/api/v3/time":
            body = #"{"serverTime":1782892601000}"#
        case "/sapi/v1/asset/wallet/balance":
            body = #"[{"walletName":"Spot","balance":"100","activate":true}]"#
        case "/fapi/v3/positionRisk":
            body = #"[{"symbol":"BTCUSDT","positionAmt":"1","markPrice":"110","unRealizedProfit":"10"}]"#
        case "/fapi/v1/symbolConfig":
            body = #"[{"symbol":"BTCUSDT","leverage":5}]"#
        case "/dapi/v1/positionRisk":
            body = #"[]"#
        case "/fapi/v1/income":
            switch query["incomeType"] {
            case "REALIZED_PNL":
                body = #"[{"symbol":"BTCUSDT","incomeType":"REALIZED_PNL","income":"340.34","time":1782892600000,"tranId":1}]"#
            case "FUNDING_FEE":
                body = #"[{"symbol":"BTCUSDT","incomeType":"FUNDING_FEE","income":"-29.62","time":1782892600000,"tranId":2}]"#
            case "COMMISSION":
                body = #"[{"symbol":"BTCUSDT","incomeType":"COMMISSION","income":"-1.09","time":1782892600000,"tranId":3}]"#
            default:
                body = #"[]"#
            }
        default:
            XCTFail("Unexpected request path: \(components.path)")
            body = #"{}"#
        }

        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"],
        )!
        return (response, Data(body.utf8))
    }

    func testPositionPnLRatioUsesInitialMarginROI() {
        let long = FuturesPosition(
            market: .usdMFutures,
            symbol: "BTCUSDT",
            side: "LONG",
            quantity: 2,
            entryPrice: 100,
            markPrice: 110,
            breakevenPrice: nil,
            unrealizedPnL: 10,
            realizedPnL: nil,
            fundingFee: nil,
            notional: 200,
            positionInitialMargin: 40,
            liquidationPrice: nil,
            leverage: "5",
        )
        let short = FuturesPosition(
            market: .usdMFutures,
            symbol: "BTCUSDT",
            side: "SHORT",
            quantity: -2,
            entryPrice: 100,
            markPrice: 90,
            breakevenPrice: nil,
            unrealizedPnL: 10,
            realizedPnL: nil,
            fundingFee: nil,
            notional: -200,
            positionInitialMargin: 40,
            liquidationPrice: nil,
            leverage: "5",
        )

        XCTAssertEqual(long.pnlRatio, 25)
        XCTAssertEqual(short.pnlRatio, 25)
        XCTAssertEqual(short.displayNotional, 200)
    }

    func testPositionDisplayLeverageAddsSuffix() {
        let position = FuturesPosition(
            market: .usdMFutures,
            symbol: "BTCUSDT",
            side: "LONG",
            quantity: 1,
            entryPrice: 100,
            markPrice: 110,
            breakevenPrice: nil,
            unrealizedPnL: 10,
            realizedPnL: nil,
            fundingFee: nil,
            notional: nil,
            positionInitialMargin: nil,
            liquidationPrice: nil,
            leverage: "5",
        )

        XCTAssertEqual(position.displayLeverage, "5x")
    }

    func testPositionDirectionUsesQuantity() {
        let long = FuturesPosition(
            market: .usdMFutures,
            symbol: "BTCUSDT",
            side: "BOTH",
            quantity: 1,
            entryPrice: nil,
            markPrice: nil,
            breakevenPrice: nil,
            unrealizedPnL: nil,
            realizedPnL: nil,
            fundingFee: nil,
            notional: nil,
            positionInitialMargin: nil,
            liquidationPrice: nil,
            leverage: nil,
        )
        let short = FuturesPosition(
            market: .usdMFutures,
            symbol: "BTCUSDT",
            side: "BOTH",
            quantity: -1,
            entryPrice: nil,
            markPrice: nil,
            breakevenPrice: nil,
            unrealizedPnL: nil,
            realizedPnL: nil,
            fundingFee: nil,
            notional: nil,
            positionInitialMargin: nil,
            liquidationPrice: nil,
            leverage: nil,
        )

        XCTAssertTrue(long.isLong)
        XCTAssertFalse(short.isLong)
    }

    func testLocalizedPositionIncomeLabels() {
        XCTAssertEqual(LocalizedCopy.text(.positionRealizedPnL, language: .english), "RPNL")
        XCTAssertEqual(LocalizedCopy.text(.positionRealizedPnL, language: .chinese), "已实现盈亏")
        XCTAssertEqual(LocalizedCopy.text(.positionFundingFee, language: .english), "FUNDING")
        XCTAssertEqual(LocalizedCopy.text(.positionFundingFee, language: .chinese), "资金费")
    }

    func testExchangeSymbolMatchesSymbolBaseQuoteAndPair() {
        let symbol = ExchangeSymbol(
            symbol: "BTCUSDT",
            market: .spot,
            baseAsset: "BTC",
            quoteAsset: "USDT",
        )

        XCTAssertTrue(symbol.matches("btc"))
        XCTAssertTrue(symbol.matches("usdt"))
        XCTAssertTrue(symbol.matches("btc/usdt"))
        XCTAssertFalse(symbol.matches("eth"))
    }

    func testExchangeSymbolSearchPreservesOrderLimitAndMarketSpecificExclusions() {
        let catalog = (0..<20).map { index in
            ExchangeSymbol(symbol: "COIN\(index)USDT", market: .spot, baseAsset: "COIN\(index)", quoteAsset: "USDT")
        }
        let watchlist = [
            WatchSymbol(symbol: "COIN0USDT", market: .spot),
            WatchSymbol(symbol: "COIN1USDT", market: .usdMFutures),
            WatchSymbol(symbol: "COIN2USDT", market: .spot),
        ]

        let results = ExchangeSymbol.search(catalog, query: " usdt ", watchlist: watchlist)
        XCTAssertEqual(results.map(\.symbol), ["COIN1USDT"] + (3...13).map { "COIN\($0)USDT" })
        XCTAssertEqual(ExchangeSymbol.search(catalog, query: " coin/18-usdt ", watchlist: watchlist), [catalog[18]])
        XCTAssertEqual(ExchangeSymbol.search(catalog, query: "", watchlist: watchlist), results)
        XCTAssertTrue(ExchangeSymbol.search(catalog, query: "missing", watchlist: watchlist).isEmpty)
    }

    func testExchangeSymbolSearchMatchesBaseQuoteAndPair() {
        let symbol = ExchangeSymbol(symbol: "FUTURE", market: .coinMFutures, baseAsset: "BTC", quoteAsset: "USD")
        for query in ["future", "btc", "usd", "btc/usd"] {
            XCTAssertEqual(ExchangeSymbol.search([symbol], query: query, watchlist: []), [symbol])
        }
    }

    func testDiagnosticsReportIncludesStateWithoutSecretFields() {
        let report = DiagnosticsReport(
            generatedAt: Date(timeIntervalSince1970: 100),
            preferences: AppPreferences.defaults,
            tickers: [
                "spot:BTCUSDT": TickerSnapshot(
                    symbol: "BTCUSDT",
                    market: .spot,
                    lastPrice: 100,
                    updatedAt: Date(timeIntervalSince1970: 90),
                    status: .live,
                    message: nil,
                ),
            ],
            accountOverview: .notConfigured,
            apiKeyState: APIKeyState(hasKey: true, statusText: "KEY STORED"),
            lastError: "HTTP 429",
        )
        let text = report.redactedText

        XCTAssertTrue(text.contains("KEY STORED"))
        XCTAssertTrue(text.contains("HTTP 429"))
        XCTAssertTrue(text.contains("BTCUSDT"))
        XCTAssertFalse(text.localizedCaseInsensitiveContains("secret"))
        XCTAssertFalse(text.localizedCaseInsensitiveContains("signature"))
    }

    func testAppVersionComparesSemverTags() {
        XCTAssertLessThan(AppVersion("v0.1.0"), AppVersion("0.1.1"))
        XCTAssertLessThan(AppVersion("1.9.9"), AppVersion("1.10.0"))
        XCTAssertEqual(AppVersion("1.2"), AppVersion("1.2.0"))
    }

    private func withTemporaryDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suiteName = "CandlebarTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try body(defaults)
    }
}

private final class MockURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (HTTPURLResponse, Data)

    private static let state = MockURLProtocolState()

    static var handler: Handler? {
        get { state.handler }
        set { state.handler = newValue }
    }

    static var recordedIncomeTypes: [String] {
        state.recordedIncomeTypes
    }

    static var recordedIncomeStartTimes: [String] {
        state.recordedIncomeStartTimes
    }

    static func reset() {
        state.reset()
    }

    static func record(url: URL, query: [String: String]) {
        state.record(url: url, query: query)
    }

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        do {
            let handler = try XCTUnwrap(Self.handler)
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class MockURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [(url: URL, query: [String: String])] = []
    private var currentHandler: MockURLProtocol.Handler?

    var handler: MockURLProtocol.Handler? {
        get { lock.withLock { currentHandler } }
        set { lock.withLock { currentHandler = newValue } }
    }

    var recordedIncomeTypes: [String] {
        lock.withLock {
            requests
                .filter { $0.url.path == "/fapi/v1/income" }
                .compactMap { $0.query["incomeType"] }
                .sorted()
        }
    }

    var recordedIncomeStartTimes: [String] {
        lock.withLock {
            requests
                .filter { $0.url.path == "/fapi/v1/income" }
                .compactMap { $0.query["startTime"] }
        }
    }

    func reset() {
        lock.withLock {
            requests = []
            currentHandler = nil
        }
    }

    func record(url: URL, query: [String: String]) {
        lock.withLock {
            requests.append((url: url, query: query))
        }
    }
}
