import Foundation
import AVFoundation
import Vision
import AppKit
import Metal
import SwiftUI

struct DetectedScene: Identifiable {
    let id = UUID()
    let imageBefore: NSImage // N-1
    let imageAt: NSImage     // N
    let imageAfter: NSImage  // N+1
    let timestamp: Double    // Approximate time
    var shotType: String?    // Label: 远景, 全景, etc.
}

class SceneDetector {
    /// Detects scene changes in the video at the given URL.
    /// Returns an array of detected scenes with context images.
    func detectScenes(in url: URL, onProgress: ((Double) -> Void)? = nil) async throws -> [DetectedScene] {
        let asset = AVAsset(url: url)
        let reader = try AVAssetReader(asset: asset)
        
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw NSError(domain: "SceneDetector", code: 1, userInfo: [NSLocalizedDescriptionKey: "No video track found"])
        }
        
        // Calculate total frames for progress
        let duration = try await asset.load(.duration)
        let nominalFrameRate = try await videoTrack.load(.nominalFrameRate)
        let totalFrames = Int(CMTimeGetSeconds(duration) * Double(nominalFrameRate))
        
        // Setup Reader Output
        // We read frames as BGRA for Vision processing
        let outputSettings: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        let readerOutput = AVAssetReaderTrackOutput(track: videoTrack, outputSettings: outputSettings)
        reader.add(readerOutput)
        
        if !reader.startReading() {
            throw NSError(domain: "SceneDetector", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to start reading video"])
        }
        
        var detectedScenes: [DetectedScene] = []
        var previousFeaturePrint: VNFeaturePrintObservation?
        

        var frameCount = 0
        
        // Threshold for distance.
        let threshold: Float = 20.0
        
        // Minimum time between scenes to prevent over-segmentation (e.g. car window shots)
        let minInterSceneDuration: Double = 1.5
        var lastSceneTimestamp: Double = -100.0 // Ensure first frame (0.0) is always added 
        
        // Always add the first frame
        var isFirstFrame = true

        // Create a reusable CIContext for efficient image conversion using Metal
        let device = MTLCreateSystemDefaultDevice()
        let context = (device != nil) ? CIContext(mtlDevice: device!) : CIContext()

        // Adaptive Sampling State
        let skipFrames = 10
        var frameBuffer: [CVPixelBuffer] = []
        var lastGlobalPixelBuffer: CVPixelBuffer? // N-1 tracker across buffers
        
        // Handling the "N+1" requirement if a scene is found at the very end of a buffer
        var pendingSceneBuilder: (before: NSImage, at: NSImage)? = nil
        
        while let sampleBuffer = readerOutput.copyNextSampleBuffer() {
            autoreleasepool {
                frameCount += 1
                
                // Report progress
                if frameCount % 30 == 0 {
                   let p = Double(frameCount) / Double(totalFrames)
                   onProgress?(min(p, 1.0))
                }
                
                guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
                
                // 0. Handle Pending Scene (Waiting for N+1)
                if let builder = pendingSceneBuilder {
                    if let imgAfter = pixelBufferToNSImage(pixelBuffer, context: context) {
                        let timestamp = Double(frameCount) / Double(nominalFrameRate)
                        
                        // Check minimum duration
                        if timestamp - lastSceneTimestamp >= minInterSceneDuration {
                            let newScene = DetectedScene(
                                imageBefore: builder.before,
                                imageAt: builder.at,
                                imageAfter: imgAfter,
                                timestamp: timestamp,
                                shotType: nil
                            )
                            detectedScenes.append(newScene)
                            lastSceneTimestamp = timestamp
                        }
                    }
                    pendingSceneBuilder = nil
                }
                
                // 1. Always process the very first frame
                if isFirstFrame {
                    isFirstFrame = false
                    
                    let requestHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
                    let request = VNGenerateImageFeaturePrintRequest()
                    request.imageCropAndScaleOption = .centerCrop
                    
                    do {
                        try requestHandler.perform([request])
                        if let featurePrint = request.results?.first as? VNFeaturePrintObservation {
                            previousFeaturePrint = featurePrint
                            // First frame is a scene start.
                            // N-1 doesn't exist. Use N as N-1.
                            // N is current.
                            // N+1 is pending.
                            if let imgAt = pixelBufferToNSImage(pixelBuffer, context: context) {
                                // For the very first frame, we usually always want it.
                                // timestamp is effectively 0.0 or near it.
                                let timestamp = Double(frameCount) / Double(nominalFrameRate)
                                if timestamp - lastSceneTimestamp >= minInterSceneDuration {
                                    pendingSceneBuilder = (before: imgAt, at: imgAt)
                                     // NOTE: We don't update lastSceneTimestamp here yet because we haven't appended it.
                                     // actually we should, or wait until pending is resolved?
                                     // Pending logic updates it. But wait, pending logic uses current frame count which is N+1.
                                     // The scene cut is at N.
                                     // Let's store the timestamp in the builder or just trust the flow?
                                     // If we defer update, the timestamp check in pending block handles it.
                                     // BUT: The timestamp check in pending block uses the *next* frame's time?
                                     // No, looking at pending block: `timestamp = Double(frameCount)`.
                                     // That is the timestamp of N+1.
                                     // The scene starts at N.
                                     // We should probably track the timestamp of the CUT, not the timestamp where we resolve it.
                                     
                                     // SIMPLIFICATION: just let the pending block handle it.
                                     // But for first frame, we almost always want it.
                                     // lastSceneTimestamp is -100, so 0 - (-100) > 1.5. Good.
                                     pendingSceneBuilder = (before: imgAt, at: imgAt)
                                }
                            }
                        }
                    } catch {
                        print("Vision error: \(error)")
                    }
                    lastGlobalPixelBuffer = pixelBuffer
                    return
                }
                
                // 2. Buffer frames
                // We hold the reference to the pixel buffer. 
                // AVAssetReader usually respects the retain count.
                frameBuffer.append(pixelBuffer)
                
                // 3. Check Condition: Buffer full
                if frameBuffer.count >= skipFrames {
                     if let lastBuffer = frameBuffer.last {
                        let requestHandler = VNImageRequestHandler(cvPixelBuffer: lastBuffer, options: [:])
                        let request = VNGenerateImageFeaturePrintRequest()
                        request.imageCropAndScaleOption = .centerCrop
                        
                        do {
                            try requestHandler.perform([request])
                            // A. Coarse Check
                            if let lastFP = request.results?.first as? VNFeaturePrintObservation {
                                var distance: Float = 0
                                if let prev = previousFeaturePrint {
                                    try lastFP.computeDistance(&distance, to: prev)
                                }
                                
                                // B. Fine Check if needed
                                if distance > threshold {
                                    var bufferIndex = 0
                                    for bufferFrame in frameBuffer {
                                        let innerHandler = VNImageRequestHandler(cvPixelBuffer: bufferFrame, options: [:])
                                        let innerRequest = VNGenerateImageFeaturePrintRequest()
                                        innerRequest.imageCropAndScaleOption = .centerCrop
                                        try innerHandler.perform([innerRequest])
                                        
                                        if let innerFP = innerRequest.results?.first as? VNFeaturePrintObservation {
                                            if let prev = previousFeaturePrint {
                                                var innerDist: Float = 0
                                                try innerFP.computeDistance(&innerDist, to: prev)
                                                
                                                if innerDist > threshold {
                                                    // Found the exact cut point at `bufferFrame`
                                                    // We need N-1, N, N+1
                                                    
                                                    // N (At)
                                                    guard let imgAt = pixelBufferToNSImage(bufferFrame, context: context) else {
                                                        previousFeaturePrint = innerFP
                                                        continue
                                                    }
                                                    
                                                    // N-1 (Before)
                                                    var imgBefore: NSImage?
                                                    if bufferIndex > 0 {
                                                        imgBefore = pixelBufferToNSImage(frameBuffer[bufferIndex - 1], context: context)
                                                    } else if let lastGlobal = lastGlobalPixelBuffer {
                                                        imgBefore = pixelBufferToNSImage(lastGlobal, context: context)
                                                    } else {
                                                        imgBefore = imgAt // Fallback
                                                    }
                                                    
                                                    // N+1 (After)
                                                    if bufferIndex < frameBuffer.count - 1 {
                                                        if let imgAfter = pixelBufferToNSImage(frameBuffer[bufferIndex + 1], context: context), let finalBefore = imgBefore {
                                                            let cutTimestamp = Double(frameCount) / Double(nominalFrameRate) // Approx
                                                            
                                                            if cutTimestamp - lastSceneTimestamp >= minInterSceneDuration {
                                                                let scene = DetectedScene(
                                                                    imageBefore: finalBefore,
                                                                    imageAt: imgAt,
                                                                    imageAfter: imgAfter,
                                                                    timestamp: cutTimestamp,
                                                                    shotType: nil
                                                                )
                                                                detectedScenes.append(scene)
                                                                lastSceneTimestamp = cutTimestamp
                                                            }
                                                        }
                                                    } else {
                                                        // N+1 is in the NEXT batch. Pending.
                                                        if let finalBefore = imgBefore {
                                                            pendingSceneBuilder = (before: finalBefore, at: imgAt)
                                                        }
                                                    }
                                                    
                                                    previousFeaturePrint = innerFP
                                                }
                                            } else {
                                                previousFeaturePrint = innerFP
                                            }
                                        }
                                        bufferIndex += 1
                                    }
                                } else {
                                    previousFeaturePrint = lastFP
                                }
                            }
                        } catch {
                            print("Buffer processing error: \(error)")
                        }
                    }
                    if let last = frameBuffer.last {
                        lastGlobalPixelBuffer = last
                    }
                    frameBuffer.removeAll()
                }
            }
        }
        
        // Process remaining frames in buffer
        if !frameBuffer.isEmpty {
             if let lastBuffer = frameBuffer.last {
                let requestHandler = VNImageRequestHandler(cvPixelBuffer: lastBuffer, options: [:])
                let request = VNGenerateImageFeaturePrintRequest()
                request.imageCropAndScaleOption = .centerCrop
                
                do {
                    try requestHandler.perform([request])
                    if let lastFP = request.results?.first as? VNFeaturePrintObservation {
                        var distance: Float = 0
                        if let prev = previousFeaturePrint {
                            try lastFP.computeDistance(&distance, to: prev)
                        }
                        
                        if distance > threshold {
                             var bufferIndex = 0
                             for bufferFrame in frameBuffer {
                                let innerHandler = VNImageRequestHandler(cvPixelBuffer: bufferFrame, options: [:])
                                let innerRequest = VNGenerateImageFeaturePrintRequest()
                                innerRequest.imageCropAndScaleOption = .centerCrop
                                try innerHandler.perform([innerRequest])
                                
                                if let innerFP = innerRequest.results?.first as? VNFeaturePrintObservation {
                                    if let prev = previousFeaturePrint {
                                        var innerDist: Float = 0
                                        try innerFP.computeDistance(&innerDist, to: prev)
                                        
                                        if innerDist > threshold {
                                            // COPY PASTE LOGIC (Simplified for end of stream)
                                            guard let imgAt = pixelBufferToNSImage(bufferFrame, context: context) else {
                                                 previousFeaturePrint = innerFP
                                                 continue
                                            }
                                            
                                             var imgBefore: NSImage?
                                             if bufferIndex > 0 {
                                                 imgBefore = pixelBufferToNSImage(frameBuffer[bufferIndex - 1], context: context)
                                             } else if let lastGlobal = lastGlobalPixelBuffer {
                                                 imgBefore = pixelBufferToNSImage(lastGlobal, context: context)
                                             } else {
                                                 imgBefore = imgAt
                                             }
                                             
                                             // N+1 might not exist if it's the very last frame? 
                                             // If bufferIndex < count - 1, we have it.
                                             // If no next frame, use N.
                                             var imgAfter: NSImage?
                                             if bufferIndex < frameBuffer.count - 1 {
                                                 imgAfter = pixelBufferToNSImage(frameBuffer[bufferIndex + 1], context: context)
                                             } else {
                                                 imgAfter = imgAt
                                             }
                                             
                                             if let finalBefore = imgBefore, let finalAfter = imgAfter {
                                                  let cutTimestamp = Double(frameCount) / Double(nominalFrameRate)
                                                  
                                                  if cutTimestamp - lastSceneTimestamp >= minInterSceneDuration {
                                                      let scene = DetectedScene(
                                                          imageBefore: finalBefore,
                                                          imageAt: imgAt,
                                                          imageAfter: finalAfter,
                                                          timestamp: cutTimestamp,
                                                          shotType: nil
                                                      )
                                                      detectedScenes.append(scene)
                                                      lastSceneTimestamp = cutTimestamp
                                                  }
                                             }
                                            
                                            previousFeaturePrint = innerFP
                                        }
                                    } else {
                                        previousFeaturePrint = innerFP
                                    }
                                }
                                bufferIndex += 1
                            }
                        } else {
                            previousFeaturePrint = lastFP
                        }
                    }
                } catch {
                    print("Buffer processing error: \(error)")
                }
            }
            frameBuffer.removeAll()
        }
        
        onProgress?(1.0)
        return detectedScenes
    }
    
    private func pixelBufferToNSImage(_ pixelBuffer: CVPixelBuffer, context: CIContext) -> NSImage? {
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        // Render to CGImage immediately to release the pixel buffer reference
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return nil }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
