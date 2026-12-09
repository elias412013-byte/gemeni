import UIKit

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds)

        let nav = UINavigationController(rootViewController: ChatViewController())
        nav.navigationBar.barStyle = .black
        nav.navigationBar.isTranslucent = false
        nav.navigationBar.barTintColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
        nav.navigationBar.tintColor = UIColor(red: 0.55, green: 0.72, blue: 1.0, alpha: 1.0)
        nav.navigationBar.titleTextAttributes = [
            .foregroundColor: UIColor.white,
            .font: UIFont.systemFont(ofSize: 18, weight: .semibold)
        ]

        window?.rootViewController = nav
        window?.makeKeyAndVisible()
        return true
    }
}
