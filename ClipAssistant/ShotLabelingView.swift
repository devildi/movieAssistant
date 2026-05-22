import SwiftUI

// MARK: - ShotLabelingView
// Single authoritative definition. Do NOT redefine in ContentView.swift or elsewhere.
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
                    .frame(maxWidth: .infinity)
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

            VStack(spacing: 20) {
                Text("Clip: \(currentClip.name)")
                    .font(.caption)
                    .foregroundColor(.secondary)

                // Label Buttons — auto-advance to next clip after selection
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

                    // Finish — only enabled when every clip has been labeled
                    Button(action: {
                        let encoder = JSONEncoder()
                        encoder.outputFormatting = .prettyPrinted
                        if let data = try? encoder.encode(clips),
                           let jsonString = String(data: data, encoding: .utf8) {
                            print("Labeled Clips JSON:\n\(jsonString)")
                        } else {
                            print("Failed to encode labeled clips.")
                        }
                        ShotClassifier.shared.addSamples(from: clips)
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

                    // Next — disabled until current clip has a label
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
    }
}
