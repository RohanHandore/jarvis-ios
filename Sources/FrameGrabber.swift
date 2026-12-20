import AVFoundation
import UIKit

/// One photo from the phone camera, handed back as JPEG. Used for the look lane while the
/// glasses stream their own take.
final class FrameGrabber: NSObject, AVCapturePhotoCaptureDelegate {
    private let done: (Data?) -> Void
    private var fired = false

    init(done: @escaping (Data?) -> Void) {
        self.done = done
    }

    func shoot(_ output: AVCapturePhotoOutput) {
        guard !fired else { return }
        fired = true
        let settings = AVCapturePhotoSettings()
        settings.photoQualityPrioritization = .speed
        output.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        done(photo.fileDataRepresentation())
    }
}
