import Flutter
import UIKit
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let window = self.window,
       let controller = window.rootViewController as? FlutterViewController {
        let audioChannel = FlutterMethodChannel(name: "org.americanmonk.kind_teleprompter/audio_devices",
                                                binaryMessenger: controller.binaryMessenger)
        audioChannel.setMethodCallHandler({ (call: FlutterMethodCall, result: @escaping FlutterResult) -> Void in
            let session = AVAudioSession.sharedInstance()
            let inputs = session.currentRoute.inputs
            
            // Any input that is not the built-in mic is considered external (e.g. USB, Bluetooth, Headset)
            let externalMic = inputs.first { $0.portType != .builtInMic }
            
            if call.method == "hasExternalMic" {
                result(externalMic != nil)
            } else if call.method == "getExternalMicName" {
                result(externalMic?.portName)
            } else {
                result(FlutterMethodNotImplemented)
            }
        })
    }
    
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
