import Foundation

struct ResolveClip: Identifiable, Decodable, Equatable {
    var id: String { name + String(startFrame) } // Composite ID
    let name: String
    let duration: Int
    let startFrame: Int
    let imagePath: String
    var shotType: String? // "Wide", "Medium", etc.
    
    enum CodingKeys: String, CodingKey {
        case name, duration, startFrame, imagePath
    }
}
