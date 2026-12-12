import Foundation
import StoreKit
import Combine

@MainActor
public final class StoreKitManager: ObservableObject {
    public static let shared = StoreKitManager()
    
    public static let weeklyProductID = "tbh_pro_week"
    public static let monthlyProductID = "tbh_pro_month"
    public static let allProductIDs: Set<String> = [weeklyProductID, monthlyProductID]
    
    @Published public private(set) var products: [Product] = []
    @Published public private(set) var weeklyProduct: Product?
    @Published public private(set) var monthlyProduct: Product?
    
    @Published public private(set) var isProActive: Bool = false
    @Published public private(set) var isPurchasing: Bool = false
    @Published public private(set) var errorMessage: String?
    
    private var transactionListenerTask: Task<Void, Never>?
    
    private init() {
        self.isProActive = LocalUserStore.isSubscriptionActive
        self.transactionListenerTask = listenForTransactions()
        Task {
            await loadProducts()
            await updateSubscriptionStatus()
        }
    }
    
    deinit {
        transactionListenerTask?.cancel()
    }
    
    // MARK: - Transaction Updates Listener
    private func listenForTransactions() -> Task<Void, Never> {
        Task.detached {
            for await result in Transaction.updates {
                do {
                    let transaction = try self.checkVerified(result)
                    await self.handle(transaction: transaction)
                    await transaction.finish()
                } catch {
                    print("Transaction verification failed: \(error)")
                }
            }
        }
    }
    
    // MARK: - Load Products
    public func loadProducts() async {
        do {
            let loaded = try await Product.products(for: Self.allProductIDs)
            self.products = loaded
            self.weeklyProduct = loaded.first { $0.id == Self.weeklyProductID }
            self.monthlyProduct = loaded.first { $0.id == Self.monthlyProductID }
        } catch {
            print("Failed to load products: \(error)")
        }
    }
    
    // MARK: - Purchase
    public func purchase(product: Product) async throws -> Bool {
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        
        let result = try await product.purchase()
        
        switch result {
        case .success(let verification):
            let transaction = try checkVerified(verification)
            await handle(transaction: transaction)
            await transaction.finish()
            return true
            
        case .userCancelled:
            return false
            
        case .pending:
            return false
            
        @unknown default:
            return false
        }
    }
    
    // MARK: - Restore Purchases
    public func restorePurchases() async {
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        
        do {
            try await AppStore.sync()
            await updateSubscriptionStatus()
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
    
    // MARK: - Status Verification
    public func updateSubscriptionStatus() async {
        var hasActivePro = false
        
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if Self.allProductIDs.contains(transaction.productID) {
                    if transaction.revocationDate == nil {
                        hasActivePro = true
                        await handle(transaction: transaction)
                        break
                    }
                }
            }
        }
        
        self.isProActive = hasActivePro
        LocalUserStore.isSubscriptionActive = hasActivePro
    }
    
    private func handle(transaction: Transaction) async {
        self.isProActive = true
        LocalUserStore.isSubscriptionActive = true
        
        if let userId = SB.currentUserId {
            _ = await Backend.updateUserSubscription(
                userId, active: true, provider: "apple_storekit_2",
                productId: transaction.productID, reference: String(transaction.id))
        }
    }
    
    private nonisolated func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            throw error
        case .verified(let safe):
            return safe
        }
    }
    
    // MARK: - Price Helpers
    public var weeklyPriceDisplay: String {
        weeklyProduct?.displayPrice ?? "$4.99"
    }
    
    public var monthlyPriceDisplay: String {
        monthlyProduct?.displayPrice ?? "$14.99"
    }
}
