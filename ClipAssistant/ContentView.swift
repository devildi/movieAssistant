//
//  ContentView.swift
//  movieAssistant
//
//  Created by DevilDI on 2025/12/9.
//

import SwiftUI
import AVFoundation
import AVKit

struct ViewHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct ContentView: View {
    @State private var previewImage: NSImage?
    @State private var isTargeted = false
    @State private var errorMessage: String?
    @State private var videoDuration: String = "--:--"
    @State private var videoFPS: String = "-- fps"
    @State private var hasVideoLoaded = false
    @State private var scenes: [DetectedScene] = []
    @State private var currentReviewIndex = 0
    @State private var isLabeling = false
    @State private var isProcessing = false
    @State private var progress: Double = 0.0
    @State private var videoURL: URL?
    
    @State private var player: AVPlayer?
    @State private var isPlaying = false
    
    @State private var resolveClips: [ResolveClip] = []
    @State private var showResolveLabeling = false
    @State private var currentFPS: Double = 0.0
    @State private var currentPlaybackTime: Double = 0.0
    
    var body: some View {
        Group {
            if showResolveLabeling {
               ShotLabelingView(clips: $resolveClips, isPresented: $showResolveLabeling)
                   .frame(maxWidth: .infinity)
                   .background(GeometryReader { geo in
                        Color.clear.preference(key: ViewHeightKey.self, value: geo.size.height)
                   })
            } else if let previewImage = previewImage {
                ScrollView {
                    VStack(spacing: 20) {
                        // Video Preview & Progress
                        if scenes.isEmpty || isProcessing {
                            ZStack {
                                if isPlaying, let player = player {
                                    NativeVideoPlayer(player: player)
                                } else {
                                    Image(nsImage: previewImage)
                                        .resizable()
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [10]))
                                                .foregroundColor(isTargeted ? .accentColor : .gray.opacity(0.5))
                                        )
                                        .overlay(
                                            Group {
                                                if !isProcessing {
                                                    Button(action: {
                                                        if let url = videoURL {
                                                            let newPlayer = AVPlayer(url: url)
                                                            self.player = newPlayer
                                                            self.isPlaying = true
                                                            newPlayer.play()
                                                            
                                                            // Add Time Observer
                                                            newPlayer.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.1, preferredTimescale: 600), queue: .main) { time in
                                                                self.currentPlaybackTime = time.seconds
                                                            }
                                                        }
                                                    }) {
                                                        Image(systemName: "play.circle.fill")
                                                            .font(.system(size: 60))
                                                            .foregroundColor(.white.opacity(0.8))
                                                            .shadow(radius: 4)
                                                    }
                                                    .buttonStyle(.plain)
                                                }
                                            }
                                        )
                                }
                            }
                            .aspectRatio(previewImage.size.height > 0 ? previewImage.size.width / previewImage.size.height : 1.77, contentMode: .fit)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                Group {
                                    if isProcessing {
                                        Text("\(Int(progress * 100))%")
                                            .font(.largeTitle)
                                            .fontWeight(.bold)
                                            .foregroundColor(.white)
                                            .padding()
                                            .background(Color.black.opacity(0.7))
                                            .cornerRadius(10)
                                    }
                                }
                            )
                            .overlay(alignment: .bottom) {
                                if isProcessing {
                                    ProgressView(value: progress)
                                        .progressViewStyle(.linear)
                                        .tint(.blue)
                                        .padding(.horizontal, 0)
                                        .padding(.bottom, 0)
                                }
                            }
                        }
                        
                        // Manual Verification Interface
                        if !scenes.isEmpty && currentReviewIndex < scenes.count && !isLabeling {
                            VStack(spacing: 20) {
                                Text("Manual Verification (\(currentReviewIndex + 1)/\(scenes.count))")
                                    .font(.headline)
                                
                                HStack(spacing: 15) {
                                    VStack {
                                        Text("Previous Frame")
                                            .font(.caption)
                                        Image(nsImage: scenes[currentReviewIndex].imageBefore)
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                            .frame(height: 150)
                                            .border(Color.gray, width: 1)
                                    }
                                    
                                    VStack {
                                        Text("Cut Frame")
                                            .font(.caption)
                                            .fontWeight(.bold)
                                        Image(nsImage: scenes[currentReviewIndex].imageAt)
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                            .frame(height: 150)
                                            .border(Color.red, width: 2)
                                    }
                                    
                                    VStack {
                                        Text("Next Frame")
                                            .font(.caption)
                                        Image(nsImage: scenes[currentReviewIndex].imageAfter)
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                            .frame(height: 150)
                                            .border(Color.gray, width: 1)
                                    }
                                }
                                
                                HStack(spacing: 30) {
                                    Button(action: {
                                        if currentReviewIndex > 0 {
                                            currentReviewIndex -= 1
                                        }
                                    }) {
                                        Text("Previous Cut")
                                            .foregroundColor(.white)
                                            .padding()
                                            .background(Color.blue)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(currentReviewIndex == 0)
                                    
                                    Button(action: {
                                        // Delete current scene
                                        scenes.remove(at: currentReviewIndex)
                                        // Adjust index if needed
                                        if currentReviewIndex >= scenes.count && currentReviewIndex > 0 {
                                            currentReviewIndex -= 1
                                        }
                                    }) {
                                        Text("Delete Cut")
                                            .foregroundColor(.white)
                                            .padding()
                                            .background(Color.red)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                    
                                    Button(action: {
                                        if currentReviewIndex < scenes.count - 1 {
                                            currentReviewIndex += 1
                                        }
                                    }) {
                                        Text("Next Cut")
                                            .foregroundColor(.white)
                                            .padding()
                                            .background(Color.blue)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(currentReviewIndex >= scenes.count - 1)
                                    
                                    Button(action: {
                                        isLabeling = true
                                        currentReviewIndex = 0 // Reset index for labeling
                                    }) {
                                        Text("完成回测")
                                            .foregroundColor(.white)
                                            .padding()
                                            .background(Color.blue)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding()
                            .background(Color.black.opacity(0.05))
                            .cornerRadius(10)
                        } else if isLabeling && !scenes.isEmpty && currentReviewIndex < scenes.count {
                             // MARK: - Shot Labeling Interface
                             VStack(spacing: 20) {
                                Text("Shot Labeling (\(currentReviewIndex + 1)/\(scenes.count))")
                                    .font(.headline)
                                
                                // Show First Frame of Current Clip
                                // Note: scenes[i].imageAt is the start of the i-th clip (the cut point).
                                Image(nsImage: scenes[currentReviewIndex].imageAt)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .border(Color.gray, width: 1)
                                
                                // Label Buttons
                                HStack(spacing: 15) {
                                    ForEach(["远景", "全景", "中景", "近景", "特写"], id: \.self) { label in
                                        Button(action: {
                                            scenes[currentReviewIndex].shotType = label
                                            // Auto-advance with delay
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                                if currentReviewIndex < scenes.count - 1 {
                                                    currentReviewIndex += 1
                                                }
                                            }
                                        }) {
                                            Text(label)
                                                .font(.body)
                                                .padding(.horizontal, 15)
                                                .padding(.vertical, 8)
                                                .background(scenes[currentReviewIndex].shotType == label ? Color.green : Color.gray.opacity(0.2))
                                                .foregroundColor(scenes[currentReviewIndex].shotType == label ? .white : .primary)
                                                .cornerRadius(8)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                
                                // Navigation
                                HStack(spacing: 30) {
                                    Button(action: {
                                        if currentReviewIndex > 0 {
                                            currentReviewIndex -= 1
                                        }
                                    }) {
                                        Text("上一个")
                                            .font(.body)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 15)
                                            .padding(.vertical, 8)
                                            .background(Color.gray)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(currentReviewIndex == 0)
                                    
                                    Button(action: {
                                        // Finish Labeling and Generate Analytics Data
                                        Task {
                                            guard let url = videoURL else {
                                                isLabeling = false
                                                return
                                            }
                                            
                                            // 1. Get Video Properties for accurate duration calculation
                                            let asset = AVAsset(url: url)
                                            let totalWith: Double
                                            if let duration = try? await asset.load(.duration) {
                                                totalWith = CMTimeGetSeconds(duration)
                                            } else {
                                                totalWith = 0
                                            }
                                            
                                            let fps = self.currentFPS > 0 ? self.currentFPS : 30.0
                                            
                                            // 2. Prepare Temp Directory for Images
                                            let fileManager = FileManager.default
                                            let tempDir = fileManager.temporaryDirectory.appendingPathComponent("manual_clips_\(UUID().uuidString)")
                                            try? fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
                                            
                                            var newClips: [ResolveClip] = []
                                            
                                            // 3. Convert Scenes to ResolveClips
                                            for i in 0..<scenes.count {
                                                let scene = scenes[i]
                                                let startFrame = Int(scene.timestamp * fps)
                                                
                                                // Save Image
                                                let imagePath = tempDir.appendingPathComponent("frame_\(startFrame).jpg").path
                                                if let tiff = scene.imageAt.tiffRepresentation,
                                                   let bitmap = NSBitmapImageRep(data: tiff),
                                                   let data = bitmap.representation(using: .jpeg, properties: [:]) {
                                                    try? data.write(to: URL(fileURLWithPath: imagePath))
                                                }
                                                
                                                // Calculate Duration
                                                let nextTimestamp: Double
                                                if i < scenes.count - 1 {
                                                    nextTimestamp = scenes[i+1].timestamp
                                                } else {
                                                    nextTimestamp = totalWith > 0 ? totalWith : (scene.timestamp + 5.0)
                                                }
                                                
                                                let durationSeconds = max(0.1, nextTimestamp - scene.timestamp)
                                                let durationFrames = Int(durationSeconds * fps)
                                                
                                                let clip = ResolveClip(
                                                    name: "Scene \(i+1)",
                                                    duration: durationFrames,
                                                    startFrame: startFrame,
                                                    imagePath: imagePath,
                                                    shotType: scene.shotType
                                                )
                                                newClips.append(clip)
                                            }
                                            
                                            await MainActor.run {
                                                self.resolveClips = newClips
                                                self.scenes = [] // Clear scenes to show Main Player
                                                self.isLabeling = false
                                            }
                                        } 
                                    }) {
                                        Text("完成")
                                            .font(.body)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 15)
                                            .padding(.vertical, 8)
                                            .background(scenes.allSatisfy { $0.shotType != nil } ? Color.blue : Color.gray)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!scenes.allSatisfy { $0.shotType != nil })

                                    Button(action: {
                                        if currentReviewIndex < scenes.count - 1 {
                                            currentReviewIndex += 1
                                        }
                                    }) {
                                        Text("下一个")
                                            .font(.body)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 15)
                                            .padding(.vertical, 8)
                                            .background(Color.gray)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(currentReviewIndex >= scenes.count - 1)
                                }
                             }
                             .padding()
                             .background(Color.black.opacity(0.05))
                             .cornerRadius(10)
                        } else {
                            // Show Video Preview only when NOT reviewing/labeling
                        }
                        
                        // Bottom Info & Controls
                        if hasVideoLoaded {
                            // Live Shot Info (Centered Above Controls)
                            // Wrap in a fixed height container to prevent layout transitions from triggering display loops
                            Group {
                                if !resolveClips.isEmpty && currentFPS > 0 {
                                    let currentFrame = Int(currentPlaybackTime * currentFPS)
                                    // Search for match
                                    if let match = resolveClips.first(where: {
                                        currentFrame >= $0.startFrame && currentFrame < ($0.startFrame + $0.duration)
                                    }) {
                                        HStack(spacing: 12) {
                                            // Previous Clip Button
                                            Button(action: {
                                                if let index = resolveClips.firstIndex(of: match), index > 0 {
                                                    let prevClip = resolveClips[index - 1]
                                                    let seekTime = Double(prevClip.startFrame) / currentFPS
                                                    player?.seek(to: CMTime(seconds: seekTime, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                                                    player?.play()
                                                }
                                            }) {
                                                Image(systemName: "backward.fill")
                                                    .font(.title2)
                                                    .foregroundColor(.blue)
                                                    .padding(8)
                                                    .background(Color.white.opacity(0.5))
                                                    .clipShape(Circle())
                                            }
                                            .buttonStyle(.plain)
                                            .keyboardShortcut(.leftArrow, modifiers: [])
                                            .padding(.leading, 8)
                                            
                                            Text("景别: \(match.shotType ?? "无")")
                                                .font(.title2)
                                                .fontWeight(.bold)
                                                .foregroundColor(.blue)
                                            
                                            Text("时长: \(String(format: "%.1fs", Double(match.duration) / currentFPS))")
                                                .font(.title2)
                                                .foregroundColor(.secondary)
                                            
                                            // Next Clip Button
                                            Button(action: {
                                                if let index = resolveClips.firstIndex(of: match), index < resolveClips.count - 1 {
                                                    let nextClip = resolveClips[index + 1]
                                                    let seekTime = Double(nextClip.startFrame) / currentFPS
                                                    player?.seek(to: CMTime(seconds: seekTime, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                                                    player?.play()
                                                }
                                            }) {
                                                Image(systemName: "forward.fill") // Using forward as "Next"
                                                    .font(.title2)
                                                    .foregroundColor(.blue)
                                                    .padding(8)
                                                    .background(Color.white.opacity(0.5))
                                                    .clipShape(Circle())
                                            }
                                            .buttonStyle(.plain)
                                            .keyboardShortcut(.rightArrow, modifiers: [])
                                            .padding(.trailing, 8)
                                        }
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity)
                                        .background(Color.white.opacity(0.8))
                                        .cornerRadius(8)
                                    } else {
                                         // Empty state with SAME height characteristics
                                         Text(" ")
                                            .font(.title2)
                                            .padding(.vertical, 8)
                                            .frame(maxWidth: .infinity)
                                    }
                                }
                            }
                            
                            // Shot Distribution Chart
                            if !resolveClips.isEmpty, let previewImage = previewImage {
                                ShotDistributionChartView(
                                    clips: resolveClips,
                                    previewImage: previewImage,
                                    currentFPS: currentFPS,
                                    currentPlaybackTime: $currentPlaybackTime,
                                    player: player
                                )
                            }

                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Duration: \(videoDuration)")
                                    Text("FPS: \(videoFPS)")
                                }
                                .font(.caption)
                                .foregroundColor(.secondary)
                                
                                
                                Spacer()
                                
                                Button(action: {
                                    loadConfig()
                                }) {
                                    Text("加载配置文件")
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 10)
                                        .background(Color.green)
                                        .cornerRadius(8)
                                }
                                .buttonStyle(.plain)

                                if !resolveClips.isEmpty {
                                    Button(action: {
                                        saveConfig()
                                    }) {
                                        Text("导出配置文件")
                                            .font(.headline)
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 20)
                                            .padding(.vertical, 10)
                                            .background(Color.green)
                                            .cornerRadius(8)
                                    }
                                    .buttonStyle(.plain)
                                }
                                
                                Button(action: {
                                    Task {
                                        print("Identifying Shot Types via Resolve API...")
                                        let scriptPath = "/Users/DevilDI/Desktop/projects/movieAssistant/ClipAssistant/Scripts/get_timeline_clips.py"
                                        let tempDir = URL(fileURLWithPath: "/Users/DevilDI/Desktop/resolve")
                                        
                                        // Create temp directory
                                        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
                                        
                                        let process = Process()
                                        process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                                        process.arguments = [scriptPath, "--output-dir", tempDir.path]
                                        
                                        let outPipe = Pipe()
                                        let errPipe = Pipe()
                                        process.standardOutput = outPipe
                                        process.standardError = errPipe
                                        
                                        do {
                                            try process.run()
                                            process.waitUntilExit()
                                            
                                            // Handle stderr (print for debugging but don't parse)
                                            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                                            if let errOutput = String(data: errData, encoding: .utf8), !errOutput.isEmpty {
                                                print("Script Error Output:\n\(errOutput)")
                                            }
                                            
                                            let data = outPipe.fileHandleForReading.readDataToEndOfFile()
                                            if let output = String(data: data, encoding: .utf8) {
                                                print("Raw Script Output: \(output)")
                                                
                                                // Robust JSON Extraction: Find first [ or { and last ] or }
                                                if let jsonStart = output.firstIndex(where: { $0 == "[" || $0 == "{" }),
                                                   let jsonEnd = output.lastIndex(where: { $0 == "]" || $0 == "}" }) {
                                                    let jsonString = String(output[jsonStart...jsonEnd])
                                                    if let jsonData = jsonString.data(using: .utf8) {
                                                        do {
                                                            // 1. Try to decode as Error Dictionary first
                                                            if let errorDict = try? JSONDecoder().decode([String: String].self, from: jsonData),
                                                               let errorMessage = errorDict["error"] {
                                                                await MainActor.run {
                                                                    self.showAlert(message: errorMessage)
                                                                }
                                                                return
                                                            }
                                                            
                                                            // 2. Try to decode as Clips Array
                                                            let clips = try JSONDecoder().decode([ResolveClip].self, from: jsonData)
                                                            await MainActor.run {
                                                                self.resolveClips = clips
                                                                self.showResolveLabeling = true
                                                            }
                                                            print("Loaded \(clips.count) clips from Resolve")
                                                        } catch {
                                                            print("Failed to decode JSON: \(error)")
                                                            await MainActor.run {
                                                                self.showAlert(message: "Failed to decode script output.")
                                                            }
                                                        }
                                                    }
                                                } else {
                                                    print("No JSON found in output.")
                                                    // Only show alert if we really expect JSON but got nothing (and process didn't fail earlier)
                                                    // But here we might want to check for "fusionscript.so" loading error text in output if not JSON.
                                                }
                                            }
                                        } catch {
                                            print("Failed to run script: \(error)")
                                            await MainActor.run {
                                                self.showAlert(message: "Failed to execution script: \(error.localizedDescription)")
                                            }
                                        }
                                    }
                                }) {
                                    Text("识别景别")
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 10)
                                        .background(Color.red)
                                        .cornerRadius(8)
                                }
                                .buttonStyle(.plain)
                            
                                Button(action: {
                                    guard let url = videoURL else { return }
                                    isProcessing = true
                                    progress = 0.0
                                    scenes = []
                                    currentReviewIndex = 0
                                    isLabeling = false
                                    // Reset Player
                                    self.player?.pause()
                                    self.player = nil
                                    self.player = nil
                                    self.isPlaying = false
                                    self.resolveClips = []
                                    self.showResolveLabeling = false
                                    Task {
                                        do {
                                            let detector = SceneDetector()
                                            let detectedScenes = try await detector.detectScenes(in: url) { p in
                                                Task { @MainActor in
                                                    self.progress = p
                                                }
                                            }
                                            await MainActor.run {
                                                self.scenes = detectedScenes
                                                self.isProcessing = false
                                                self.progress = 1.0
                                            }
                                        } catch {
                                            await MainActor.run {
                                                self.errorMessage = "Scene detection failed: \(error.localizedDescription)"
                                                self.isProcessing = false
                                            }
                                        }
                                    }
                                }) {
                                    Text(scenes.isEmpty ? "场景分割" : "重新分割")
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 20)
                                        .padding(.vertical, 10)
                                        .background(Color.blue)
                                        .cornerRadius(8)
                                }
                                .buttonStyle(.plain)
                                .disabled(isProcessing)
                            }
                            .padding(.horizontal)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(GeometryReader { geo in
                        Color.clear.preference(key: ViewHeightKey.self, value: geo.size.height)
                    })
                }
            } else {
                // Empty State
                VStack(spacing: 12) {
                    Image(systemName: "arrow.down.doc.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.gray)
                    Text("Drag video here")
                        .font(.title2)
                        .foregroundColor(.gray)
                    if let errorMessage = errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [10]))
                        .foregroundColor(isTargeted ? .accentColor : .gray.opacity(0.5))
                )
                .padding()
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            guard let provider = providers.first else { return false }
            
            provider.loadDataRepresentation(forTypeIdentifier: "public.file-url") { data, error in
                guard let data = data, let path = String(data: data, encoding: .utf8), let url = URL(string: path) else {
                    return
                }
                
                Task {
                    await generateThumbnail(for: url)
                }
            }
            return true
        }
        .onPreferenceChange(ViewHeightKey.self) { height in
            if previewImage != nil {
                self.adjustWindowHeight(to: height)
            }
        }

    }
    
    private func adjustWindowHeight(to contentHeight: CGFloat) {
        // Defer to next run loop to avoid accessing window frame during layout pass
        DispatchQueue.main.async {
            guard let window = NSApplication.shared.windows.first, let screen = window.screen else { return }
            
            // Prevent conflict with user resizing
            if window.inLiveResize { return }
            
            let maxDisplayHeight = screen.visibleFrame.height - 50
            
            // Window Title Bar Height Calculation
            let currentFrame = window.frame
            let currentContentHeight = window.contentView?.frame.height ?? 0
            let titleBarHeight = currentFrame.height - currentContentHeight
            
            // Target content height (buffer for safety)
            // Note: contentHeight from GeometryReader matches the VStack height.
            let targetContentHeight = min(contentHeight, maxDisplayHeight)
            
            // Only resize if significant change to prevent loops
            if abs(currentContentHeight - targetContentHeight) > 2 {
                let newTotalHeight = targetContentHeight + titleBarHeight
                let heightDelta = newTotalHeight - currentFrame.height
                let newOriginY = currentFrame.origin.y - heightDelta
                
                let newFrame = NSRect(
                    x: currentFrame.origin.x,
                    y: newOriginY,
                    width: currentFrame.width,
                    height: newTotalHeight
                )
                
                window.setFrame(newFrame, display: true, animate: true)
            }
        }
    }
    
    private func generateThumbnail(for url: URL) async {
        await MainActor.run {
            self.videoURL = url
            self.scenes = [] // Clear previous results
            // Reset Player
            self.player?.pause()
            self.player = nil
            self.isPlaying = false
            
            // Reset all other state
            self.resolveClips = []
            self.showResolveLabeling = false
            self.isLabeling = false
            self.isProcessing = false
            self.progress = 0.0
            self.currentReviewIndex = 0
        }
        
        let asset = AVAsset(url: url)
        
        do {
            // Extract Duration
            let duration = try await asset.load(.duration)
            let seconds = CMTimeGetSeconds(duration)
            let durationString = String(format: "%02d:%02d", Int(seconds) / 60, Int(seconds) % 60)
            
            // Extract FPS
            let tracks = try await asset.loadTracks(withMediaType: .video)
            let fpsString: String
            if let videoTrack = tracks.first {
                let fps = try await videoTrack.load(.nominalFrameRate)
                fpsString = String(format: "%.2f fps", fps)
                await MainActor.run {
                    self.currentFPS = Double(fps)
                }
            } else {
                fpsString = "N/A"
            }
            
            // 1. Try to load embedded artwork
            var loadedImage: NSImage?
            let metadata = try await asset.load(.commonMetadata)
            let artworks = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtwork)
            
            if let artworkItem = artworks.first, let data = try? await artworkItem.load(.value) as? Data {
                loadedImage = NSImage(data: data)
            }
            
            // 2. Fallback to generating first frame
            if loadedImage == nil {
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                let cgImage = try generator.copyCGImage(at: .zero, actualTime: nil)
                loadedImage = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            }
            
            // Update UI
            if let finalImage = loadedImage {
                await MainActor.run {
                    self.previewImage = finalImage
                    self.videoDuration = durationString
                    self.videoFPS = fpsString
                    self.hasVideoLoaded = true
                    self.errorMessage = nil
                    

                }
            }
            
        } catch {
            await MainActor.run {
                self.errorMessage = "Failed to load video: \(error.localizedDescription)"
                self.hasVideoLoaded = false
            }
        }
    }

    // Helper for Shot Levels
    private func shotLevel(_ type: String?) -> CGFloat {
        switch type {
        case "特写": return 0.2
        case "近景": return 0.4
        case "中景": return 0.6
        case "远景": return 0.8
        case "全景": return 1.0
        default: return 0.0
        }
    }
    
    // Helper for Shot Colors
    private func shotColor(_ type: String?) -> Color {
        switch type {
        case "特写": return Color(hex: "#00796B")
        case "近景": return Color(hex: "#FF9800")
        case "中景": return Color(hex: "#03A9F4")
        case "远景": return Color(hex: "#CDDC39")
        case "全景": return Color(hex: "#757575")
        default: return Color.gray
        }
    }
    // MARK: - Export Config Logic
    private func saveConfig() {
        guard let url = videoURL else { return }
        
        // 1. Generate XML Content
        let xmlContent = generateXML()
        
        // 2. Configure Save Panel
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.xml]
        savePanel.canCreateDirectories = true
        savePanel.isExtensionHidden = false
        savePanel.title = "Export Video Configuration"
        savePanel.message = "Choose a location to save the configuration file."
        savePanel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent + ".xml"
        
        // 3. Show Panel
        savePanel.begin { response in
            if response == .OK, let targetURL = savePanel.url {
                do {
                    try xmlContent.write(to: targetURL, atomically: true, encoding: .utf8)
                    print("Config saved to: \(targetURL.path)")
                } catch {
                    print("Failed to save config: \(error)")
                    // Ideally, show an alert to the user here
                    Task { @MainActor in
                        self.errorMessage = "Failed to save config: \(error.localizedDescription)"
                    }
                }
            }
        }
    }
    
    private func generateXML() -> String {
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<VideoConfig>\n"
        
        // Video Metadata
        xml += "    <Duration>\(videoDuration)</Duration>\n"
        xml += "    <FPS>\(videoFPS)</FPS>\n"
        
        // Clips
        xml += "    <Clips>\n"
        for (index, clip) in resolveClips.enumerated() {
            xml += "        <Clip id=\"\(index + 1)\">\n" // Added ID attribute for reference
            xml += "            <Name>\(clip.name)</Name>\n"
            xml += "            <StartFrame>\(clip.startFrame)</StartFrame>\n"
            xml += "            <Duration>\(clip.duration)</Duration>\n"
            xml += "            <ShotType>\(clip.shotType ?? "Unknown")</ShotType>\n"
            xml += "            <ImagePath>\(clip.imagePath)</ImagePath>\n"
            xml += "        </Clip>\n"
        }
        xml += "    </Clips>\n"
        
        xml += "</VideoConfig>"
        return xml
    }
    
    // MARK: - Load Config Logic
    private func loadConfig() {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.xml]
        openPanel.canChooseDirectories = false
        openPanel.allowsMultipleSelection = false
        openPanel.title = "Load Video Configuration"
        openPanel.message = "Choose a configuration file to load."
        
        openPanel.begin { response in
            if response == .OK, let url = openPanel.url {
                let parser = XMLParserHelper()
                parser.parse(url: url) { result in
                    guard let config = result else {
                        Task { @MainActor in
                             self.showAlert(message: "Failed to parse configuration file.")
                        }
                        return
                    }
                    
                    Task { @MainActor in
                        // Strict validation
                        if config.duration == self.videoDuration && config.fps == self.videoFPS {
                            // Success: Load Data
                            self.resolveClips = config.clips
                            self.scenes = [] // Clear manual verification scenes
                            self.showResolveLabeling = false // Ensure we are on dashboard
                            self.isLabeling = false
                            
                            // Force refresh player if needed, though state change should trigger UI
                            print("Config Loaded Successfully with \(config.clips.count) clips.")
                        } else {
                            // Failure: Mismatch
                            print("Config Mismatch: Video(\(self.videoDuration) / \(self.videoFPS)) vs Config(\(config.duration) / \(config.fps))")
                            self.showAlert(message: "配置文件有误！")
                        }
                    }
                }
            }
        }
    }
    
    private func showAlert(message: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
// Extension for Hex Colors
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}

// MARK: - Data Models

struct ResolveClip: Identifiable, Codable, Equatable {
    var id: String { name + String(startFrame) } // Composite ID
    let name: String
    let duration: Int
    let startFrame: Int
    let imagePath: String
    var shotType: String? // "Wide", "Medium", etc.
    
    enum CodingKeys: String, CodingKey {
        case name, duration, startFrame, imagePath, shotType
    }
}

// MARK: - Subviews

struct ShotLabelingView: View {
    @Binding var clips: [ResolveClip]
    @Binding var isPresented: Bool
    @State private var currentIndex = 0
    
    var currentClip: ResolveClip {
        clips[currentIndex]
    }
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Resolve Shot Labeling (\(currentIndex + 1)/\(clips.count))")
                .font(.headline)
            
            // Image Display
            if let nsImage = NSImage(contentsOfFile: currentClip.imagePath) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity) // Ensure it takes full width
                    // Border removed to be cleaner edge-to-edge? Or keep it?
                    // User said "container fills app width".
                    .background(Color.black)
                    .padding(.horizontal)
            } else {
                ZStack {
                    Rectangle()
                        .fill(Color.gray.opacity(0.1))
                        .aspectRatio(16/9, contentMode: .fit)
                    Text("Image not found: \(currentClip.imagePath)")
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
            
            VStack(spacing: 20) { // Container for controls with padding
                Text("Clip: \(currentClip.name)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                // Label Buttons
                HStack(spacing: 15) {
                    ForEach(["远景", "全景", "中景", "近景", "特写"], id: \.self) { label in
                        Button(action: {
                            clips[currentIndex].shotType = label
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                if currentIndex < clips.count - 1 {
                                    currentIndex += 1
                                }
                            }
                        }) {
                            Text(label)
                                .font(.body)
                                .padding(.horizontal, 15)
                                .padding(.vertical, 8)
                                .background(currentClip.shotType == label ? Color.green : Color.gray.opacity(0.2))
                                .foregroundColor(currentClip.shotType == label ? .white : .primary)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                
                // Navigation
                HStack(spacing: 30) {
                    Button(action: {
                        if currentIndex > 0 {
                            currentIndex -= 1
                        }
                    }) {
                        Text("上一个")
                            .font(.body)
                            .foregroundColor(.white)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 8)
                            .background(Color.gray)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(currentIndex == 0)
                    
                    Button(action: {
                        // Encode clips to JSON with tags and print
                         let encoder = JSONEncoder()
                         encoder.outputFormatting = .prettyPrinted
                         if let data = try? encoder.encode(clips),
                            let jsonString = String(data: data, encoding: .utf8) {
                             print("Labeled Clips JSON:\n\(jsonString)")
                         } else {
                             print("Failed to encode labeled clips.")
                         }
                        isPresented = false
                    }) {
                        Text("完成")
                            .font(.body)
                            .foregroundColor(.white)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 8)
                            .background(clips.allSatisfy { $0.shotType != nil } ? Color.blue : Color.gray)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(!clips.allSatisfy { $0.shotType != nil })

                    Button(action: {
                        if currentIndex < clips.count - 1 {
                            currentIndex += 1
                        }
                    }) {
                        Text("下一个")
                            .font(.body)
                            .foregroundColor(.white)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 8)
                            .background(currentClip.shotType != nil ? Color.gray : Color.gray.opacity(0.5))
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(currentIndex >= clips.count - 1 || currentClip.shotType == nil)
                }
            }
            .padding(.horizontal)
            .padding(.bottom)
        }
        .background(Color.black.opacity(0.05))
        // .cornerRadius(10) // Remove corner radius for full width feel? Or keep it but allow image flush?
        // If we want full width of APP, we should probably remove corner radius or apply it carefully.
        // Let's keep corner radius but ensure VStack has no padding so image hits edges (if clipped)
        // But if we want "App Width", that usually implies Window Width.
    }
}

struct ShotDistributionChartView: View {
    let clips: [ResolveClip]
    let previewImage: NSImage
    let currentFPS: Double
    @Binding var currentPlaybackTime: Double
    let player: AVPlayer?
    
    var body: some View {
        VStack(spacing: 0) {
            chartSection
            statisticsSection
        }
    }
    
    private var chartSection: some View {
        GeometryReader { geo in
            let totalDuration = clips.reduce(0) { $0 + $1.duration }
            let widthPerFrame = geo.size.width / CGFloat(totalDuration > 0 ? totalDuration : 1)
            
            ZStack(alignment: .bottomLeading) {
                Color.black.opacity(0.1) // Background
                
                // Bars
                barsView(geo: geo, widthPerFrame: widthPerFrame)
                
                // Polyline
                polylineView(geo: geo, widthPerFrame: widthPerFrame)
                
                // Indicator
                indicatorView(geo: geo, widthPerFrame: widthPerFrame)
                
                // Gestures
                gestureOverlay(geo: geo, totalDuration: Double(totalDuration))
            }
        }
        .aspectRatio(previewImage.size.width / (previewImage.size.height / 2), contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.vertical, 8)
    }
    
    private func barsView(geo: GeometryProxy, widthPerFrame: CGFloat) -> some View {
        ForEach(clips) { clip in
            let barHeightFactor = self.shotLevel(clip.shotType)
            let barHeight = geo.size.height * barHeightFactor
            let barWidth = CGFloat(clip.duration) * widthPerFrame
            let xOffset = CGFloat(clip.startFrame) * widthPerFrame
            let finalWidth = max(0, barWidth - 1)
            
            Rectangle()
                .fill(self.shotColor(clip.shotType))
                .frame(width: finalWidth, height: barHeight)
                .position(x: xOffset + barWidth / 2, y: geo.size.height - barHeight / 2)
        }
    }
    
    private func polylineView(geo: GeometryProxy, widthPerFrame: CGFloat) -> some View {
        Path { path in
            guard !clips.isEmpty else { return }
            let sortedClips = clips.sorted { $0.startFrame < $1.startFrame }
            var firstPoint = true
            
            for clip in sortedClips {
                let barHeightFactor = self.shotLevel(clip.shotType)
                let barHeight = geo.size.height * barHeightFactor
                let barWidth = CGFloat(clip.duration) * widthPerFrame
                let xOffset = CGFloat(clip.startFrame) * widthPerFrame
                let px = xOffset + barWidth / 2
                let py = geo.size.height - barHeight
                
                if firstPoint {
                    path.move(to: CGPoint(x: px, y: py))
                    firstPoint = false
                } else {
                    path.addLine(to: CGPoint(x: px, y: py))
                }
            }
        }
        .stroke(Color(hex: "#212121"), lineWidth: 1.5)
    }
    
    private func indicatorView(geo: GeometryProxy, widthPerFrame: CGFloat) -> some View {
        Group {
            if currentFPS > 0 {
                let currentFrame = currentPlaybackTime * currentFPS
                let indicatorX = CGFloat(currentFrame) * widthPerFrame
                
                ZStack {
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 2, height: geo.size.height)
                    
                    Circle()
                        .fill(Color.red)
                        .frame(width: 8, height: 8)
                        .offset(y: -geo.size.height / 2)
                }
                .position(x: indicatorX, y: geo.size.height / 2)
            }
        }
    }
    
    private func gestureOverlay(geo: GeometryProxy, totalDuration: Double) -> some View {
        Color.white.opacity(0.001)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratio = value.location.x / geo.size.width
                        let clampedRatio = max(0, min(1, ratio))
                        let targetFrame = totalDuration * clampedRatio
                        
                        if currentFPS > 0 {
                            let targetSeconds = targetFrame / currentFPS
                            player?.seek(to: CMTime(seconds: targetSeconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
                            self.currentPlaybackTime = targetSeconds
                        }
                    }
            )
    }
    
    private struct ShotStatItem: Identifiable {
        let id: String
        let durationPercentage: String
        let countPercentage: String
    }
    
    private var statsData: [ShotStatItem] {
        let totalFrames = clips.reduce(0.0) { $0 + Double($1.duration) }
        let totalCount = Double(clips.count)
        guard totalFrames > 0, totalCount > 0 else { return [] }
        
        return ["特写", "近景", "中景", "远景", "全景"].compactMap { type in
            let typeClips = clips.filter { $0.shotType == type }
            let typeDuration = typeClips.reduce(0.0) { $0 + Double($1.duration) }
            let typeCount = Double(typeClips.count)
            
            if typeDuration > 0 {
                let durPercent = (typeDuration / totalFrames) * 100
                let countPercent = (typeCount / totalCount) * 100
                return ShotStatItem(
                    id: type,
                    durationPercentage: String(format: "%.1f%%", durPercent),
                    countPercentage: String(format: "%.1f%%", countPercent)
                )
            }
            return nil
        }
    }

    private var statisticsSection: some View {
        Group {
            if !statsData.isEmpty {
                VStack(spacing: 8) {
                    HStack {
                         Text("占比统计 (时长 / 数量)")
                             .font(.caption2)
                             .foregroundColor(.secondary)
                         Spacer()
                    }
                    .padding(.horizontal, 4)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(statsData) { item in
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(shotColor(item.id))
                                        .frame(width: 8, height: 8)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(item.id)
                                            .font(.caption)
                                            .fontWeight(.bold)
                                            .foregroundColor(.primary)
                                        Text("\(item.durationPercentage) / \(item.countPercentage)")
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.bottom, 8)
                        .padding(.horizontal, 4)
                    }
                }
            }
        }
    }
    
    // Helpers copied from ContentView
    private func shotLevel(_ type: String?) -> CGFloat {
        switch type {
        case "特写": return 0.2
        case "近景": return 0.4
        case "中景": return 0.6
        case "远景": return 0.8
        case "全景": return 1.0
        default: return 0.0 // Hide if unknown
        }
    }
    
    private func shotColor(_ type: String?) -> Color {
        switch type {
        case "特写": return Color(hex: "#00796B") // Teal
        case "近景": return Color(hex: "#FF9800") // Orange
        case "中景": return Color(hex: "#03A9F4") // Light Blue
        case "远景": return Color(hex: "#CDDC39") // Lime
        case "全景": return Color(hex: "#757575") // Grey
        default: return Color.gray
        }
    }
}

// MARK: - Native Player Wrapper
struct NativeVideoPlayer: NSViewRepresentable {
    let player: AVPlayer?

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .inline
        view.player = player
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player != player {
            nsView.player = player
        }
    }
}

// MARK: - XML Parser Helper

struct ParsedVideoConfig {
    var duration: String = ""
    var fps: String = ""
    var clips: [ResolveClip] = []
}

class XMLParserHelper: NSObject, XMLParserDelegate {
    private var currentElement = ""
    private var currentConfig = ParsedVideoConfig()
    private var currentClipDict: [String: String] = [:]
    private var isInClip = false
    
    // Parsing completion handler
    private var completion: ((ParsedVideoConfig?) -> Void)?
    
    func parse(url: URL, completion: @escaping (ParsedVideoConfig?) -> Void) {
        self.completion = completion
        guard let parser = XMLParser(contentsOf: url) else {
            completion(nil)
            return
        }
        parser.delegate = self
        if !parser.parse() {
            completion(nil)
        }
    }
    
    // MARK: - XMLParserDelegate
    
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName
        if elementName == "Clip" {
            isInClip = true
            currentClipDict = [:]
        }
    }
    
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let content = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if !content.isEmpty {
            if isInClip {
                currentClipDict[currentElement] = content
            } else {
                if currentElement == "Duration" {
                    currentConfig.duration = content
                } else if currentElement == "FPS" {
                    currentConfig.fps = content
                }
            }
        }
    }
    
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "Clip" {
            isInClip = false
            if let name = currentClipDict["Name"],
               let startFrameStr = currentClipDict["StartFrame"],
               let startFrame = Int(startFrameStr),
               let durationStr = currentClipDict["Duration"],
               let duration = Int(durationStr),
               let imagePath = currentClipDict["ImagePath"] {
                
                var clip = ResolveClip(
                    name: name,
                    duration: duration,
                    startFrame: startFrame,
                    imagePath: imagePath,
                    shotType: nil
                )
                
                if let shotType = currentClipDict["ShotType"], shotType != "Unknown" {
                    clip.shotType = shotType
                }
                
                currentConfig.clips.append(clip)
            }
        } else if elementName == "VideoConfig" {
            completion?(currentConfig)
        }
    }
    
    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        completion?(nil)
    }
}
