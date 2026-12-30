import AVFoundation
import Cocoa

/// Takes a short burst of photos and saves them to ~/Pictures/Intruders.
final class Camera: NSObject, AVCapturePhotoCaptureDelegate {
    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Pictures/Intruders", isDirectory: true)

    private let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")

    /// Called on the main queue for every saved photo.
    var onPhoto: ((NSImage) -> Void)?

    /// Returns nil when there is no usable camera. The camera light stays off until `burst`.
    static func make() -> Camera? {
        let camera = Camera()
        return camera.connect() ? camera : nil
    }

    private func connect() -> Bool {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
              let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.sessionPreset = .photo
        session.addInput(input)
        session.addOutput(output)
        return true
    }

    func burst(_ count: Int = 3) {
        queue.async { [self] in
            session.startRunning()
            for shot in 0..<count {
                Thread.sleep(forTimeInterval: shot == 0 ? 1 : 1.5) // the first pause lets the exposure settle
                guard session.isRunning else { break }
                output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
            Thread.sleep(forTimeInterval: 2)
            session.stopRunning()
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(), let image = NSImage(data: data) else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss-SSS"
        let url = Self.folder.appendingPathComponent("intruder-\(formatter.string(from: Date())).jpg")
        do {
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try data.write(to: url)
        } catch {
            NSLog("Could not save photo: \(error.localizedDescription)")
            return
        }
        DispatchQueue.main.async { self.onPhoto?(image) }
    }
}
