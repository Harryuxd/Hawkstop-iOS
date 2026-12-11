import Foundation

/// A degree, diploma or certificate program listed on `wlu.ca/programs/index.html`.
public struct StudentProgram: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let title: String
    public let degrees: [String]
    public let campuses: [String]
    public let faculties: [String]
    public let isUndergraduate: Bool
    public let isGraduate: Bool

    public init(id: String, title: String, degrees: [String], campuses: [String], faculties: [String], isUndergraduate: Bool = true, isGraduate: Bool = false) {
        self.id = id
        self.title = title
        self.degrees = degrees
        self.campuses = campuses
        self.faculties = faculties
        self.isUndergraduate = isUndergraduate
        self.isGraduate = isGraduate
    }

    public var detail: String {
        let deg = degrees.prefix(3).joined(separator: ", ")
        let loc = campuses.joined(separator: ", ")
        if deg.isEmpty { return loc }
        if loc.isEmpty { return deg }
        return "\(deg) · \(loc)"
    }

    public var faIcon: FontAwesomeIcon {
        let text = title.lowercased()
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }
        if has("computer", "computing", "data") { return .laptopCode }
        if has("business", "accounting", "finance", "economics", "management") { return .briefcase }
        if has("music", "artist") { return .music }
        if has("health", "kinesiology", "paramedicine") { return .heartPulse }
        if has("biology", "biochemistry", "chemistry", "science") { return .flask }
        if has("law", "criminology", "policing", "public safety", "justice") { return .scaleBalanced }
        if has("education") { return .book }
        if has("design") { return .palette }
        if has("film") { return .film }
        if has("geography", "environmental") { return .seedling }
        return .graduationCap
    }

    /// Positive score when an organizer is a strong match for this program (higher = more specific to the program).
    public func organizerScore(for organizerName: String) -> Int {
        let text = StudentProfileText.normalized([organizerName])
        var best = 0
        for (index, phrase) in primaryOrganizerKeywords.enumerated() where text.contains(" \(phrase) ") {
            best = max(best, 100 - index)
        }
        for (index, phrase) in facultyOrganizerKeywords.enumerated() where text.contains(" \(phrase) ") {
            best = max(best, 50 - index)
        }
        return best
    }

    public func matches(organizerName: String) -> Bool {
        organizerScore(for: organizerName) > 0
    }

    /// Best clubs, associations and faculty groups for this program, deduplicated by name and preferring live Rubric IDs.
    public func suggestedOrganizers(in directory: [OrganizerProfile], limit: Int = 8) -> [OrganizerProfile] {
        let scored = directory.compactMap { profile -> (profile: OrganizerProfile, score: Int)? in
            let score = organizerScore(for: profile.organizer.name)
            return score > 0 ? (profile, score) : nil
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            let lhsRubric = lhs.profile.id.hasPrefix("rubric-club-")
            let rhsRubric = rhs.profile.id.hasPrefix("rubric-club-")
            if lhsRubric != rhsRubric { return lhsRubric }
            return lhs.profile.organizer.name.localizedStandardCompare(rhs.profile.organizer.name) == .orderedAscending
        }
        var seenNames = Set<String>()
        var result: [OrganizerProfile] = []
        for item in scored {
            let key = Self.canonicalOrganizerName(item.profile.organizer.name)
            if seenNames.insert(key).inserted {
                result.append(item.profile)
                if result.count >= limit { break }
            }
        }
        return result
    }

    /// Whether an event is related to this program by its title, description or host organization.
    public func matches(_ event: CampusEvent) -> Bool {
        matches(normalizedText: StudentProfileText.normalized(event))
    }

    func matches(normalizedText text: String) -> Bool {
        eventKeywords.contains { text.contains(" \($0) ") }
    }

    public var primaryOrganizerKeywords: [String] {
        let lower = title.lowercased()
        var out: [String] = []
        for rule in Self.subjectRules where lower.range(of: rule.pattern, options: .regularExpression) != nil {
            for kw in rule.organizers where !out.contains(kw) { out.append(kw) }
        }
        return out
    }

    public var facultyOrganizerKeywords: [String] {
        var out: [String] = []
        for faculty in faculties {
            for kw in Self.facultyOrganizers[faculty] ?? [] where !out.contains(kw) { out.append(kw) }
        }
        return out
    }

    public var eventKeywords: [String] {
        let lower = title.lowercased()
        var out: [String] = []
        for rule in Self.subjectRules where lower.range(of: rule.pattern, options: .regularExpression) != nil {
            for kw in rule.events where !out.contains(kw) { out.append(kw) }
        }
        return out
    }

    public static func find(_ id: String) -> StudentProgram? {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return byID[trimmed]
    }

    /// Filters programs for the onboarding picker. A search query searches across every program at Laurier.
    public static func filter(campus: String? = nil, isGraduate: Bool? = nil, query: String = "") -> [StudentProgram] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let normQuery = StudentProfileText.normalized([trimmed]).trimmingCharacters(in: .whitespaces)
            let tokens = normQuery.split(separator: " ").map(String.init)
            let expanded = Self.queryAliases[normQuery] ?? []
            return all.compactMap { program -> (StudentProgram, Int)? in
                let titleNorm = StudentProfileText.normalized([program.title]).trimmingCharacters(in: .whitespaces)
                let degNorm = StudentProfileText.normalized(program.degrees).trimmingCharacters(in: .whitespaces)
                let blob = " \(titleNorm) \(degNorm) " + StudentProfileText.normalized(program.faculties + program.campuses)
                var score = 0
                if titleNorm == normQuery { score = 110 }
                else if let idx = expanded.firstIndex(of: program.id) { score = 105 - idx }
                else if degNorm.split(separator: " ").contains(Substring(normQuery)) { score = 100 }
                else if titleNorm.hasPrefix(normQuery) { score = 90 }
                else if (" " + titleNorm + " ").contains(" " + normQuery + " ") { score = 80 }
                else if tokens.allSatisfy({ blob.contains(" " + $0) }) { score = 60 }
                guard score > 0 else { return nil }
                if let campus, program.includes(campus: campus) { score += 5 }
                return (program, score)
            }
            .sorted {
                if $0.1 != $1.1 { return $0.1 > $1.1 }
                if $0.0.title.count != $1.0.title.count { return $0.0.title.count < $1.0.title.count }
                return $0.0.title < $1.0.title
            }
            .map(\.0)
        }
        let byCampus = all.filter { campus == nil || $0.includes(campus: campus!) }
        let byLevel = byCampus.filter { program in
            guard let isGraduate else { return true }
            return isGraduate ? program.isGraduate : program.isUndergraduate
        }
        return byLevel.count >= 5 ? byLevel : (byCampus.isEmpty ? all : byCampus)
    }

    public func includes(campus: String) -> Bool {
        switch campus.lowercased() {
        case "", "all", "laurier": true
        case "waterloo": campuses.contains("Waterloo") || campuses.contains("Kitchener")
        case "brantford": campuses.contains("Brantford")
        case "milton": campuses.contains("Milton")
        default: campuses.contains { $0.caseInsensitiveCompare(campus) == .orderedSame }
        }
    }

    private static func canonicalOrganizerName(_ name: String) -> String {
        let stripped = name.replacingOccurrences(of: #"\s*\((Waterloo|Brantford|Milton|Multi[- ]Campus)\)\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
        return StudentProfileText.normalized([stripped]).trimmingCharacters(in: .whitespaces)
    }

    private static let queryAliases: [String: [String]] = [
        "cs": ["computer-science", "applied-computing", "business-administration-computer-science", "business-administration-computer-science-university-of-waterloo", "data-science"],
        "comp sci": ["computer-science", "applied-computing", "business-administration-computer-science"],
        "bba": ["business-administration", "business-administration-computer-science", "business-administration-financial-mathematics-and-analytics", "business-administration-mathematics-university-of-waterloo"],
        "ux": ["user-experience-design"],
        "btm": ["business-technology-management"],
        "bbtm": ["business-technology-management"],
        "kin": ["kinesiology"],
        "psych": ["psychology", "psychology-and-neuroscience"],
        "crim": ["criminology", "criminology-and-policing", "criminology-master-s-degree"],
        "poli sci": ["political-science", "applied-politics", "international-public-policy"],
        "health sci": ["health-sciences", "applied-health-sciences", "health-studies"],
        "biomed": ["health-sciences", "biology", "biochemistry-and-biotechnology"],
        "fin math": ["financial-mathematics-and-analytics", "business-administration-financial-mathematics-and-analytics"],
        "comms": ["communication-studies"],
    ]

    private static let facultyOrganizers: [String: [String]] = [
        "Lazaridis School of Business and Economics": ["lazaridis students society", "lazsoc", "lazaridis school of business"],
        "Faculty of Science": ["faculty of science students association", "fossa", "faculty of science"],
        "Faculty of Arts": ["arts undergraduate society", "faculty of arts"],
        "Faculty of Music": ["faculty of music students association", "fomsa", "faculty of music"],
        "Faculty of Education": ["education student society", "wedsoc", "brantford education society", "faculty of education"],
        "Faculty of Human and Social Sciences": ["human and social sciences association", "faculty of human and social sciences"],
        "Faculty of Liberal Arts": ["faculty of liberal arts student society", "faculty of liberal arts students society", "faculty of liberal arts"],
        "Faculty of Social Work": ["bachelor of social work students association", "faculty of social work"],
        "Martin Luther University College": ["martin luther university college", "religion culture society"],
        "School of International Policy and Governance": ["global studies student association", "association of political science students"],
        "Faculty of Graduate and Postdoctoral Studies": ["faculty of graduate and postdoctoral studies", "incoming graduate student support"],
    ]

    private struct SubjectRule: Sendable {
        let pattern: String
        let organizers: [String]
        let events: [String]
    }

    private static let subjectRules: [SubjectRule] = [
        SubjectRule(pattern: "accounting",
                    organizers: ["laurier accounting association", "lazaridis students society", "laurier case team", "laurier investment and finance", "laurier consulting club"],
                    events: ["accounting", "cpa", "bu127", "bu247", "laurier accounting association"]),
        SubjectRule(pattern: "anthropology",
                    organizers: ["anthropology students association", "wlu archaeology society"],
                    events: ["anthropology", "archaeology"]),
        SubjectRule(pattern: "archaeology",
                    organizers: ["wlu archaeology society", "anthropology students association", "history students association", "medieval students society"],
                    events: ["archaeology", "heritage"]),
        SubjectRule(pattern: "ancient studies",
                    organizers: ["wlu archaeology society", "medieval students society", "history students association", "laurier philosophy club"],
                    events: ["ancient studies", "archaeology", "medieval"]),
        SubjectRule(pattern: "computing|computer science|data science|data analytics",
                    organizers: ["laurier computing society", "laurier women in computer science", "laurier analytics society", "laurier google developers", "casehacks", "laurier innovation society"],
                    events: ["computer science", "computing", "lwics", "leetcode", "hackathon", "casehacks", "google developers", "data analysis", "data science", "analytics society"]),
        SubjectRule(pattern: "business technology management",
                    organizers: ["business technology management students association", "casehacks", "laurier analytics society", "laurier consulting club", "lazaridis students society"],
                    events: ["business technology management", "bbtm", "casehacks", "lazaridis"]),
        SubjectRule(pattern: "business|management|mba",
                    organizers: ["lazaridis students society", "laurier consulting club", "laurier case team", "laurier marketing association", "laurier investment and finance", "laurier accounting association", "laurier supply chain association", "laurier sales association", "human resources laurier", "real estate laurier", "startup laurier", "ace laurier", "xlerate lazaridis", "women in leadership laurier", "business design laurier"],
                    events: ["lazaridis", "lazsoc", "bu111", "bu121", "bu127", "bu231", "bu255", "bu283", "bu288", "case team", "consulting", "marketing association", "supply chain", "wealth management", "investment and finance", "accounting association", "xlerate", "tamid"]),
        SubjectRule(pattern: "economics",
                    organizers: ["laurier economics club", "laurier business economics review", "laurier investment and finance", "laurier wealth management", "lazaridis students society"],
                    events: ["economics", "ec120", "ec140", "lazaridis", "wealth management", "investment and finance"]),
        SubjectRule(pattern: "finance|financial",
                    organizers: ["laurier investment and finance", "laurier wealth management", "laurier private capital", "laurier asset management", "laurier insurance and risk", "laurier women investment", "laurier analytics society"],
                    events: ["finance", "financial", "investment", "wealth management", "private capital", "asset management", "bu283", "bu393"]),
        SubjectRule(pattern: "mathematics|mathematical",
                    organizers: ["laurier women in mathematics", "laurier analytics society", "laurier computing society", "faculty of science students association"],
                    events: ["mathematics", "women in mathematics", "ma129", "ma103", "ma122", "math and stats", "analytics society"]),
        SubjectRule(pattern: "biology|biochemistry|biotechnology|biological",
                    organizers: ["laurier biology association", "laurier biotechnology organization", "wlu pre medical society", "medsci undergraduate research", "pre dental society", "wlu pre optometry society", "wlu pre pharmacy club", "society for undergraduate research"],
                    events: ["biology", "biochemistry", "biotechnology", "pre medical", "pre dental", "pre optometry", "pre pharmacy", "medsci", "fossa"]),
        SubjectRule(pattern: "chemistry|chemical",
                    organizers: ["laurier chemistry association", "laurier biotechnology organization", "wlu pre pharmacy club", "wlu pre medical society", "society for undergraduate research"],
                    events: ["chemistry", "biochemistry", "biotechnology", "pre pharmacy", "fossa"]),
        SubjectRule(pattern: "health|paramedicine",
                    organizers: ["health sciences students association", "health studies student association", "wlu pre medical society", "allied health professionals society", "hosa laurier", "medsci undergraduate research", "pre dental society", "wlu pre optometry society", "wlu pre pharmacy club", "laurier patient outreach network"],
                    events: ["health sciences", "health studies", "pre medical", "pre dental", "pre optometry", "pre pharmacy", "allied health", "hosa", "medsci", "patient outreach", "patient connection", "women s health", "casper"]),
        SubjectRule(pattern: "kinesiology",
                    organizers: ["wlu kin kouncil", "strong spine society", "allied health professionals society", "sports management laurier", "health sciences students association", "hosa laurier"],
                    events: ["kinesiology", "kin kouncil", "strong spine", "allied health", "sports management"]),
        SubjectRule(pattern: "psychology|neuroscience|psychotherapy",
                    organizers: ["laurier psychology society", "minds matter laurier", "golden minds", "laurier autism awareness society", "wilfrid laurier speech language pathology"],
                    events: ["psychology", "neuroscience", "psychotherapy", "minds matter", "golden minds", "mental health"]),
        SubjectRule(pattern: "criminology|policing|public safety|crime",
                    organizers: ["criminology students association", "law society students association", "laurier pre law society", "laurier brantford mock trial", "mock trial laurier", "brantford moot club", "laurier moot court"],
                    events: ["criminology", "policing", "public safety", "criminal justice", "mock trial", "moot", "law society", "pre law"]),
        SubjectRule(pattern: "law|juris doctor|sussex",
                    organizers: ["laurier pre law society", "law society students association", "sussex association at laurier", "mock trial laurier", "laurier brantford mock trial", "laurier moot court", "brantford moot club", "women in law laurier", "laurier debate society"],
                    events: ["pre law", "law society", "sussex", "mock trial", "moot", "women in law", "lsat", "law school"]),
        SubjectRule(pattern: "political|politics|policy|governance",
                    organizers: ["association of political science students", "women leading politics association", "laurier debate society", "model united nations", "united nations club", "global studies student association"],
                    events: ["political science", "apss", "politics", "public policy", "global governance", "debate society", "model united nations"]),
        SubjectRule(pattern: "global studies",
                    organizers: ["global studies student association", "model united nations", "united nations club", "international students overcoming war", "world university service"],
                    events: ["global studies", "gssa", "gs 201", "gs201", "international students overcoming war", "model united nations"]),
        SubjectRule(pattern: "communication",
                    organizers: ["communications student association", "the advertising project", "wlu film society", "filmmakers of laurier", "laurier marketing association", "the ink collective"],
                    events: ["communication studies", "communications student association", "advertising project", "film society", "filmmakers"]),
        SubjectRule(pattern: "film",
                    organizers: ["wlu film society", "filmmakers of laurier", "communications student association", "wlu art showcase"],
                    events: ["film society", "filmmakers", "film studies", "film screening"]),
        SubjectRule(pattern: "english",
                    organizers: ["english student association", "the ink collective", "laurier book club", "laurier students for literacy", "laurier students for learning"],
                    events: ["english student association", "ink collective", "book club", "creative writing", "reading circles", "lsfl"]),
        SubjectRule(pattern: "history",
                    organizers: ["history students association", "medieval students society", "wlu archaeology society", "wlu historical medicine"],
                    events: ["history students association", "medieval", "archaeology", "historical medicine"]),
        SubjectRule(pattern: "medieval",
                    organizers: ["medieval students society", "history students association", "wlu archaeology society"],
                    events: ["medieval", "history students association"]),
        SubjectRule(pattern: "philosophy",
                    organizers: ["laurier philosophy club", "bioethics initiative", "laurier debate society"],
                    events: ["philosophy", "bioethics", "debate society"]),
        SubjectRule(pattern: "music|artist",
                    organizers: ["faculty of music students association", "students association of music educators", "laurier acapella association", "orchestral winds laurier", "laurier brass ensemble", "wlu piano forum", "laurier musical theatre"],
                    events: ["faculty of music", "fomsa", "music therapy", "recital", "concert", "orchestra", "wind ensemble", "symphony", "choir", "opera", "jazz", "musical theatre", "acapella", "piano"]),
        SubjectRule(pattern: "education|educational",
                    organizers: ["education student society", "brantford education society", "international education studies students association", "laurier students for literacy", "laurier students for learning", "youth and children studies association"],
                    events: ["faculty of education", "education student society", "wedsoc", "brantford education society", "international education studies", "iessa", "lsfl"]),
        SubjectRule(pattern: "social work",
                    organizers: ["bachelor of social work students association", "lyle s hallman faculty of social work", "laurier social justice club", "laurier homeless care initiative", "laurier youth wellness collective"],
                    events: ["social work", "bsw", "msw", "social justice", "homeless care"]),
        SubjectRule(pattern: "user experience|design",
                    organizers: ["user experience design students association", "ux laurier", "business design laurier", "laurier innovation society"],
                    events: ["user experience", "ux design", "ux laurier", "business design"]),
        SubjectRule(pattern: "game design",
                    organizers: ["golden hawk gaming", "user experience design students association", "ux laurier", "laurier computing society"],
                    events: ["game design", "golden hawk gaming", "super smash"]),
        SubjectRule(pattern: "geography|environmental",
                    organizers: ["geography and environmental studies students association", "laurier institute for water science", "laurier outdoors club", "sustainability in business laurier"],
                    events: ["geography", "environmental", "gessa", "water science", "climate", "sustainability"]),
        SubjectRule(pattern: "religion|theology|divinity|faith|spiritual",
                    organizers: ["religion culture society", "martin luther university college", "beyond belief"],
                    events: ["religion", "theology", "divinity", "martin luther", "spiritual care", "worship"]),
        SubjectRule(pattern: "french|spanish|languages",
                    organizers: ["sir wilfrid laurier french club", "laurier spanish club", "culturexchange", "laurier latinos"],
                    events: ["french club", "spanish club", "francophone", "culturexchange"]),
        SubjectRule(pattern: "sociology|cultural|social justice|human rights|women and gender|human relationships|multidisciplinary|north american|leadership|arts degree",
                    organizers: ["laurier social justice club", "leaders of laurier", "women in leadership laurier", "laurier pride society", "indigenous students association", "human and social sciences association", "global studies student association"],
                    events: ["sociology", "social justice", "human rights", "leaders of laurier", "women in leadership", "human and social sciences"]),
        SubjectRule(pattern: "indigenous",
                    organizers: ["indigenous students association", "laurier social justice club"],
                    events: ["indigenous"]),
        SubjectRule(pattern: "youth and children",
                    organizers: ["youth and children studies association", "laurier youth wellness collective", "brantford education society", "laurier students for literacy"],
                    events: ["youth and children", "youth wellness", "education"]),
        SubjectRule(pattern: "^honours science|^science degree",
                    organizers: ["faculty of science students association", "society for undergraduate research", "laurier stem publishing society", "laurier space society", "physics students initiative", "black students in science"],
                    events: ["faculty of science", "fossa", "space society", "physics", "chemistry", "biology", "mathematics"]),
    ]

    private static func program(_ id: String, _ title: String, degrees: [String], campuses: [String], faculties: [String], undergrad: Bool, grad: Bool) -> StudentProgram {
        StudentProgram(id: id, title: title, degrees: degrees, campuses: campuses, faculties: faculties, isUndergraduate: undergrad, isGraduate: grad)
    }

    public static let all: [StudentProgram] = [
        program("accounting", "Accounting", degrees: ["Graduate Diploma"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Lazaridis School of Business and Economics"], undergrad: false, grad: true),
        program("ancient-studies", "Ancient Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("anthropology", "Anthropology", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("applied-computing", "Applied Computing", degrees: ["MAC"], campuses: ["Waterloo", "Brantford", "Online"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Science"], undergrad: false, grad: true),
        program("applied-expressive-arts-and-psychotherapy", "Applied Expressive Arts and Psychotherapy", degrees: ["Graduate Diploma"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Martin Luther University College"], undergrad: false, grad: true),
        program("applied-health-sciences", "Applied Health Sciences", degrees: ["BASc"], campuses: ["Brantford"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("applied-politics", "Applied Politics", degrees: ["MAP"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Arts"], undergrad: false, grad: true),
        program("archaeology-and-heritage-studies", "Archaeology and Heritage Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("artist", "Artist", degrees: ["Graduate Diploma"], campuses: ["Waterloo"], faculties: ["Faculty of Music", "Faculty of Graduate and Postdoctoral Studies"], undergrad: false, grad: true),
        program("arts-degree-law-degree-university-of-sussex", "Arts Degree + Law Degree, University of Sussex", degrees: ["BA", "LLB"], campuses: ["Waterloo", "Brantford"], faculties: ["Faculty of Arts", "Faculty of Liberal Arts", "Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("arts-degree-master-of-business-administration", "Arts Degree + Master of Business Administration", degrees: ["BA", "MBA"], campuses: ["Brantford", "Waterloo"], faculties: ["Faculty of Human and Social Sciences", "Lazaridis School of Business and Economics", "Faculty of Arts"], undergrad: true, grad: true),
        program("arts-degree-master-s-degree", "Arts Degree + Master's Degree", degrees: ["BA", "MA", "MAP", "MIPP"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: true),
        program("arts-degree-master-s-degree-cardiff-university", "Arts Degree + Master's Degree, Cardiff University", degrees: ["BA", "MA", "MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: true),
        program("arts-degree-master-s-degree-university-of-sussex", "Arts Degree + Master's Degree, University of Sussex", degrees: ["BA", "MA", "MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("biochemistry-and-biotechnology", "Biochemistry and Biotechnology", degrees: ["BSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("biological-and-chemical-sciences", "Biological and Chemical Sciences", degrees: ["PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Science"], undergrad: false, grad: true),
        program("biology", "Biology", degrees: ["BA", "BSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("business-administration", "Business Administration", degrees: ["BBA", "Diploma", "Graduate Diploma", "MBA"], campuses: ["Waterloo", "Toronto"], faculties: ["Lazaridis School of Business and Economics", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("business-administration-computer-science", "Business Administration + Computer Science", degrees: ["BBA", "BSc"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics", "Faculty of Science"], undergrad: true, grad: false),
        program("business-administration-computer-science-university-of-waterloo", "Business Administration + Computer Science, University of Waterloo", degrees: ["BBA", "BCS"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("business-administration-financial-mathematics-and-analytics", "Business Administration + Financial Mathematics and Analytics", degrees: ["BBA", "BA"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics", "Faculty of Science"], undergrad: true, grad: false),
        program("business-administration-mathematics-university-of-waterloo", "Business Administration + Mathematics, University of Waterloo", degrees: ["BBA", "BMath"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("business-economics", "Business Economics", degrees: ["MA"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Lazaridis School of Business and Economics"], undergrad: false, grad: true),
        program("business-technology-management", "Business Technology Management", degrees: ["BBTM"], campuses: ["Milton"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("chemistry", "Chemistry", degrees: ["BSc", "MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("communication-studies", "Communication Studies", degrees: ["BA", "MA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("community-music", "Community Music", degrees: ["MA"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Music"], undergrad: false, grad: true),
        program("computer-science", "Computer Science", degrees: ["BA", "BSc", "Certificate"], campuses: ["Milton", "Waterloo", "Online"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("criminology", "Criminology", degrees: ["BA", "MA"], campuses: ["Brantford"], faculties: ["Faculty of Human and Social Sciences", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("criminology-master-s-degree", "Criminology + Master's Degree", degrees: ["BA", "MA"], campuses: ["Brantford"], faculties: ["Faculty of Human and Social Sciences", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("criminology-and-policing", "Criminology and Policing", degrees: ["BA"], campuses: ["Online"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("cultural-analysis-and-social-theory", "Cultural Analysis and Social Theory", degrees: ["MA"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Arts"], undergrad: false, grad: true),
        program("cultural-studies", "Cultural Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("data-science", "Data Science", degrees: ["BSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("divinity", "Divinity", degrees: ["MDiv"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Martin Luther University College"], undergrad: false, grad: true),
        program("economics", "Economics", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("economics-and-accounting", "Economics and Accounting", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("economics-and-data-analytics", "Economics and Data Analytics", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("economics-and-financial-management", "Economics and Financial Management", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("education", "Education", degrees: ["BEd", "MEd"], campuses: ["Waterloo", "Brantford", "Online"], faculties: ["Faculty of Education", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("educational-studies", "Educational Studies", degrees: ["PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Education"], undergrad: false, grad: true),
        program("english", "English", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("english-and-film-studies", "English and Film Studies", degrees: ["MA", "PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Arts"], undergrad: false, grad: true),
        program("environmental-science", "Environmental Science", degrees: ["BSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("environmental-studies", "Environmental Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("faith-and-community", "Faith and Community", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Martin Luther University College"], undergrad: true, grad: false),
        program("film-studies", "Film Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("film-studies-vancouver-film-school-diploma", "Film Studies + Vancouver Film School Diploma", degrees: ["BA", "Diploma"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("finance", "Finance", degrees: ["MFin"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Lazaridis School of Business and Economics"], undergrad: false, grad: true),
        program("finance-and-management-analytics", "Finance and Management Analytics", degrees: ["MFin", "MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Lazaridis School of Business and Economics"], undergrad: false, grad: true),
        program("financial-mathematics-and-analytics", "Financial Mathematics and Analytics", degrees: ["BA", "BSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("french", "French", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("game-design-and-development", "Game Design and Development", degrees: ["BA"], campuses: ["Brantford"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("geography", "Geography", degrees: ["BA", "BSc", "MA", "MES", "MSc", "PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Science", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("global-crime-and-justice", "Global Crime and Justice", degrees: ["Certificate"], campuses: ["Online"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("global-governance", "Global Governance", degrees: ["PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "School of International Policy and Governance"], undergrad: false, grad: true),
        program("global-justice-religion-and-culture", "Global Justice, Religion and Culture", degrees: ["MA"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Arts"], undergrad: false, grad: true),
        program("global-studies", "Global Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("health-sciences", "Health Sciences", degrees: ["BSc", "MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("health-studies", "Health Studies", degrees: ["BA"], campuses: ["Brantford"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("health-studies-master-of-science-brighton-and-sussex-medical-school", "Health Studies + Master of Science, Brighton and Sussex Medical School", degrees: ["BA", "MSc"], campuses: ["Brantford"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("history", "History", degrees: ["BA", "MA", "PhD"], campuses: ["Brantford", "Waterloo"], faculties: ["Faculty of Liberal Arts", "Faculty of Arts", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("honours-science", "Honours Science", degrees: ["BSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("human-relationships", "Human Relationships", degrees: ["PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Martin Luther University College"], undergrad: false, grad: true),
        program("human-rights", "Human Rights", degrees: ["BA"], campuses: ["Brantford"], faculties: ["Faculty of Liberal Arts"], undergrad: true, grad: false),
        program("human-rights-master-s-degree-university-of-sussex", "Human Rights + Master's Degree, University of Sussex", degrees: ["BA", "MA", "MSc"], campuses: ["Brantford"], faculties: ["Faculty of Liberal Arts"], undergrad: true, grad: false),
        program("indigenous-studies", "Indigenous Studies", degrees: ["BA"], campuses: ["Brantford"], faculties: ["Faculty of Liberal Arts"], undergrad: true, grad: false),
        program("integrative-biology", "Integrative Biology", degrees: ["MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Science"], undergrad: false, grad: true),
        program("intermediate-economics-i-and-ii", "Intermediate Economics I and II", degrees: ["Certificate"], campuses: ["Waterloo"], faculties: ["Lazaridis School of Business and Economics"], undergrad: true, grad: false),
        program("international-education-studies", "International Education Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Education", "Faculty of Arts"], undergrad: true, grad: false),
        program("international-public-policy", "International Public Policy", degrees: ["MIPP"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "School of International Policy and Governance"], undergrad: false, grad: true),
        program("kinesiology", "Kinesiology", degrees: ["BKin", "MSc", "PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Science", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("languages", "Languages", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("law-and-society", "Law and Society", degrees: ["BA"], campuses: ["Brantford"], faculties: ["Faculty of Liberal Arts"], undergrad: true, grad: false),
        program("leadership", "Leadership", degrees: ["BA"], campuses: ["Brantford"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("management", "Management", degrees: ["MSc", "PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Lazaridis School of Business and Economics"], undergrad: false, grad: true),
        program("management-analytics", "Management Analytics", degrees: ["MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Lazaridis School of Business and Economics"], undergrad: false, grad: true),
        program("mathematical-and-statistical-modelling", "Mathematical and Statistical Modelling", degrees: ["PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Science"], undergrad: false, grad: true),
        program("mathematics", "Mathematics", degrees: ["BA", "BSc", "MSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("medieval-and-medievalism-studies", "Medieval and Medievalism Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("multidisciplinary-studies", "Multidisciplinary Studies", degrees: ["BA"], campuses: ["Waterloo", "Brantford", "Online"], faculties: ["Faculty of Human and Social Sciences", "Faculty of Arts"], undergrad: true, grad: false),
        program("multidisciplinary-studies-juris-doctor-griffith-university", "Multidisciplinary Studies + Juris Doctor, Griffith University", degrees: ["BA", "JD"], campuses: ["Waterloo", "Brantford", "Online"], faculties: ["Faculty of Human and Social Sciences", "Faculty of Arts"], undergrad: true, grad: true),
        program("music", "Music", degrees: ["BMus", "PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Music", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("music-therapy", "Music Therapy", degrees: ["BMT", "MMT"], campuses: ["Waterloo"], faculties: ["Faculty of Music", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("music-collaboration-curation-and-creative-performance", "Music: Collaboration, Curation, and Creative Performance", degrees: ["MMus"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Music"], undergrad: false, grad: true),
        program("navigating-the-music-industry-ecosystem", "Navigating the Music Industry Ecosystem", degrees: ["Certificate"], campuses: ["Online"], faculties: ["Faculty of Music"], undergrad: true, grad: false),
        program("north-american-studies", "North American Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("paramedicine", "Paramedicine", degrees: ["BSc"], campuses: ["Online"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("philosophy", "Philosophy", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("policing", "Policing", degrees: ["BA"], campuses: ["Waterloo", "Brantford", "Online"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("policing-for-working-or-retired-police-officers", "Policing for Working or Retired Police Officers", degrees: ["BA"], campuses: ["Online"], faculties: ["Faculty of Human and Social Sciences"], undergrad: true, grad: false),
        program("political-science", "Political Science", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("psychology", "Psychology", degrees: ["BA", "BSc", "MA", "MSc", "PhD"], campuses: ["Milton", "Brantford", "Waterloo"], faculties: ["Faculty of Science", "Faculty of Human and Social Sciences", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("psychology-and-neuroscience", "Psychology and Neuroscience", degrees: ["BSc"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("public-safety", "Public Safety", degrees: ["BA", "Graduate Diploma", "MPS"], campuses: ["Online", "Waterloo", "Brantford"], faculties: ["Faculty of Human and Social Sciences", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("religion-and-culture", "Religion and Culture", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("religion-culture-and-society", "Religion, Culture, and Society", degrees: ["PhD"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Arts"], undergrad: false, grad: true),
        program("science-degree-law-degree-university-of-sussex", "Science Degree + Law Degree, University of Sussex", degrees: ["BSc", "LLB"], campuses: ["Waterloo"], faculties: ["Faculty of Science"], undergrad: true, grad: false),
        program("science-degree-master-of-business-administration", "Science Degree + Master of Business Administration", degrees: ["BA", "BSc", "BKin", "MBA"], campuses: ["Waterloo"], faculties: ["Faculty of Science", "Lazaridis School of Business and Economics"], undergrad: true, grad: true),
        program("social-justice-and-community-engagement", "Social Justice and Community Engagement", degrees: ["MA"], campuses: ["Brantford"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Faculty of Liberal Arts"], undergrad: false, grad: true),
        program("social-work", "Social Work", degrees: ["BSW", "MSW", "PhD"], campuses: ["Brantford", "Kitchener", "Online"], faculties: ["Faculty of Social Work", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("sociology", "Sociology", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("spanish", "Spanish", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("spiritual-care-and-psychotherapy", "Spiritual Care and Psychotherapy", degrees: ["Graduate Diploma"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Martin Luther University College"], undergrad: false, grad: true),
        program("theology", "Theology", degrees: ["MA"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Martin Luther University College"], undergrad: false, grad: true),
        program("theology-and-divinity", "Theology and Divinity", degrees: ["MA", "MDiv"], campuses: ["Waterloo"], faculties: ["Faculty of Graduate and Postdoctoral Studies", "Martin Luther University College"], undergrad: false, grad: true),
        program("user-experience-design", "User Experience Design", degrees: ["BDes", "MSc"], campuses: ["Brantford"], faculties: ["Faculty of Liberal Arts", "Faculty of Graduate and Postdoctoral Studies"], undergrad: true, grad: true),
        program("women-and-gender-studies", "Women and Gender Studies", degrees: ["BA"], campuses: ["Waterloo"], faculties: ["Faculty of Arts"], undergrad: true, grad: false),
        program("youth-and-children-s-studies", "Youth and Children's Studies", degrees: ["BA"], campuses: ["Brantford"], faculties: ["Faculty of Liberal Arts"], undergrad: true, grad: false),
    ]

    private static let byID: [String: StudentProgram] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}
