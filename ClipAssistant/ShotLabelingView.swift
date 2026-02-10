import SwiftUI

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
                    .border(Color.gray, width: 1)
                    // Image fills width, height auto-calcs via window resize logic in parent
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
            
            Text("Clip: \(currentClip.name)")
                .font(.caption)
                .foregroundColor(.secondary)
            
            // Label Buttons
            HStack(spacing: 15) {
                ForEach(["远景", "全景", "中景", "近景", "特写"], id: \.self) { label in
                    Button(action: {
                        clips[currentIndex].shotType = label
                        if currentIndex < clips.count - 1 {
                            currentIndex += 1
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
                    // Start from beginning or just close? 
                    // Usually "Finish" implies saving or done.
                    isPresented = false
                }) {
                    Text("完成")
                        .font(.body)
                        .foregroundColor(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 8)
                        .background(Color.blue)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)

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
                        .background(Color.gray)
                        .cornerRadius(8)
                }
                .buttonStyle(.plain)
                .disabled(currentIndex >= clips.count - 1)
            }
        }
        .padding()
        .background(Color.black.opacity(0.05))
        .cornerRadius(10)
    }
}
