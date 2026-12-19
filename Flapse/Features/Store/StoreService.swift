import StoreKit
import Foundation

/// Mağaza/yetki katmanına erişimin tek kapısı. Arayüz ve ViewModel'lar bunu tanır;
/// testte sahte (fake) bir implementasyon enjekte edilebilir.
@MainActor
protocol StoreServiceProtocol: AnyObject {
    var packages: [StorePackage] { get }
    var isPro: Bool { get }
    func loadProducts() async
    func purchase(_ package: StorePackage) async throws -> Bool
    func restore() async throws
}

/// StoreKit 2 tabanlı gerçek mağaza servisi. Baştan sona async/await.
@MainActor
@Observable
final class StoreService: StoreServiceProtocol {

    private(set) var packages: [StorePackage] = []

    /// StoreKit'ten türetilen gerçek satın alma durumu.
    private(set) var entitlementActive = false

    /// Uygulamanın her yerinde okunan tek doğruluk kaynağı.
    ///
    /// Yayın sürümünde Pro yalnızca doğrulanmış StoreKit yetkisiyle açılır.
    var isPro: Bool {
        #if DEBUG
        entitlementActive || debugProOverrideActive
        #else
        entitlementActive
        #endif
    }

    #if DEBUG
    private static let debugProOverrideKey = "debug.store.proOverride"
    private(set) var debugProOverrideActive = UserDefaults.standard.bool(forKey: debugProOverrideKey)

    @discardableResult
    func toggleDebugProOverride() -> Bool {
        debugProOverrideActive.toggle()
        UserDefaults.standard.set(debugProOverrideActive, forKey: Self.debugProOverrideKey)
        return debugProOverrideActive
    }
    #endif

    private var storeProducts: [Product] = []   // satın alma için Product'ları içeride tutuyoruz
    @ObservationIgnored nonisolated(unsafe) private var updatesTask: Task<Void, Never>?

    init() {
        // Uygulama açıkken DIŞARIDA olan işlemleri (yenileme, başka cihaz, iade, "Ask to Buy"
        // onayı) yakalamak için Transaction.updates'i sürekli dinliyoruz.
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                await self?.handle(update)
            }
        }
    }

    deinit { updatesTask?.cancel() }

    func loadProducts() async {
        do {
            let products = try await Product.products(for: StoreProduct.allCases.map(\.rawValue))
            let order = StoreProduct.allCases.map(\.rawValue)
            storeProducts = products.sorted {
                (order.firstIndex(of: $0.id) ?? .max) < (order.firstIndex(of: $1.id) ?? .max)
            }
            var built: [StorePackage] = []
            for product in storeProducts {
                var trialLength: String?
                if let subscription = product.subscription,
                   let offer = subscription.introductoryOffer,
                   offer.paymentMode == .freeTrial,
                   await subscription.isEligibleForIntroOffer {
                    trialLength = Self.description(for: offer.period, count: offer.periodCount)
                }
                built.append(StorePackage(
                    id: product.id,
                    displayName: product.displayName,
                    displayPrice: product.displayPrice,
                    trialLength: trialLength,
                    billingPeriod: product.subscription.flatMap { Self.description(for: $0.subscriptionPeriod) }
                ))
            }
            packages = built
        } catch {
            storeProducts = []
            packages = []
        }
    }

    private static func description(for period: Product.SubscriptionPeriod, count: Int = 1) -> String? {
        let unit: Calendar.Component
        switch period.unit {
        case .day: unit = .day
        case .week: unit = .weekOfMonth
        case .month: unit = .month
        case .year: unit = .year
        @unknown default: return nil
        }
        var components = DateComponents()
        components.setValue(period.value * count, for: unit)
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = AppLanguage.currentLocale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        return formatter.string(from: components)
    }

    func purchase(_ package: StorePackage) async throws -> Bool {
        if storeProducts.isEmpty { await loadProducts() }
        guard let product = storeProducts.first(where: { $0.id == package.id }) else {
            throw StoreError.productUnavailable
        }

        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            await refreshEntitlements()
            await transaction.finish()   // içeriği teslim ettiğimizi StoreKit'e bildiriyoruz
            return true
        case .userCancelled:
            return false
        case .pending:
            throw StoreError.purchasePending
        @unknown default:
            return false
        }
    }

    func restore() async throws {
        // StoreKit 2 yetkileri çoğunlukla kendiliğinden eşitler; "Geri Yükle" düğmesi
        // esasen bir senkron tetikler.
        try await AppStore.sync()
        await refreshEntitlements()
    }

    /// Kullanıcının ŞU AN sahip olduğu hak(lar)dan Pro durumunu türetir.
    /// "isPro"u biz kalıcı saklamıyoruz; her zaman StoreKit'ten okuyoruz — en sağlam yol.
    func refreshEntitlements() async {
        var active = false
        for await result in Transaction.currentEntitlements {
            guard let transaction = try? checkVerified(result) else { continue }
            let isOurProduct = StoreProduct(rawValue: transaction.productID) != nil
            if isOurProduct, transaction.revocationDate == nil {
                active = true   // bizim ürünümüz ve iade/iptal edilmemiş
            }
        }
        entitlementActive = active
    }

    private func handle(_ result: VerificationResult<Transaction>) async {
        guard let transaction = try? checkVerified(result) else { return }
        await refreshEntitlements()
        await transaction.finish()
    }

    /// StoreKit işlemleri kriptografik olarak doğrular. Doğrulanmamış bir işleme asla güvenmiyoruz.
    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe):  return safe
        case .unverified:          throw StoreError.failedVerification
        }
    }
}
