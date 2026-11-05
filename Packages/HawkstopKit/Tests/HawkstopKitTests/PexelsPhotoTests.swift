import Foundation
import Testing
@testable import HawkstopKit

@Test func pexelsCreditsSurviveDraftAndEventPersistence() throws {
    let data = Data(#"{"photos":[{"id":42,"imageURL":"https://images.pexels.com/photos/42/photo.jpeg","thumbnailURL":"https://images.pexels.com/photos/42/photo.jpeg?w=350","photoURL":"https://www.pexels.com/photo/campus-42/","photographer":"Campus Photographer","photographerURL":"https://www.pexels.com/@campus","alt":"Students on campus"}],"page":1,"hasMore":true}"#.utf8)
    let page = try JSONDecoder().decode(PexelsPhotoPage.self, from: data)
    var draft = EventDraft()
    draft.pexelsPhoto = try #require(page.photos.first)
    draft.posterFilename = "photo.jpg"
    let restored = try JSONDecoder().decode(EventDraft.self, from: JSONEncoder().encode(draft))
    #expect(restored.pexelsPhoto?.photographer == "Campus Photographer")
    #expect(restored.event(posterURL: nil).authoredDetails?.pexelsPhoto?.id == 42)
    #expect(page.hasMore)
}

@Test func draftsWithoutPexelsMetadataStillDecode() throws {
    let draft = EventDraft()
    let restored = try JSONDecoder().decode(EventDraft.self, from: JSONEncoder().encode(draft))
    #expect(restored.pexelsPhoto == nil)
}
