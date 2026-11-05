import Foundation

/// The provider's credit survives draft restoration and local poster export.
public struct PexelsPhoto: Codable, Hashable, Sendable, Identifiable {
    public let id: Int
    public let imageURL: URL
    public let thumbnailURL: URL
    public let photoURL: URL
    public let photographer: String
    public let photographerURL: URL
    public let alt: String
}

public struct PexelsPhotoPage: Decodable, Sendable {
    public let photos: [PexelsPhoto]
    public let page: Int
    public let hasMore: Bool
}
