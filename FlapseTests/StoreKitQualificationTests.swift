#if targetEnvironment(simulator)
import StoreKit
import StoreKitTest
import XCTest
@testable import Flapse

@MainActor
final class StoreKitQualificationTests: XCTestCase {
    func testLocalTrialAndEntitlementExpiry() async throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_STOREKIT"] == "1" else {
            throw XCTSkip("Enable only on an isolated simulator with Xcode StoreKit Testing available.")
        }
        continueAfterFailure = false
        let configuration = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Products", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: configuration)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }

        let store = StoreService()
        for attempt in 0..<5 {
            await store.loadProducts()
            if !store.packages.isEmpty { break }
            if attempt < 4 { try await Task.sleep(for: .milliseconds(500)) }
        }
        await store.refreshEntitlements()
        XCTAssertEqual(Set(store.packages.map(\.id)), Set(StoreProduct.allCases.map(\.rawValue)))
        XCTAssertFalse(store.entitlementActive)
        let monthly = try XCTUnwrap(store.packages.first { $0.id == StoreProduct.monthly.rawValue })
        XCTAssertTrue(monthly.hasTrial)
        XCTAssertNotNil(monthly.billingPeriod)
        XCTAssertFalse(try XCTUnwrap(store.packages.first { $0.id == StoreProduct.lifetime.rawValue }).hasTrial)

        let purchase = try await session.buyProduct(identifier: monthly.id, options: [])
        XCTAssertEqual(purchase.environment, .xcode, "Only local StoreKit transactions qualify.")
        XCTAssertEqual(purchase.productID, monthly.id)
        if #available(iOS 17.2, *) {
            XCTAssertEqual(purchase.offer?.paymentMode, .freeTrial, "Eligibility alone does not prove a trial was applied.")
        }
        let active = try await waitForEntitlement(true, store: store)
        let expiry = purchase.expirationDate?.description ?? "unavailable"
        XCTAssertTrue(active, "Local purchase did not become a verified current entitlement; expiration: \(expiry).")
        await store.loadProducts()
        XCTAssertFalse(try XCTUnwrap(store.packages.first { $0.id == monthly.id }).hasTrial)

        let reopened = StoreService()
        await reopened.refreshEntitlements()
        XCTAssertTrue(reopened.entitlementActive)
        try session.expireSubscription(productIdentifier: monthly.id)
        let expired = try await waitForEntitlement(false, store: reopened)
        XCTAssertTrue(expired, "Expired local subscription stayed entitled.")
    }

    func testLocalLifetimeRefundRevokesPro() async throws {
        guard ProcessInfo.processInfo.environment["FLAPSE_QA_STOREKIT"] == "1" else {
            throw XCTSkip("Enable only on an isolated simulator with Xcode StoreKit Testing available.")
        }
        let configuration = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Products", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: configuration)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer {
            session.clearTransactions()
            session.resetToDefaultState()
        }
        let store = StoreService()
        await store.loadProducts()
        let product = try XCTUnwrap(store.packages.first { $0.id == StoreProduct.lifetime.rawValue })
        XCTAssertFalse(product.hasTrial)
        XCTAssertNil(product.billingPeriod)
        let transaction = try await session.buyProduct(identifier: product.id, options: [])
        XCTAssertEqual(transaction.environment, .xcode)
        let active = try await waitForEntitlement(true, store: store)
        XCTAssertTrue(active)
        try session.refundTransaction(identifier: UInt(transaction.id))
        let refunded = try await waitForEntitlement(false, store: store)
        XCTAssertTrue(refunded)
    }

    // The StoreKit daemon may publish changes after the test-session call returns.
    private func waitForEntitlement(_ expected: Bool, store: StoreService) async throws -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(5)
        repeat {
            await store.refreshEntitlements()
            if store.entitlementActive == expected { return true }
            try await Task.sleep(for: .milliseconds(200))
        } while clock.now < deadline
        return false
    }
}
#endif
