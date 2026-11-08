import SwiftUI

struct BucketPhoto: Sendable {
    let assetName: String
    let caption: String
    let credit: String
    let sourceURL: URL
}

extension BucketItem {
    var photo: BucketPhoto { photo(for: campus == .brantford ? .brantford : .waterloo) }

    func photo(for viewingCampus: BucketCampus) -> BucketPhoto {
        let context: [String: String] = [
            "campus": "brantford_campus", "friends": "brantford_friends",
            "orientation": "orientation_volunteers", "study": "rac_study"
        ]
        let key = campus == .all && viewingCampus == .brantford ? context[photoKey] ?? photoKey : photoKey
        return BucketPhotography.photos[key] ?? BucketPhotography.photos[viewingCampus == .brantford ? "brantford_campus" : "campus"]!
    }
}

enum BucketPhotography {
    static let photos: [String: BucketPhoto] = [
        "orientation": BucketPhoto(assetName: "bucket_orientation", caption: "Students at Orientation in University Stadium", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/support-and-wellness/orientation/undergraduate.html")!),
        "floor_hawk": BucketPhoto(assetName: "bucket_floor_hawk", caption: "The floor hawk in the Fred Nichols Campus Centre", credit: "Heather Davidson / The Cord", sourceURL: URL(string: "https://thecord.ca/dont-walk-on-the-hawk/")!),
        "spin_dip": BucketPhoto(assetName: "bucket_spin_dip", caption: "Wilf’s spinach dip with pita and nacho chips", credit: "Waterloo Foods / Wilf’s menu", sourceURL: URL(string: "https://waterloofoods.weebly.com/")!),
        "football": BucketPhoto(assetName: "bucket_football", caption: "Laurier football at Homecoming, 2025", credit: "Adrian Michalski / Laurier Athletics", sourceURL: URL(string: "https://laurierathletics.com/news/2025/9/27/football-records-fall-as-1-golden-hawks-stay-perfect-on-homecoming.aspx")!),
        "friends": BucketPhoto(assetName: "bucket_friends", caption: "Students taking a selfie on the Waterloo campus", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54309165850/")!),
        "midas": BucketPhoto(assetName: "bucket_midas", caption: "Midas with LOCUS students at Brantford Orientation", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/support-and-wellness/orientation/undergraduate.html")!),
        "campus": BucketPhoto(assetName: "bucket_campus", caption: "Laurier’s sign at University Avenue and King Street", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54307865977/")!),
        "library": BucketPhoto(assetName: "bucket_library", caption: "The Waterloo campus library in autumn", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54309171015/")!),
        "athletic_complex": BucketPhoto(assetName: "bucket_athletic_complex", caption: "Students outside Laurier’s Waterloo Athletic Complex", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/support-and-wellness/student-affairs/athletics-and-recreation.html")!),
        "rac_study": BucketPhoto(assetName: "bucket_rac_study", caption: "A student studying outside the Research and Academic Centre, Brantford", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54308737396/")!),
        "quad": BucketPhoto(assetName: "bucket_quad", caption: "Students in the Waterloo campus Quad", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54308737351/")!),
        "music": BucketPhoto(assetName: "bucket_music", caption: "Music students performing in the Savvas Chamberlain Music Building", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54309165615/")!),
        "orientation_games": BucketPhoto(assetName: "bucket_orientation_games", caption: "Students playing a jousting game at Waterloo Orientation", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/support-and-wellness/orientation/undergraduate.html")!),
        "one_market": BucketPhoto(assetName: "bucket_one_market", caption: "One Market on the Laurier Brantford campus", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54325009717/")!),
        "study": BucketPhoto(assetName: "bucket_study", caption: "Students studying in the Waterloo science atrium", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54307859292/")!),
        "brantford_winter": BucketPhoto(assetName: "bucket_brantford_winter", caption: "Carnegie Building on the Brantford campus in winter", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54993405837/")!),
        "brantford_campus": BucketPhoto(assetName: "bucket_brantford_campus", caption: "The Research and Academic Centre on the Brantford campus", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54309003188/")!),
        "basketball": BucketPhoto(assetName: "bucket_basketball", caption: "Laurier versus the Waterloo Warriors, October 2025", credit: "Laurier Athletics", sourceURL: URL(string: "https://laurierathletics.com/news/2025/10/31/mens-basketball-golden-hawks-route-warriors-in-tense-battle-of-waterloo.aspx")!),
        "alumni_field": BucketPhoto(assetName: "bucket_alumni_field", caption: "An aerial view of Ansley Alumni Field on the Waterloo campus", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54307869312/")!),
        "ymca": BucketPhoto(assetName: "bucket_ymca", caption: "Students outside the Laurier Brantford YMCA", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/support-and-wellness/student-affairs/athletics-and-recreation.html")!),
        "garden": BucketPhoto(assetName: "bucket_garden", caption: "Laurier’s Northdale Community Garden", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54308756478/")!),
        "orientation_volunteers": BucketPhoto(assetName: "bucket_orientation_volunteers", caption: "Student volunteers at Brantford Orientation", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/support-and-wellness/orientation/undergraduate.html")!),
        "mentorship": BucketPhoto(assetName: "bucket_mentorship", caption: "A Laurier co-op student receiving workplace mentorship", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54309154930/")!),
        "presentation": BucketPhoto(assetName: "bucket_presentation", caption: "Laurier business students presenting in Lazaridis Hall", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54307851727/")!),
        "indigenous_centre": BucketPhoto(assetName: "bucket_indigenous_centre", caption: "The Indigenous Student Centre on the Waterloo campus", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54307866722/")!),
        "graduation": BucketPhoto(assetName: "bucket_graduation", caption: "Laurier convocation", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://www.wlu.ca/news/news-releases/2025/may/laurier-to-graduate-more-than-3%2C800-students-at-spring-convocation.html")!),
        "brantford_friends": BucketPhoto(assetName: "bucket_brantford_friends", caption: "Students at the Research and Academic Centre on the Brantford campus in winter", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54309163970/")!),
        "wilfs": BucketPhoto(assetName: "bucket_wilfs", caption: "Wilf’s Restaurant and Bar", credit: "Laurier Students’ Union", sourceURL: URL(string: "https://www.yourstudentsunion.ca/wilfs")!),
        "lazaridis": BucketPhoto(assetName: "bucket_lazaridis", caption: "The atrium in Laurier’s Lazaridis Hall", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54308990843/")!),
        "carnegie": BucketPhoto(assetName: "bucket_carnegie", caption: "Carnegie Building on the Brantford campus in summer", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/54307879207/")!),
        "level_one": BucketPhoto(assetName: "bucket_level_one", caption: "Pool tables in the Level One Lounge at One Market", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/campus-services/classrooms-and-spaces/level-one-lounge.html")!),
        "level_games": BucketPhoto(assetName: "bucket_level_games", caption: "Games systems in the Level One Lounge at One Market", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/campus-services/classrooms-and-spaces/level-one-lounge.html")!),
        "ymca_fitness": BucketPhoto(assetName: "bucket_ymca_fitness", caption: "The fitness room at the Laurier Brantford YMCA", credit: "Laurier Brantford Athletics", sourceURL: URL(string: "https://brantford.laurierathletics.com/sports/2021/6/24/facility-information.aspx")!),
        "ymca_gym": BucketPhoto(assetName: "bucket_ymca_gym", caption: "The single gymnasium at the Laurier Brantford YMCA", credit: "Laurier Brantford Athletics", sourceURL: URL(string: "https://brantford.laurierathletics.com/sports/2021/6/24/facility-information.aspx")!),
        "brantford_pool": BucketPhoto(assetName: "bucket_brantford_pool", caption: "The swimming pool at the Laurier Brantford YMCA", credit: "Laurier Brantford Athletics", sourceURL: URL(string: "https://brantford.laurierathletics.com/sports/2021/6/24/facility-information.aspx")!),
        "belmont": BucketPhoto(assetName: "bucket_belmont", caption: "Students studying at The Belmont on the Brantford campus", credit: "Laurier Photos", sourceURL: URL(string: "https://www.flickr.com/photos/laurierphotos/55224397433/")!),
        "golden_grounds": BucketPhoto(assetName: "bucket_golden_grounds", caption: "Golden Grounds Coffee House on the Brantford campus", credit: "Laurier Students’ Union", sourceURL: URL(string: "https://www.yourstudentsunion.ca/golden-grounds")!),
        "fresh_food": BucketPhoto(assetName: "bucket_fresh_food", caption: "Fresh Food Company on Laurier’s Waterloo campus", credit: "Laurier Food Services / Aramark", sourceURL: URL(string: "https://wlu.mydininghub.ca/en/location/fresh-food-company")!),
        "purple_gold": BucketPhoto(assetName: "bucket_purple_gold", caption: "Midas with guests at Laurier Brantford’s 2026 Purple and Gold Party", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://www.wlu.ca/news/spotlights/2026/feb/more-than-1400-guests-celebrate-laurier-brantfords-second-annual-purple-and-gold-party.html")!),
        "glenhyrst": BucketPhoto(assetName: "bucket_glenhyrst", caption: "The entrance to Glenhyrst Art Gallery of Brant", credit: "Glenhyrst Art Gallery", sourceURL: URL(string: "https://glenhyrst.ca/who-we-are")!),
        "woodland": BucketPhoto(assetName: "bucket_woodland", caption: "Dance programming featured by Woodland Cultural Centre", credit: "Woodland Cultural Centre", sourceURL: URL(string: "https://woodlandculturalcentre.ca/")!),
        "hockey": BucketPhoto(assetName: "bucket_hockey", caption: "Laurier men’s hockey 2026–27 season artwork", credit: "Laurier Athletics", sourceURL: URL(string: "https://laurierathletics.com/news/2026/6/30/mens-ice-hockey-laurier-mens-hockey-unveils-2026-27-schedule.aspx")!),
        "market": BucketPhoto(assetName: "bucket_market", caption: "Visitors at St. Jacobs Farmers’ Market", credit: "St. Jacobs Farmers’ Market", sourceURL: URL(string: "https://www.stjacobsmarket.com/farmersmarket")!),
        "uptown": BucketPhoto(assetName: "bucket_uptown", caption: "An evening on King Street in Uptown Waterloo", credit: "Uptown Waterloo BIA", sourceURL: URL(string: "https://uptownwaterloobia.com/")!),
        "waterloo_park": BucketPhoto(assetName: "bucket_waterloo_park", caption: "The Silver Lake boardwalk in Waterloo Park", credit: "Emily Wassmansdorf / Unsplash", sourceURL: URL(string: "https://unsplash.com/photos/wooden-boardwalk-curves-alongside-a-calm-river-with-buildings-K6rvdM6TdYU")!),
        "harmony_square": BucketPhoto(assetName: "bucket_harmony_square", caption: "Lacing up skates at Harmony Square in Brantford", credit: "Wilfrid Laurier University", sourceURL: URL(string: "https://students.wlu.ca/news/2024/dec/skate-library-provides-brantford-campus-students-with-free-access-to-ice-skates.html")!),
        "grand_river": BucketPhoto(assetName: "bucket_grand_river", caption: "Paddling on Brantford’s Grand River", credit: "Discover Brantford", sourceURL: URL(string: "https://www.discoverbrantford.ca/sports-and-recreation/paddling-and-fishing/")!),
        "princess": BucketPhoto(assetName: "bucket_princess", caption: "The Princess Cinema in Waterloo", credit: "Emily Waitson / The Cord", sourceURL: URL(string: "https://thecord.ca/36-years-of-the-rocky-horror-picture-show-at-princess-cinemas/")!),
    ]
}
