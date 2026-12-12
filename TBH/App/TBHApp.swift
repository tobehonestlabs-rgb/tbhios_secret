import SwiftUI
import UIKit

@main
struct TBHApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var router = AppRouter.shared
    @StateObject private var language = LanguageManager.shared
    @StateObject private var theme = ThemeStore.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(router)
                .environmentObject(language)
                .environmentObject(theme)
                .tbhTheme()
                .onAppear {
                    Appearance.shared.apply()
                    if UITestHooks.chatHarness {
                        // UI tests: open a chat screen directly, without signing in.
                        router.go(.main)
                        router.stack = [.chat(conversationId: "00000000-0000-0000-0000-000000000000")]
                    } else {
                        router.start()
                    }
                }
                .onChange(of: theme.mode) { _ in Appearance.shared.apply() }
                .onOpenURL { router.handle(url: $0) }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { router.handle(url: url) }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        _ = NetworkMonitor.shared
        return true
    }

    // Push (APNs) needs the paid Apple Developer account; the token is stored when it arrives.
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        LocalUserStore.pushToken = token
        Task { await Backend.updatePushToken(token) }
    }
}

/// Launch arguments used only by the UI tests in TBHUITests.
enum UITestHooks {
    static let chatHarness = ProcessInfo.processInfo.arguments.contains("-UITestChat")
    /// Use the iOS 15 message box on any iOS version, so the simulator test covers it.
    static let legacyField = ProcessInfo.processInfo.arguments.contains("-UITestLegacyField")
}
