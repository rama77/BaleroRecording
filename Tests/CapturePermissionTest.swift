import AVFoundation

@main struct CapturePermissionTest {
    static func main() async {
        for status in [AVAuthorizationStatus.authorized, .denied, .restricted, .authorized] {
            let allowed = await CapturePermission.resolve(status) {
                fatalError("Unexpected request for status \(status)")
            }
            precondition(allowed == (status == .authorized))
        }
        for answer in [true, false] {
            var calls = 0
            let allowed = await CapturePermission.resolve(.notDetermined) {
                calls += 1
                return answer
            }
            precondition(calls == 1 && allowed == answer)
        }
        print("CapturePermission OK")
    }
}
