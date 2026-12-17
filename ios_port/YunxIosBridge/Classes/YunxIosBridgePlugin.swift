import Flutter
import Libgopeed
import Photos
import SafariServices
import UIKit
import WebKit

@objc public class YunxIosBridgePlugin: NSObject, FlutterPlugin {
  private static var sharedInstance: YunxIosBridgePlugin?

  private var channels: [FlutterMethodChannel] = []
  private var deepLinkChannel: FlutterMethodChannel?
  private var deepLinkReady = false
  private var pendingDeepLink: [String: String]?
  private let gopeedQueue = DispatchQueue(label: "com.yunx.gopeed", qos: .userInitiated)

  @objc public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = YunxIosBridgePlugin()
    sharedInstance = instance
    let messenger = registrar.messenger()

    registrar.addApplicationDelegate(instance)

    // 1. Gopeed Go download kernel
    let gopeedChannel = FlutterMethodChannel(
      name: "yunx/gopeed",
      binaryMessenger: messenger
    )
    gopeedChannel.setMethodCallHandler { call, result in
      instance.handleGopeed(call, result: result)
    }

    // 2. WKWebView Cookie manager (supports HttpOnly cookies)
    let cookieChannel = FlutterMethodChannel(
      name: "yunx/webview_cookie",
      binaryMessenger: messenger
    )
    cookieChannel.setMethodCallHandler { call, result in
      instance.handleWebViewCookie(call, result: result)
    }

    // 3. Download file open/share & gallery image saver
    let storageChannel = FlutterMethodChannel(
      name: "yunx/download_storage",
      binaryMessenger: messenger
    )
    storageChannel.setMethodCallHandler { call, result in
      instance.handleDownloadStorage(call, result: result)
    }

    // 4. System actions (openUrl, etc.)
    let systemChannel = FlutterMethodChannel(
      name: "yunx/system",
      binaryMessenger: messenger
    )
    systemChannel.setMethodCallHandler { call, result in
      instance.handleSystem(call, result: result)
    }

    // 5. Permissions snapshot
    let permissionChannel = FlutterMethodChannel(
      name: "yunx/permissions",
      binaryMessenger: messenger
    )
    permissionChannel.setMethodCallHandler { call, result in
      instance.handlePermissions(call, result: result)
    }

    // 6. Keep screen awake while active downloads run
    let serviceChannel = FlutterMethodChannel(
      name: "yunx/download_service",
      binaryMessenger: messenger
    )
    serviceChannel.setMethodCallHandler { call, result in
      instance.handleDownloadService(call, result: result)
    }

    // 7. Deep links (yunx://resolve?url=...)
    let deepLinkChannel = FlutterMethodChannel(
      name: "yunx/deep_links",
      binaryMessenger: messenger
    )
    instance.deepLinkChannel = deepLinkChannel
    instance.channels = [
      gopeedChannel,
      cookieChannel,
      storageChannel,
      systemChannel,
      permissionChannel,
      serviceChannel,
      deepLinkChannel,
    ]
    deepLinkChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "ready":
        result(nil)
        instance.deepLinkReady = true
        if let pending = instance.pendingDeepLink {
          instance.pendingDeepLink = nil
          deepLinkChannel.invokeMethod("open", arguments: pending)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - Application Delegate (Deep Links)

  public func application(
    _ application: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    return captureIncomingUrl(url)
  }

  @discardableResult
  private func captureIncomingUrl(_ url: URL) -> Bool {
    guard let text = extractViewText(from: url) else { return false }
    let payload: [String: String] = ["text": text, "source": "link"]
    if let channel = deepLinkChannel, deepLinkReady {
      DispatchQueue.main.async {
        channel.invokeMethod("open", arguments: payload)
      }
    } else {
      pendingDeepLink = payload
    }
    return true
  }

  private func extractViewText(from url: URL) -> String? {
    let raw = url.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines)
    if raw.isEmpty { return nil }
    guard url.scheme?.lowercased() == "yunx" else { return raw }
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      return nil
    }
    let queryItems = components.queryItems ?? []
    guard let targetUrl = queryItems.first(where: { $0.name == "url" })?.value?
      .trimmingCharacters(in: .whitespacesAndNewlines),
      !targetUrl.isEmpty
    else {
      return nil
    }
    let pwd = queryItems.first(where: { $0.name == "pwd" })?.value?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if pwd.isEmpty || targetUrl.lowercased().contains("pwd=") {
      return targetUrl
    }
    return targetUrl + (targetUrl.contains("?") ? "&pwd=\(pwd)" : "?pwd=\(pwd)")
  }

  // MARK: - Gopeed

  private func handleGopeed(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      let args = call.arguments as? [String: Any]
      guard let config = args?["config"] as? String else {
        result(FlutterError(code: "bad_args", message: "config required", details: nil))
        return
      }
      gopeedQueue.async {
        let port = UnsafeMutablePointer<Int>.allocate(capacity: 1)
        port.initialize(to: 0)
        defer { port.deallocate() }
        var error: NSError?
        if LibgopeedStart(config, port, &error) {
          let boundPort = port.pointee
          DispatchQueue.main.async { result(boundPort) }
        } else {
          let message = error?.localizedDescription ?? "Gopeed 内核启动失败"
          DispatchQueue.main.async {
            result(FlutterError(code: "gopeed_start", message: message, details: nil))
          }
        }
      }
    case "stop":
      gopeedQueue.async {
        LibgopeedStop()
        DispatchQueue.main.async { result(nil) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - WKWebView Cookies

  private func handleWebViewCookie(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getCookie":
      let args = call.arguments as? [String: Any]
      guard let urlString = args?["url"] as? String, let targetUrl = URL(string: urlString) else {
        result(FlutterError(code: "bad_args", message: "url required", details: nil))
        return
      }
      DispatchQueue.main.async {
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { cookies in
          let now = Date()
          let host = (targetUrl.host ?? "").lowercased()
          let path = targetUrl.path.isEmpty ? "/" : targetUrl.path
          let isHttps = targetUrl.scheme?.lowercased() == "https"

          var matched: [HTTPCookie] = []
          for cookie in cookies {
            if let expires = cookie.expiresDate, expires <= now { continue }
            if cookie.isSecure && !isHttps { continue }
            if !Self.cookieDomainMatches(cookie.domain, host: host) { continue }
            if !Self.cookiePathMatches(cookie.path, path: path) { continue }
            matched.append(cookie)
          }

          // Prefer longer path / more specific domain when names collide.
          matched.sort { lhs, rhs in
            if lhs.path.count != rhs.path.count {
              return lhs.path.count < rhs.path.count
            }
            return lhs.domain.count < rhs.domain.count
          }

          var byName: [String: String] = [:]
          var order: [String] = []
          for cookie in matched {
            if byName[cookie.name] == nil {
              order.append(cookie.name)
            }
            byName[cookie.name] = cookie.value
          }
          let header = order.compactMap { name in
            byName[name].map { "\(name)=\($0)" }
          }.joined(separator: "; ")
          result(header)
        }
      }
    case "clearCookies":
      DispatchQueue.main.async {
        let store = WKWebsiteDataStore.default()
        let types: Set<String> = [
          WKWebsiteDataTypeCookies,
          WKWebsiteDataTypeLocalStorage,
          WKWebsiteDataTypeSessionStorage,
          WKWebsiteDataTypeIndexedDBDatabases,
        ]
        store.removeData(ofTypes: types, modifiedSince: Date.distantPast) {
          if let sharedCookies = HTTPCookieStorage.shared.cookies {
            for cookie in sharedCookies {
              HTTPCookieStorage.shared.deleteCookie(cookie)
            }
          }
          result(nil)
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func cookieDomainMatches(_ rawDomain: String, host: String) -> Bool {
    guard !host.isEmpty else { return false }
    let domain = rawDomain.lowercased()
    if domain.hasPrefix(".") {
      let stripped = String(domain.dropFirst())
      return host == stripped || host.hasSuffix(domain)
    }
    return host == domain || host.hasSuffix(".\(domain)")
  }

  private static func cookiePathMatches(_ rawCookiePath: String, path: String) -> Bool {
    let cookiePath = rawCookiePath.isEmpty ? "/" : rawCookiePath
    if cookiePath == "/" { return true }
    if path == cookiePath { return true }
    if cookiePath.hasSuffix("/") {
      return path.hasPrefix(cookiePath)
    }
    return path.hasPrefix(cookiePath + "/")
  }

  // MARK: - Download Storage (Open/Share & Save Image)

  private func handleDownloadStorage(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "openFile":
      let args = call.arguments as? [String: Any]
      let uri = (args?["uri"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let path = (args?["path"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let raw = !uri.isEmpty ? uri : path
      guard let fileUrl = Self.resolveLocalFileUrl(raw),
        FileManager.default.fileExists(atPath: fileUrl.path)
      else {
        result(FlutterError(code: "not_found", message: "文件不存在", details: nil))
        return
      }
      DispatchQueue.main.async {
        guard let presenter = Self.topViewController() else {
          result(FlutterError(code: "open_failed", message: "无法打开文件分享面板", details: nil))
          return
        }
        let activity = UIActivityViewController(
          activityItems: [fileUrl],
          applicationActivities: nil
        )
        if let popover = activity.popoverPresentationController {
          popover.sourceView = presenter.view
          popover.sourceRect = CGRect(
            x: presenter.view.bounds.midX,
            y: presenter.view.bounds.midY,
            width: 1,
            height: 1
          )
          popover.permittedArrowDirections = []
        }
        presenter.present(activity, animated: true) {
          result(nil)
        }
      }
    case "saveImage":
      let args = call.arguments as? [String: Any]
      guard let typedData = args?["bytes"] as? FlutterStandardTypedData, !typedData.data.isEmpty else {
        result(FlutterError(code: "bad_args", message: "bytes required", details: nil))
        return
      }
      let fileName = (args?["fileName"] as? String) ?? "yunx_image.png"
      let imageData = typedData.data
      Self.saveImageToPhotos(data: imageData, fileName: fileName, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func resolveLocalFileUrl(_ raw: String) -> URL? {
    if raw.isEmpty { return nil }
    if raw.hasPrefix("file://"), let parsed = URL(string: raw) {
      return parsed
    }
    return URL(fileURLWithPath: raw)
  }

  private static func saveImageToPhotos(
    data: Data,
    fileName: String,
    result: @escaping FlutterResult
  ) {
    let performSave = {
      PHPhotoLibrary.shared().performChanges({
        let request = PHAssetCreationRequest.forAsset()
        let options = PHAssetResourceCreationOptions()
        options.originalFilename = fileName
        request.addResource(with: .photo, data: data, options: options)
      }) { success, error in
        DispatchQueue.main.async {
          if success {
            result(["uri": "photos://\(fileName)", "fileName": fileName])
          } else {
            result(
              FlutterError(
                code: "save_failed",
                message: error?.localizedDescription ?? "保存到相册失败",
                details: nil
              )
            )
          }
        }
      }
    }

    if #available(iOS 14, *) {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        if status == .authorized || status == .limited {
          performSave()
        } else {
          DispatchQueue.main.async {
            result(FlutterError(code: "permission_required", message: "需要相册添加权限", details: nil))
          }
        }
      }
    } else {
      PHPhotoLibrary.requestAuthorization { status in
        if status == .authorized {
          performSave()
        } else {
          DispatchQueue.main.async {
            result(FlutterError(code: "permission_required", message: "需要相册权限", details: nil))
          }
        }
      }
    }
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let keyWindow = scenes
      .flatMap { $0.windows }
      .first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first
    var top = keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  // MARK: - System

  private func handleSystem(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "openUrl":
      let args = call.arguments as? [String: Any]
      let raw = (args?["url"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      guard let url = URL(string: raw) else {
        result(false)
        return
      }
      DispatchQueue.main.async {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let openInSafariSheet = {
          let scheme = url.scheme?.lowercased() ?? ""
          if (scheme == "http" || scheme == "https"),
             let presenter = Self.topViewController() {
            let safari = SFSafariViewController(url: url)
            presenter.present(safari, animated: true) {
              result(true)
            }
          } else {
            result(false)
          }
        }
        if let scene = activeScene {
          scene.open(url, options: nil) { opened in
            if opened {
              result(true)
            } else {
              UIApplication.shared.open(url, options: [:]) { appOpened in
                if appOpened {
                  result(true)
                } else {
                  openInSafariSheet()
                }
              }
            }
          }
        } else {
          UIApplication.shared.open(url, options: [:]) { opened in
            if opened {
              result(true)
            } else {
              openInSafariSheet()
            }
          }
        }
      }
    case "systemAccentColor":
      result(0)
    case "setAppIconVariant":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Permissions

  private func handlePermissions(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "status":
      result([
        "sdkInt": 0,
        "storageRequired": false,
        "storageGranted": true,
        "notificationsEnabled": false,
        "canRequestNotifications": false,
        "batteryIgnored": true,
      ])
    case "openAppDetails", "openNotificationSettings":
      DispatchQueue.main.async {
        if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(settingsUrl, options: [:], completionHandler: nil)
        }
        result(nil)
      }
    case "requestNotifications", "requestStorage", "requestBatteryOptimization":
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Download Foreground (Keep Screen Awake while downloading)

  private func handleDownloadService(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      switch call.method {
      case "start", "update":
        UIApplication.shared.isIdleTimerDisabled = true
        result(nil)
      case "stop":
        UIApplication.shared.isIdleTimerDisabled = false
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
