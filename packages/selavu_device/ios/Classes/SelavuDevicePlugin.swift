import Flutter
import CryptoKit
import Security
import UIKit
import Vision

public class SelavuDevicePlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        let instance=SelavuDevicePlugin()
        registrar.addApplicationDelegate(instance)
        let messenger = registrar.messenger()
        let channel = FlutterMethodChannel(name: "selavu/device", binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            do {
                switch call.method {
                case "encrypt":
                    let data = (call.arguments as! String).data(using: .utf8)!
                    let sealed = try AES.GCM.seal(data, using: try key())
                    result(sealed.combined!.base64EncodedString())
                case "decrypt":
                    let data = Data(base64Encoded: call.arguments as! String)!
                    let box = try AES.GCM.SealedBox(combined: data)
                    result(String(data: try AES.GCM.open(box, using: try key()), encoding: .utf8))
                case "recognizeReceipt":
                    guard let path = call.arguments as? String else { result(FlutterError(code:"ocr_failed",message:"Choose a receipt image",details:nil)); return }
                    DispatchQueue.global(qos: .userInitiated).async {
                        do {
                            let request = VNRecognizeTextRequest()
                            request.recognitionLevel = .accurate
                            request.usesLanguageCorrection = true
                            try VNImageRequestHandler(url: URL(fileURLWithPath:path),options:[:]).perform([request])
                            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
                            DispatchQueue.main.async { result(text) }
                        } catch { DispatchQueue.main.async { result(FlutterError(code:"ocr_failed",message:"Could not read the receipt. Try a sharper image.",details:nil)) } }
                    }
                case "smsSupported", "requestSms": result(false)
                case "sharedText":
                    let value=UserDefaults.standard.string(forKey:"selavu.shared")
                    UserDefaults.standard.removeObject(forKey:"selavu.shared")
                    result(value)
                case "openUrl":
                    if let text=call.arguments as? String, let url=URL(string:text) { UIApplication.shared.open(url) }
                    result(nil)
                default: result(FlutterMethodNotImplemented)
                }
            } catch { result(FlutterError(code:"device_error",message:"Encrypted storage unavailable",details:nil)) }
        }
    }
    public func application(_ application: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        guard url.scheme == "selavu", url.host == "import", let components=URLComponents(url:url,resolvingAgainstBaseURL:false), let text=components.queryItems?.first(where:{$0.name=="text"})?.value else { return false }
        UserDefaults.standard.set(text,forKey:"selavu.shared")
        return true
    }
    static func key() throws -> SymmetricKey {
        let query: [String: Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"selavu.encryption",kSecAttrAccount as String:"records"]
        var lookup=query
        lookup[kSecReturnData as String]=true
        var item: CFTypeRef?
        let status=SecItemCopyMatching(lookup as CFDictionary,&item)
        if status==errSecSuccess, let data=item as? Data { return SymmetricKey(data:data) }
        if status != errSecItemNotFound { throw NSError(domain:"Keychain",code:Int(status)) }
        let key=SymmetricKey(size:.bits256)
        var insert=query
        insert[kSecValueData as String]=key.withUnsafeBytes { Data($0) }
        insert[kSecAttrAccessible as String]=kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let saved=SecItemAdd(insert as CFDictionary,nil)
        if saved != errSecSuccess { throw NSError(domain:"Keychain",code:Int(saved)) }
        return key
    }
}
