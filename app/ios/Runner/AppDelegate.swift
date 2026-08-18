import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let messenger = registrar(forPlugin: "TalivoInstallSource")?.messenger() {
      let channel = FlutterMethodChannel(
        name: "ai.learnfromdata.talivo/install",
        binaryMessenger: messenger
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "isTestFlight" {
          let path = Bundle.main.appStoreReceiptURL?.path ?? ""
          result(path.contains("sandboxReceipt"))
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
