import Foundation
import Vision
import AppKit

private struct TrainingSample: Codable {
    let imageName: String
    let shotType: String
}

class ShotClassifier {
    static let shared = ShotClassifier()

    private var samples: [TrainingSample] = []
    private var featureCache: [(featurePrint: VNFeaturePrintObservation, shotType: String)] = []

    private let storageDir: URL
    private let metadataURL: URL

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        storageDir = appSupport.appendingPathComponent("ClipAssistant/ShotClassifier")
        metadataURL = storageDir.appendingPathComponent("metadata.json")
        try? FileManager.default.createDirectory(at: storageDir, withIntermediateDirectories: true)
        loadFromDisk()
    }

    var sampleCount: Int { samples.count }
    var isReady: Bool { !featureCache.isEmpty }

    func addSamples(from clips: [ResolveClip]) {
        let labeled = clips.filter { $0.shotType != nil && !$0.shotType!.isEmpty }
        guard !labeled.isEmpty else { return }

        for clip in labeled {
            guard let image = NSImage(contentsOfFile: clip.imagePath),
                  let shotType = clip.shotType else { continue }
            saveTrainingImage(image: image, shotType: shotType)
        }
        saveToDisk()
    }

    func addSample(image: NSImage, shotType: String) {
        saveTrainingImage(image: image, shotType: shotType)
        saveToDisk()
    }

    func predict(image: NSImage) -> String? {
        guard isReady,
              let queryFP = extractFeaturePrint(from: image) else { return nil }

        var bestDistance: Float = .greatestFiniteMagnitude
        var bestLabel: String?

        for (fp, label) in featureCache {
            var distance: Float = 0
            do {
                try queryFP.computeDistance(&distance, to: fp)
                if distance < bestDistance {
                    bestDistance = distance
                    bestLabel = label
                }
            } catch {
                continue
            }
        }

        return bestLabel
    }

    private func saveTrainingImage(image: NSImage, shotType: String) {
        let imageName = "\(Date().timeIntervalSince1970)_\(UUID().uuidString.prefix(8)).jpg"
        let imageURL = storageDir.appendingPathComponent(imageName)

        guard let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else { return }

        try? jpegData.write(to: imageURL)
        samples.append(TrainingSample(imageName: imageName, shotType: shotType))

        if let fp = extractFeaturePrint(from: image) {
            featureCache.append((fp, shotType))
        }
    }

    private func extractFeaturePrint(from image: NSImage) -> VNFeaturePrintObservation? {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let request = VNGenerateImageFeaturePrintRequest()
        request.imageCropAndScaleOption = .centerCrop
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            return request.results?.first as? VNFeaturePrintObservation
        } catch {
            print("ShotClassifier: Feature extraction error: \(error)")
            return nil
        }
    }

    private func saveToDisk() {
        guard let data = try? JSONEncoder().encode(samples) else { return }
        try? data.write(to: metadataURL)
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: metadataURL),
              let loaded = try? JSONDecoder().decode([TrainingSample].self, from: data) else { return }
        samples = loaded
        rebuildCache()
    }

    private func rebuildCache() {
        featureCache.removeAll()
        for sample in samples {
            let imageURL = storageDir.appendingPathComponent(sample.imageName)
            guard let image = NSImage(contentsOfFile: imageURL.path),
                  let fp = extractFeaturePrint(from: image) else { continue }
            featureCache.append((fp, sample.shotType))
        }
    }
}
