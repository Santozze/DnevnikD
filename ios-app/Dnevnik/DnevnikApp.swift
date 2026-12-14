import SwiftUI
import UIKit
import BackgroundTasks

@main
struct DnevnikApp: App {
    @UIApplicationDelegateAdaptor(DiaryAppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    @StateObject private var store = DiaryStore.shared

    var body: some Scene {
        WindowGroup {
            DiaryHome()
                .modifier(DiaryAppearanceRoot())
                .environmentObject(store)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .preferredColorScheme(.dark)
                .task(id: phase) {
                    if phase == .background { DiaryBackground.schedule() }
                    guard phase == .active else { return }
                    _ = await store.sync()
                    while !Task.isCancelled {
                        do { try await Task.sleep(nanoseconds: 60_000_000_000) }
                        catch { return }
                        _ = await store.sync()
                    }
                }
        }
    }
}

final class DiaryAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        DiaryBackground.register()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: session.role)
        config.delegateClass = DiarySceneDelegate.self
        if options.shortcutItem?.type == "school" { DiaryStore.shared.openSchool = true }
        return config
    }
}

final class DiarySceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        let handled = shortcutItem.type == "school"
        if handled { DiaryStore.shared.openSchool = true }
        completionHandler(handled)
    }
}


@MainActor
private enum DiaryBackground {
    private static let identifier = "org.dnevnik.ios.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            Task { @MainActor in
                schedule()
                let operation = Task { @MainActor in
                    _ = await DiaryStore.shared.sync()
                    task.setTaskCompleted(success: !Task.isCancelled && DiaryStore.shared.schoolError == nil)
                }
                task.expirationHandler = { operation.cancel() }
            }
        }
    }

    static func schedule() {
        guard DiaryStore.shared.session != nil, DiaryStore.shared.autoSync else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date.now.addingTimeInterval(30 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}
