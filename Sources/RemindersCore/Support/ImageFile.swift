import Foundation
import ImageIO
import UniformTypeIdentifiers

/// An image file read into memory, ready to attach to a reminder.
struct ImageFile: Sendable, Equatable {
    let data: Data
    let typeIdentifier: String
    let width: Int
    let height: Int

    /// Reads and checks the image at `path`, which must be absolute (or start with `~`).
    static func load(path: String) throws(RemindersError) -> ImageFile {
        guard path.hasPrefix("/") || path.hasPrefix("~") else {
            throw .invalidImage(path: path, reason: "use an absolute path")
        }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentTypeKey]
        guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else {
            throw .invalidImage(path: path, reason: "there is no file there")
        }
        guard let type = values.contentType, type.conforms(to: .image) else {
            throw .invalidImage(path: path, reason: "it isn't an image")
        }
        guard (values.fileSize ?? 0) <= ReminderLimits.imageBytes else {
            throw .invalidImage(path: path, reason: "it is larger than 20 MB")
        }
        guard let data = try? Data(contentsOf: url) else {
            throw .invalidImage(path: path, reason: "it can't be read")
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else {
            throw .invalidImage(path: path, reason: "its image data can't be decoded")
        }
        return ImageFile(data: data, typeIdentifier: type.identifier, width: width, height: height)
    }
}
