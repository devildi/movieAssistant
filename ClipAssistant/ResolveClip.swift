import Foundation

// MARK: - Data Model
// Single authoritative definition. Do NOT redefine in ContentView.swift or elsewhere.
struct ResolveClip: Identifiable, Codable, Equatable {
    var id: String { name + String(startFrame) } // Composite ID
    let name: String
    let duration: Int
    let startFrame: Int
    let imagePath: String
    var shotType: String? // e.g. "远景", "全景", "中景", "近景", "特写"

    enum CodingKeys: String, CodingKey {
        case name, duration, startFrame, imagePath, shotType
    }
}
