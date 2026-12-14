import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    PencilBridge.shared.configure(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

@objc(UpadViewController)
final class UpadViewController: FlutterViewController {
  override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
    PencilBridge.shared.deferSystemGestures ? .all : []
  }

  override var prefersStatusBarHidden: Bool {
    PencilBridge.shared.fullscreenMode ? true : super.prefersStatusBarHidden
  }

  override var prefersHomeIndicatorAutoHidden: Bool {
    PencilBridge.shared.fullscreenMode ? true : super.prefersHomeIndicatorAutoHidden
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    applySystemUiPreferences()
  }

  func applySystemUiPreferences() {
    setNeedsStatusBarAppearanceUpdate()
    setNeedsUpdateOfHomeIndicatorAutoHidden()
    setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
  }
}

final class PencilBridge: NSObject, FlutterStreamHandler, UIPencilInteractionDelegate, UIGestureRecognizerDelegate {
  static let shared = PencilBridge()

  private var eventSink: FlutterEventSink?
  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private weak var attachedController: UpadViewController?
  private weak var attachedView: UIView?
  private var pencilInteraction: UIPencilInteraction?
  private var hoverRecognizer: UIHoverGestureRecognizer?
  private var touchObserver: PencilTouchObserverRecognizer?
  private(set) var fullscreenMode = false
  private(set) var deferSystemGestures = false

  private override init() {
    super.init()
  }

  func configure(messenger: FlutterBinaryMessenger) {
    let method = FlutterMethodChannel(name: "dev.upad/pencil_info", binaryMessenger: messenger)
    method.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }
    methodChannel = method

    let event = FlutterEventChannel(name: "dev.upad/pencil_events", binaryMessenger: messenger)
    event.setStreamHandler(self)
    eventChannel = event
  }

  func attach(to controller: UIViewController?) {
    attachedController = controller as? UpadViewController
    attachedController?.applySystemUiPreferences()
    guard let view = controller?.view else { return }
    if attachedView === view {
      return
    }
    detach()
    attachedController = controller as? UpadViewController
    attachedView = view

    let interaction = UIPencilInteraction()
    interaction.delegate = self
    view.addInteraction(interaction)
    pencilInteraction = interaction

    let hover = UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:)))
    hover.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
    hover.delegate = self
    view.addGestureRecognizer(hover)
    hoverRecognizer = hover

    let observer = PencilTouchObserverRecognizer { [weak self] rollDeg in
      self?.emit([
        "type": "pose",
        "rollDeg": rollDeg,
        "zOffset": 0.0,
        "inRange": true,
      ])
    }
    observer.delegate = self
    view.addGestureRecognizer(observer)
    touchObserver = observer
  }

  private func detach() {
    if let view = attachedView {
      if let interaction = pencilInteraction {
        view.removeInteraction(interaction)
      }
      if let hover = hoverRecognizer {
        view.removeGestureRecognizer(hover)
      }
      if let observer = touchObserver {
        view.removeGestureRecognizer(observer)
      }
    }
    pencilInteraction = nil
    hoverRecognizer = nil
    touchObserver = nil
    attachedView = nil
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getDeviceInfo":
      var supportsPro = false
      if #available(iOS 17.5, *) {
        supportsPro = true
      }
      var supportsHover = false
      if #available(iOS 16.1, *) {
        supportsHover = true
      }
      result([
        "name": UIDevice.current.name,
        "model": UIDevice.current.model,
        "systemVersion": UIDevice.current.systemVersion,
        "supportsHover": supportsHover,
        "supportsPencilPro": supportsPro,
      ])
    case "setKeepScreenAwake":
      let enabled = (call.arguments as? Bool) ?? false
      DispatchQueue.main.async {
        UIApplication.shared.isIdleTimerDisabled = enabled
      }
      result(nil)
    case "setSystemUiOptions":
      let args = call.arguments as? [String: Any]
      let fullscreen = (args?["fullscreen"] as? Bool) ?? false
      let deferGestures = (args?["deferSystemGestures"] as? Bool) ?? false
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.fullscreenMode = fullscreen
        self.deferSystemGestures = deferGestures
        self.attachedController?.applySystemUiPreferences()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  private func emit(_ payload: [String: Any]) {
    eventSink?(payload)
  }

  func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    true
  }

  func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
    emit([
      "type": "doubleTap",
      "preferredAction": UIPencilInteraction.preferredTapAction.rawValue,
    ])
  }

  @available(iOS 17.5, *)
  func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
    emit([
      "type": "doubleTap",
      "preferredAction": UIPencilInteraction.preferredTapAction.rawValue,
    ])
  }

  @available(iOS 17.5, *)
  func pencilInteraction(
    _ interaction: UIPencilInteraction,
    didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze
  ) {
    let phaseString: String
    switch squeeze.phase {
    case .began:
      phaseString = "began"
    case .changed:
      phaseString = "changed"
    case .ended:
      phaseString = "ended"
    case .cancelled:
      phaseString = "cancelled"
    @unknown default:
      phaseString = "ended"
    }

    var payload: [String: Any] = [
      "type": "squeeze",
      "phase": phaseString,
    ]
    if let pose = squeeze.hoverPose {
      payload["rollDeg"] = pose.rollAngle * 180.0 / .pi
      payload["zOffset"] = pose.zOffset
    }
    emit(payload)
  }

  @objc private func handleHover(_ recognizer: UIHoverGestureRecognizer) {
    let inRange = recognizer.state == .began || recognizer.state == .changed
    var rollDeg = 0.0
    var zOffset = 0.0
    if #available(iOS 16.1, *) {
      zOffset = recognizer.zOffset
    }
    if #available(iOS 17.5, *) {
      rollDeg = recognizer.rollAngle * 180.0 / .pi
    }
    emit([
      "type": "pose",
      "rollDeg": rollDeg,
      "zOffset": zOffset,
      "inRange": inRange,
    ])
  }
}

final class PencilTouchObserverRecognizer: UIGestureRecognizer {
  private let onRollUpdate: (Double) -> Void

  init(onRollUpdate: @escaping (Double) -> Void) {
    self.onRollUpdate = onRollUpdate
    super.init(target: nil, action: nil)
    allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
    cancelsTouchesInView = false
    delaysTouchesBegan = false
    delaysTouchesEnded = false
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    reportRoll(touches)
    state = .began
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    reportRoll(touches)
    state = .changed
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    reportRoll(touches)
    state = .ended
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    state = .cancelled
  }

  private func reportRoll(_ touches: Set<UITouch>) {
    guard #available(iOS 17.5, *) else { return }
    for touch in touches where touch.type == .pencil {
      onRollUpdate(touch.rollAngle * 180.0 / .pi)
    }
  }
}
