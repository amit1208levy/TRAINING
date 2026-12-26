#if canImport(Vision)
import CoreGraphics
import Foundation
import ImageIO
import TrainingCore
import Vision

/// A screenshot of a workout in Strava. It is read on the device and never sent anywhere.
public struct Screenshot {
    public let image: CGImage
    private let capturedOn: Date?
    private let calendar: Calendar

    /// Larger than any iPhone screenshot, and small enough that a huge image can't fill the memory.
    private static let maxPixelSize = 3000

    public init(data: Data, weeks: WeekCalendar) throws {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.maxPixelSize,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw ScreenshotProblem.unreadableImage }
        self.image = image
        calendar = weeks.calendar
        capturedOn = Self.captureDay(of: source, calendar: calendar)
    }

    public func workout() async throws -> Workout {
        try await workout(readingWith: [.accurate, .fast])
    }

    /// Reads with the next level only if something is still missing.
    func workout(readingWith levels: [VNRequestTextRecognitionLevel]) async throws -> Workout {
        var lines: [TextLine] = []
        var text = StravaText(lines: lines, capturedOn: capturedOn, calendar: calendar)
        for level in levels where !text.isComplete {
            try Task.checkCancellation()
            // If one level fails, the next one may still work.
            lines += (try? Self.lines(in: image, level: level)) ?? []
            text = StravaText(lines: lines, capturedOn: capturedOn, calendar: calendar)
        }
        return try text.workout()
    }

    private static func lines(in image: CGImage, level: VNRequestTextRecognitionLevel) throws -> [TextLine] {
        let request = VNRecognizeTextRequest()
        // On iOS 27 the newest accurate model drops and garbles lines, so this uses
        // the one before it. The fast model did not change.
        if level == .accurate, VNRecognizeTextRequest.supportedRevisions.contains(VNRecognizeTextRequestRevision2) {
            request.revision = VNRecognizeTextRequestRevision2
        }
        request.recognitionLevel = level
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            // Vision measures from the bottom left corner.
            let box = observation.boundingBox
            return TextLine(text, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
        }
    }

    /// The day written into the file when the screenshot was taken, in the phone's local time.
    private static func captureDay(of source: CGImageSource, calendar: Calendar) -> Date? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let xmp = CGImageSourceCopyMetadataAtIndex(source, 0, nil).flatMap {
            CGImageMetadataCopyStringValueWithPath($0, nil, "photoshop:DateCreated" as CFString) as String?
        }
        for text in [exif?[kCGImagePropertyExifDateTimeOriginal] as? String, xmp] {
            // "2026:12:24 20:15:12" or "2026-12-24T20:15:12"
            guard let match = text?.prefixMatch(of: #/(\d{4})[:-](\d{2})[:-](\d{2})/#),
                  let year = Int(match.1), let month = Int(match.2), let day = Int(match.3) else { continue }
            return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
        }
        return nil
    }
}
#endif
