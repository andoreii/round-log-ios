import Observation
import UIKit

struct PhotoCrop: Codable, Equatable {
    var scale: CGFloat = 1
    var x: CGFloat = 0
    var y: CGFloat = 0
}

@Observable
final class ProfilePhoto {
    static let shared = ProfilePhoto()

    private(set) var avatar: UIImage?
    private(set) var original: UIImage?
    private(set) var crop = PhotoCrop()

    private let folder: URL
    private var avatarURL: URL { folder.appendingPathComponent("profile-avatar.jpg") }
    private var originalURL: URL { folder.appendingPathComponent("profile-original.jpg") }
    private static let cropKey = "profile.photoCrop"

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent("Profile", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        avatar = UIImage(contentsOfFile: avatarURL.path)
        original = UIImage(contentsOfFile: originalURL.path)
        if let data = UserDefaults.standard.data(forKey: Self.cropKey),
           let c = try? JSONDecoder().decode(PhotoCrop.self, from: data) {
            crop = c
        }
    }

    func set(original image: UIImage, crop: PhotoCrop) {
        let source = image.downscaled(maxSide: 2048)
        let rendered = Self.render(source, crop: crop, side: 600)
        try? source.jpegData(compressionQuality: 0.9)?.write(to: originalURL, options: .atomic)
        try? rendered.jpegData(compressionQuality: 0.9)?.write(to: avatarURL, options: .atomic)
        if let data = try? JSONEncoder().encode(crop) { UserDefaults.standard.set(data, forKey: Self.cropKey) }
        original = source
        self.crop = crop
        avatar = rendered
    }

    func remove() {
        try? FileManager.default.removeItem(at: avatarURL)
        try? FileManager.default.removeItem(at: originalURL)
        UserDefaults.standard.removeObject(forKey: Self.cropKey)
        avatar = nil
        original = nil
        crop = PhotoCrop()
    }

    static func render(_ image: UIImage, crop: PhotoCrop, side: CGFloat) -> UIImage {
        let w = image.size.width, h = image.size.height
        let d = min(w, h) / crop.scale
        let cx = w / 2 - crop.x * d
        let cy = h / 2 - crop.y * d
        let k = side / d
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: -(cx - d / 2) * k, y: -(cy - d / 2) * k, width: w * k, height: h * k))
        }
    }
}

extension UIImage {
    func downscaled(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        let k = min(1, maxSide / longest)
        let target = CGSize(width: (size.width * k).rounded(), height: (size.height * k).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
