import Flutter
import UIKit
import AVFoundation
import AVKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let window = self.window,
       let controller = window.rootViewController as? FlutterViewController {

        let audioChannel = FlutterMethodChannel(name: "org.americanmonk.kindteleprompter/audio_devices",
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
    
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IOSPipManager") {
        IOSPipManager.shared.register(with: registrar.messenger())
    }
  }
}

class IOSPipManager: NSObject, AVPictureInPictureControllerDelegate {
    static let shared = IOSPipManager()
    
    private var pipController: AVPictureInPictureController?
    private var playerLayer: AVPlayerLayer?
    private var player: AVPlayer?
    private var isSetup = false
    
    private var customView: UIView!
    private var textView: UITextView!
    
    func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "kind_teleprompter/ios_pip", binaryMessenger: messenger)
        channel.setMethodCallHandler { [weak self] (call, result) in
            switch call.method {
            case "startPiP":
                self?.startPiP()
                result(nil)
            case "stopPiP":
                self?.stopPiP()
                result(nil)
            case "updateText":
                if let args = call.arguments as? [String: Any], let text = args["text"] as? String {
                    self?.textView?.text = text
                }
                result(nil)
            case "updateProgress":
                if let args = call.arguments as? [String: Any], let progress = args["progress"] as? Double {
                    self?.updateScrollProgress(progress)
                }
                result(nil)
            case "isPiPActive":
                result(self?.pipController?.isPictureInPictureActive ?? false)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
        setupCustomView()
    }
    
    private func setupCustomView() {
        customView = UIView()
        customView.backgroundColor = .black
        
        textView = UITextView()
        textView.backgroundColor = .clear
        textView.textColor = .white
        textView.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        textView.isUserInteractionEnabled = false
        textView.isEditable = false
        textView.showsVerticalScrollIndicator = false
        textView.text = "Loading script..."
        
        customView.addSubview(textView)
        textView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: customView.topAnchor, constant: 10),
            textView.bottomAnchor.constraint(equalTo: customView.bottomAnchor, constant: -10),
            textView.leadingAnchor.constraint(equalTo: customView.leadingAnchor, constant: 10),
            textView.trailingAnchor.constraint(equalTo: customView.trailingAnchor, constant: -10)
        ])
    }
    
    /// Lazily sets up the AVPlayer, AVPlayerLayer, and AVPictureInPictureController.
    /// Must be called when the app is in the foreground with an active scene.
    private func setupPlayerAndPip() {
        guard !isSetup else { return }
        
        // 1. Find the active foreground scene's root view controller
        guard let activeScene = UIApplication.shared.connectedScenes
                .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              let rootView = activeScene.windows.first(where: { $0.isKeyWindow })?.rootViewController?.view
                ?? activeScene.windows.first?.rootViewController?.view else {
            print("PiP: No active scene root view found")
            return
        }
        
        // 2. Load dummy video from Flutter assets
        let assetKey = FlutterDartProject.lookupKey(forAsset: "assets/dummy.mp4")
        guard let path = Bundle.main.path(forResource: assetKey, ofType: nil) else {
            print("PiP: Failed to find assets/dummy.mp4")
            return
        }
        let videoUrl = URL(fileURLWithPath: path)
        
        // 3. Create player
        player = AVPlayer(url: videoUrl)
        player?.isMuted = true
        player?.allowsExternalPlayback = true
        
        // Loop the dummy video
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player?.currentItem,
            queue: .main
        ) { [weak self] _ in
            self?.player?.seek(to: .zero)
            self?.player?.play()
        }
        
        // 4. Create player layer and add to the ROOT VIEW (not window.layer!)
        //    This is critical: iOS tracks UIScene ownership through the view hierarchy.
        playerLayer = AVPlayerLayer(player: player)
        playerLayer?.frame = CGRect(x: -1, y: -1, width: 1, height: 1) // Off-screen, invisible
        rootView.layer.insertSublayer(playerLayer!, at: 0)
        print("PiP: Player layer inserted into rootView.layer")
        
        // 5. Create PiP controller
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            print("PiP: Picture in Picture is not supported on this device.")
            return
        }
        pipController = AVPictureInPictureController(playerLayer: playerLayer!)
        pipController?.delegate = self
        print("PiP: Controller created")
        
        isSetup = true
    }
    
    func startPiP() {
        // Configure audio session - use playAndRecord so STT can coexist
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playAndRecord,
                mode: .default,
                options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth]
            )
            try AVAudioSession.sharedInstance().setActive(true)
            print("PiP: Audio session configured (playAndRecord)")
        } catch {
            print("PiP: Audio session warning: \(error) — continuing anyway")
        }
        
        // Lazy setup on first call (guaranteed to be in foreground)
        setupPlayerAndPip()
        
        guard let pipController = pipController else {
            print("PiP: Controller is nil, setup may have failed")
            return
        }
        
        // Start video playback
        player?.play()
        print("PiP: player.rate = \(player?.rate ?? 0), error = \(String(describing: player?.error))")
        
        // AVPictureInPictureController needs a moment after creation to become "possible"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            print("PiP: isPiPPossible = \(pipController.isPictureInPicturePossible)")
            if pipController.isPictureInPicturePossible {
                pipController.startPictureInPicture()
            } else {
                // Retry after a longer delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                    print("PiP: Retry — isPiPPossible = \(pipController.isPictureInPicturePossible)")
                    pipController.startPictureInPicture()
                }
            }
        }
    }
    
    func stopPiP() {
        pipController?.stopPictureInPicture()
        player?.pause()
    }
    
    // MARK: - AVPictureInPictureControllerDelegate
    
    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        print("PiP: willStart")
        injectCustomView()
    }
    
    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        print("PiP: didStart")
        injectCustomView()
    }
    
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        print("PiP: FAILED: \(error)")
    }
    
    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        print("PiP: didStop")
        customView.removeFromSuperview()
    }
    
    // MARK: - Custom View Injection
    
    private var injectionTimer: Timer?
    private var injectionAttempts = 0
    
    private func injectCustomView() {
        injectionAttempts = 0
        injectionTimer?.invalidate()
        
        // Poll every 0.1s for the PiP window (up to 3 seconds)
        injectionTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            self.injectionAttempts += 1
            
            // Log all windows to help debug
            if self.injectionAttempts <= 3 {
                let allWindows = UIApplication.shared.windows
                print("PiP: Window scan attempt \(self.injectionAttempts), total windows: \(allWindows.count)")
                for (i, w) in allWindows.enumerated() {
                    print("  Window[\(i)]: \(type(of: w)), isKey=\(w.isKeyWindow), level=\(w.windowLevel.rawValue), frame=\(w.frame)")
                }
                // Also check connectedScenes
                for scene in UIApplication.shared.connectedScenes {
                    if let ws = scene as? UIWindowScene {
                        print("  Scene '\(ws.session.persistentIdentifier)': \(ws.windows.count) windows, state=\(ws.activationState.rawValue)")
                    }
                }
            }
            
            if let window = self.findPipWindow() {
                timer.invalidate()
                self.injectionTimer = nil
                self.attachCustomView(to: window)
            } else if self.injectionAttempts >= 30 {
                timer.invalidate()
                self.injectionTimer = nil
                print("PiP: Gave up finding PiP window after 30 attempts")
            }
        }
    }
    
    private func attachCustomView(to window: UIWindow) {
        customView.removeFromSuperview()
        
        window.addSubview(customView)
        customView.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            customView.topAnchor.constraint(equalTo: window.topAnchor),
            customView.bottomAnchor.constraint(equalTo: window.bottomAnchor),
            customView.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            customView.trailingAnchor.constraint(equalTo: window.trailingAnchor)
        ])
        
        window.bringSubviewToFront(customView)
        print("PiP: Custom view attached to PiP window")
    }
    
    private func findPipWindow() -> UIWindow? {
        // Method 1: Look for PGHostedWindow
        if let pipWindow = UIApplication.shared.windows.first(where: {
            String(describing: type(of: $0)).contains("PGHostedWindow")
        }) {
            return pipWindow
        }
        
        // Method 2: Non-key window with elevated level
        if let fallback = UIApplication.shared.windows.first(where: {
            !$0.isKeyWindow && $0.windowLevel > UIWindow.Level.normal
        }) {
            return fallback
        }
        
        // Method 3: Check connectedScenes for any non-main windows
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                for window in windowScene.windows {
                    if !window.isKeyWindow && window.windowLevel > UIWindow.Level.normal {
                        return window
                    }
                }
            }
        }
        
        return nil
    }
    
    private func updateScrollProgress(_ progress: Double) {
        guard let textView = textView else { return }
        let contentHeight = textView.contentSize.height
        let viewHeight = textView.bounds.height
        
        if contentHeight > viewHeight {
            let maxOffset = contentHeight - viewHeight
            let safeProgress = max(0.0, min(1.0, progress))
            let yOffset = maxOffset * CGFloat(safeProgress)
            textView.setContentOffset(CGPoint(x: 0, y: yOffset), animated: false)
        }
    }
}
