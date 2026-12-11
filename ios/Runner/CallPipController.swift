import AVKit
import Flutter
import UIKit
import WebRTC
import flutter_webrtc

final class CallPipController: NSObject, FlutterStreamHandler, AVPictureInPictureControllerDelegate {
  private static let channelName = "com.example.app/call_pip"
  private static var associationKey: UInt8 = 0

  private weak var registrar: FlutterPluginRegistrar?
  private var eventSink: FlutterEventSink?
  private var pipController: AVPictureInPictureController?
  private var callViewController: AVPictureInPictureVideoCallViewController?
  private let renderer = SampleBufferVideoRenderer()
  private let overlay = PipOverlayView()
  private var track: RTCVideoTrack?

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = CallPipController()
    instance.registrar = registrar
    FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in instance.handle(call, result: result) }
    FlutterEventChannel(name: "\(channelName)/events", binaryMessenger: registrar.messenger())
      .setStreamHandler(instance)
    objc_setAssociatedObject(registrar, &associationKey, instance, .OBJC_ASSOCIATION_RETAIN)
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "enable":
      overlay.update(arguments)
      enable(trackId: arguments?["trackId"] as? String)
    case "updateTrack":
      attach(trackId: arguments?["trackId"] as? String)
    case "updateDetails":
      overlay.update(arguments)
    case "disable":
      disable()
    default:
      return result(FlutterMethodNotImplemented)
    }
    result(nil)
  }

  private func enable(trackId: String?) {
    guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
    if pipController == nil {
      guard let sourceView = registrar?.viewController?.view else { return }

      let vc = AVPictureInPictureVideoCallViewController()
      vc.preferredContentSize = CGSize(width: 9, height: 16)
      vc.view.backgroundColor = .black

      renderer.frame = vc.view.bounds
      renderer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      vc.view.addSubview(renderer)

      overlay.frame = vc.view.bounds
      overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      vc.view.addSubview(overlay)

      let source = AVPictureInPictureController.ContentSource(
        activeVideoCallSourceView: sourceView,
        contentViewController: vc
      )
      let controller = AVPictureInPictureController(contentSource: source)
      controller.canStartPictureInPictureAutomaticallyFromInline = true
      controller.delegate = self
      callViewController = vc
      pipController = controller
    }
    attach(trackId: trackId)
  }

  private func disable() {
    let wasActive = pipController?.isPictureInPictureActive == true
    pipController?.stopPictureInPicture()
    track?.remove(renderer)
    track = nil
    renderer.clear()
    renderer.removeFromSuperview()
    overlay.removeFromSuperview()
    pipController?.delegate = nil
    pipController = nil
    callViewController = nil
    if wasActive { eventSink?(false) }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
    eventSink?(true)
  }

  func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
    eventSink?(false)
  }

  private func attach(trackId: String?) {
    track?.remove(renderer)
    track = nil
    renderer.clear()
    overlay.showsPlaceholder = true

    guard let trackId,
      let newTrack = FlutterWebRTCPlugin.sharedSingleton()?.remoteTrack(forId: trackId) as? RTCVideoTrack
    else { return }

    newTrack.add(renderer)
    track = newTrack
    overlay.showsPlaceholder = false
  }
}

final class SampleBufferVideoRenderer: UIView, RTCVideoRenderer {
  private let displayLayer = AVSampleBufferDisplayLayer()
  private var rotation: RTCVideoRotation = ._0
  private var pool: CVPixelBufferPool?
  private var poolSize = CGSize.zero

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .black
    clipsToBounds = true
    displayLayer.videoGravity = .resizeAspectFill
    layer.addSublayer(displayLayer)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  override func layoutSubviews() {
    super.layoutSubviews()
    layoutDisplayLayer()
  }

  func setSize(_ size: CGSize) {}

  func renderFrame(_ frame: RTCVideoFrame?) {
    guard let frame,
      let pixelBuffer = pixelBuffer(for: frame.buffer),
      let sampleBuffer = sampleBuffer(from: pixelBuffer)
    else { return }
    let frameRotation = frame.rotation
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      if self.rotation != frameRotation {
        self.rotation = frameRotation
        self.layoutDisplayLayer()
      }
      if self.displayLayer.status == .failed { self.displayLayer.flush() }
      self.displayLayer.enqueue(sampleBuffer)
    }
  }

  func clear() {
    DispatchQueue.main.async { [weak self] in self?.displayLayer.flushAndRemoveImage() }
  }

  private func pixelBuffer(for buffer: RTCVideoFrameBuffer) -> CVPixelBuffer? {
    if let cv = buffer as? RTCCVPixelBuffer { return cv.pixelBuffer }

    let i420 = buffer.toI420()
    guard let pool = pixelBufferPool(width: Int(i420.width), height: Int(i420.height)) else { return nil }
    var output: CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &output) == kCVReturnSuccess, let output else {
      return nil
    }

    CVPixelBufferLockBaseAddress(output, [])
    defer { CVPixelBufferUnlockBaseAddress(output, []) }
    guard let dstY = CVPixelBufferGetBaseAddressOfPlane(output, 0)?.assumingMemoryBound(to: UInt8.self),
      let dstUV = CVPixelBufferGetBaseAddressOfPlane(output, 1)?.assumingMemoryBound(to: UInt8.self)
    else { return nil }

    RTCYUVHelper.i420(
      toNV12: i420.dataY, srcStrideY: i420.strideY,
      srcU: i420.dataU, srcStrideU: i420.strideU,
      srcV: i420.dataV, srcStrideV: i420.strideV,
      dstY: dstY, dstStrideY: Int32(CVPixelBufferGetBytesPerRowOfPlane(output, 0)),
      dstUV: dstUV, dstStrideUV: Int32(CVPixelBufferGetBytesPerRowOfPlane(output, 1)),
      width: i420.width, height: i420.height
    )
    return output
  }

  private func pixelBufferPool(width: Int, height: Int) -> CVPixelBufferPool? {
    let size = CGSize(width: width, height: height)
    if let pool, poolSize == size { return pool }
    let attributes: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
      kCVPixelBufferWidthKey as String: width,
      kCVPixelBufferHeightKey as String: height,
      kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
    ]
    var newPool: CVPixelBufferPool?
    CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &newPool)
    pool = newPool
    poolSize = size
    return newPool
  }

  private func sampleBuffer(from pixelBuffer: CVPixelBuffer) -> CMSampleBuffer? {
    var format: CMVideoFormatDescription?
    guard CMVideoFormatDescriptionCreateForImageBuffer(
      allocator: nil, imageBuffer: pixelBuffer, formatDescriptionOut: &format) == noErr,
      let format
    else { return nil }

    var timing = CMSampleTimingInfo(
      duration: .invalid,
      presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
      decodeTimeStamp: .invalid
    )
    var sampleBuffer: CMSampleBuffer?
    guard CMSampleBufferCreateReadyWithImageBuffer(
      allocator: nil, imageBuffer: pixelBuffer, formatDescription: format,
      sampleTiming: &timing, sampleBufferOut: &sampleBuffer) == noErr,
      let sampleBuffer
    else { return nil }

    if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true),
      CFArrayGetCount(attachments) > 0 {
      let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
      CFDictionarySetValue(
        dict,
        Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
        Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
      )
    }
    return sampleBuffer
  }

  private func layoutDisplayLayer() {
    let angle: CGFloat
    switch rotation {
    case ._90: angle = .pi / 2
    case ._180: angle = .pi
    case ._270: angle = -.pi / 2
    default: angle = 0
    }
    let sideways = rotation == ._90 || rotation == ._270

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    displayLayer.setAffineTransform(.identity)
    displayLayer.bounds = CGRect(
      origin: .zero,
      size: sideways ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
    )
    displayLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
    displayLayer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
    CATransaction.commit()
  }
}

final class PipOverlayView: UIView {
  private let placeholder = UIView()
  private let initialsLabel = UILabel()
  private let nameLabel = UILabel()

  var showsPlaceholder = true {
    didSet { placeholder.isHidden = !showsPlaceholder }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    placeholder.backgroundColor = .black
    initialsLabel.textColor = .white
    initialsLabel.textAlignment = .center
    initialsLabel.backgroundColor = UIColor(white: 0.25, alpha: 1)
    initialsLabel.clipsToBounds = true
    nameLabel.textColor = UIColor(white: 1, alpha: 0.7)
    nameLabel.textAlignment = .center
    placeholder.addSubview(initialsLabel)
    placeholder.addSubview(nameLabel)
    addSubview(placeholder)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func update(_ details: [String: Any]?) {
    guard let details else { return }
    let name = details["remoteName"] as? String ?? ""
    nameLabel.text = name
    initialsLabel.text = name.split(separator: " ").prefix(2)
      .compactMap { $0.first.map { String($0).uppercased() } }.joined()
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    placeholder.frame = bounds
    let diameter = min(bounds.width, bounds.height) * 0.45
    initialsLabel.frame = CGRect(
      x: (bounds.width - diameter) / 2, y: bounds.midY - diameter * 0.7,
      width: diameter, height: diameter
    )
    initialsLabel.layer.cornerRadius = diameter / 2
    initialsLabel.font = .systemFont(ofSize: diameter * 0.36, weight: .semibold)
    nameLabel.font = .systemFont(ofSize: max(9, min(14, bounds.width * 0.09)))
    nameLabel.frame = CGRect(x: 8, y: initialsLabel.frame.maxY + 8, width: bounds.width - 16, height: 20)
  }
}
