import AVFoundation

/// What macOS has said about OpenBrowser using the camera and microphone, for openbrowser.log (#286). Reading
/// it asks nothing: macOS's own question comes up only when a page opens the device.
struct CaptureAccess {
    var authorization: (AVMediaType) -> AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for:)

    var camera: PermissionAsk.DeviceAccess { access(.video) }
    var microphone: PermissionAsk.DeviceAccess { access(.audio) }

    private func access(_ media: AVMediaType) -> PermissionAsk.DeviceAccess {
        switch authorization(media) {
        case .authorized: return .allowed
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notAsked
        @unknown default: return .notAsked
        }
    }
}
