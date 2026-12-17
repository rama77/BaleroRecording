import AVFoundation

enum CapturePermission {
    static func allowed(for type: AVMediaType) async -> Bool {
        await resolve(AVCaptureDevice.authorizationStatus(for: type)) {
            await AVCaptureDevice.requestAccess(for: type)
        }
    }

    static func resolve(_ status: AVAuthorizationStatus, request: () async -> Bool) async -> Bool {
        switch status {
        case .authorized: return true
        case .notDetermined: return await request()
        case .denied, .restricted: return false
        @unknown default: return false
        }
    }
}
