import Foundation
import HawkstopKit

/// Campuses with their own safety contacts. "All campuses" on Home opens Waterloo here.
enum SafetyCampus: String, CaseIterable, Identifiable {
    case waterloo = "Waterloo", brantford = "Brantford", milton = "Milton"
    var id: Self { self }

    init(_ campus: HomeCampus) {
        switch campus {
        case .brantford: self = .brantford
        case .milton: self = .milton
        case .waterloo, .all: self = .waterloo
        }
    }
}

struct SafetyContact: Identifiable {
    let name: String
    var detail: String? = nil
    var phone: String? = nil
    var text: (number: String, body: String)? = nil
    var email: String? = nil
    var link: URL? = nil
    var id: String { name }

    var phoneURL: URL? { phone.flatMap { URL(string: "tel:\($0.filter(\.isNumber))") } }
    var textURL: URL? { text.flatMap { URL(string: $0.body.isEmpty ? "sms:\($0.number)" : "sms:\($0.number)&body=\($0.body)") } }
    var emailURL: URL? { email.flatMap { URL(string: "mailto:\($0)") } }
}

struct SafetyContactSection: Identifiable {
    let title: String
    var footer: String? = nil
    let contacts: [SafetyContact]
    var id: String { title }
}

struct SafetyProcedure: Identifiable {
    let title: String
    let action: String
    let icon: FontAwesomeIcon
    let steps: [String]
    var id: String { title }
}

/// Laurier safety contacts, verified November 2026 against students.wlu.ca, wlu.ca and yourstudentsunion.ca.
/// SAFEHawk (AppArmor) downloads its menus at runtime, so its APK carries none of these numbers.
enum SafetyDirectory {
    static let specialConstables = SafetyContact(
        name: "Special Constable Service", detail: "24/7 on every Laurier campus. x3333 from a campus phone.",
        phone: "519-885-3333", email: "dispatch@wlu.ca")
    static let tty = "548-558-1940"
    static let alertsURL = URL(string: "https://x.com/WLUSCS")!
    static let onlineReportURL = URL(string: "https://students.wlu.ca/campus-services/safety/special-constable-service/staff.html")!

    static func hawkWalk(_ campus: SafetyCampus) -> SafetyContactSection {
        let afterHours = "Outside Hawk Walk hours, Special Constables will help you get there safely: 519-885-3333."
        switch campus {
        case .waterloo:
            return SafetyContactSection(title: "Hawk Walk", footer: afterHours, contacts: [
                SafetyContact(name: "Hawk Walk Waterloo", detail: "Volunteers walk you to and from campus, evenings September to April. Van rides leave the Bricker Academic lot for homes more than 2 km away.",
                              phone: "519-886-3668", email: "walkwdispatch@wlu.ca"),
            ])
        case .brantford:
            return SafetyContactSection(title: "Hawk Walk", footer: afterHours, contacts: [
                SafetyContact(name: "Hawk Walk Brantford", detail: "The Students’ Union lists Brantford Hawk Walk as closed until further notice.",
                              phone: "519-751-7875", email: "walkbdispatch@wlu.ca"),
            ])
        case .milton:
            return SafetyContactSection(title: "Hawk Walk", footer: "Hawk Walk doesn’t run at Milton.", contacts: [
                SafetyContact(name: "Special Constable Service", detail: "Call for a safe walk on campus.", phone: "519-885-3333"),
            ])
        }
    }

    static func support(_ campus: SafetyCampus) -> [SafetyContactSection] {
        let local: SafetyContact = switch campus {
        case .waterloo: SafetyContact(name: "Here 24/7", detail: "Crisis support and referrals for Waterloo Region.", phone: "1-844-437-3247")
        case .brantford: SafetyContact(name: "Brant Crisis Line", detail: "24/7 crisis support in Brantford.", phone: "519-752-2273")
        case .milton: SafetyContact(name: "COAST Halton", detail: "24/7 crisis outreach and support in Halton.", phone: "1-877-825-9011")
        }
        let wellness: SafetyContact = switch campus {
        case .waterloo: SafetyContact(name: "Student Wellness Centre", detail: "Second floor, Student Services Building.", phone: "548-889-3239", email: "wellness@wlu.ca")
        case .brantford: SafetyContact(name: "Student Wellness Centre", detail: "Second floor, Student Centre, 103 Darling St.", phone: "548-889-5588", email: "lbwellnesscentre@wlu.ca")
        case .milton: SafetyContact(name: "Student Wellness Centre", detail: "In-person counselling Tuesdays in MAC-132.", phone: "548-889-5588", email: "lbwellnesscentre@wlu.ca")
        }
        var sections = [
            SafetyContactSection(title: "Right now", footer: "If you can’t keep yourself safe, call 911 or Special Constables.", contacts: [
                SafetyContact(name: "988 Suicide Crisis Helpline", detail: "Call or text, any time.", phone: "988", text: ("988", "")),
                SafetyContact(name: "Good2Talk", detail: "Free counselling for Ontario post-secondary students, 24/7.", phone: "1-866-925-5454", text: ("686868", "GOOD2TALKON")),
                local,
            ]),
            SafetyContactSection(title: "On campus", contacts: [wellness]),
        ]
        switch campus {
        case .waterloo:
            sections.append(SafetyContactSection(title: "Sexual violence support", contacts: [
                SafetyContact(name: "Sexual Assault Support Centre of Waterloo Region", phone: "519-741-8633"),
            ]))
        case .brantford:
            sections.append(SafetyContactSection(title: "Sexual violence support", contacts: [
                SafetyContact(name: "Sexual Assault Centre of Brant", detail: "24-hour crisis line.", phone: "519-751-3471"),
            ]))
        case .milton: break
        }
        return sections
    }

    static let report: [SafetyContactSection] = [
        SafetyContactSection(title: "Report to Laurier", footer: "Online reports are for crimes that aren’t in progress, with no injuries, and lost or damaged property under $5,000.", contacts: [
            SafetyContact(name: "Special Constable Service", detail: "Non-emergency reports, any time.", phone: "519-885-3333", email: "dispatch@wlu.ca"),
            SafetyContact(name: "Report a crime online", detail: "Laurier’s Special Constable Service form.", link: onlineReportURL),
        ]),
        SafetyContactSection(title: "Anonymous", contacts: [
            SafetyContact(name: "Crime Stoppers", detail: "Leave a tip without giving your name.", phone: "1-800-222-8477"),
        ]),
    ]

    static func community(_ campus: SafetyCampus) -> [SafetyContactSection] {
        let police: SafetyContact = switch campus {
        case .waterloo: SafetyContact(name: "Waterloo Regional Police", detail: "Non-emergency line.", phone: "519-570-9777")
        case .brantford: SafetyContact(name: "Brantford Police Service", detail: "Non-emergency line.", phone: "519-756-7050")
        case .milton: SafetyContact(name: "Halton Regional Police", detail: "Non-emergency line.", phone: "905-825-4777")
        }
        return [
            SafetyContactSection(title: "Police", contacts: [police]),
            SafetyContactSection(title: "Health advice", footer: "These don’t replace 911 in an emergency.", contacts: [
                SafetyContact(name: "Telehealth Ontario", detail: "Talk to a registered nurse, 24/7.", phone: "1-866-797-0000"),
                SafetyContact(name: "Ontario Poison Centre", detail: "Poisonings and overdoses.", phone: "1-844-764-7669"),
            ]),
        ]
    }

    /// Laurier's published emergency procedures (students.wlu.ca, Special Constable Service).
    static let procedures: [SafetyProcedure] = [
        SafetyProcedure(title: "Lockdown", action: "Run, hide, act", icon: .lock, steps: [
            "Run: if it’s safe and you’re able, move quickly to a safe location.",
            "Hide: if it’s unsafe or you can’t run, lock or barricade the door, stay quiet and silence your phone. Don’t leave until emergency responders tell you to.",
            "Act: take whatever action you need to protect yourself if you can’t run or hide.",
        ]),
        SafetyProcedure(title: "Hold and secure", action: "Stay inside", icon: .doorClosed, steps: [
            "If you’re on campus, go or stay inside and wait for instructions.",
            "No one leaves until told to. Exterior doors are locked.",
            "Stay away from windows and doors. Classes and work continue inside.",
            "If you’re off campus, avoid the area.",
        ]),
        SafetyProcedure(title: "Shelter in place", action: "Stay indoors", icon: .house, steps: [
            "Go inside, or stay inside, and wait for instructions.",
            "Move to the middle of the room, away from exterior windows and doors.",
            "In extreme weather such as a tornado, go to the lowest floor, a closet, a bathroom or under a staircase.",
        ]),
        SafetyProcedure(title: "Fire or evacuation", action: "Leave now", icon: .fire, steps: [
            "Pull the nearest fire alarm and head to the nearest exit.",
            "Call Special Constables or 911.",
            "Use the stairs, not elevators, and help anyone who needs it.",
            "Meet at the designated safe area and check everyone is there.",
            "Go back in only when emergency responders say so.",
        ]),
        SafetyProcedure(title: "Medical emergency", action: "Call for help", icon: .kitMedical, steps: [
            "Call Special Constables or 911 and give your name, location and the type of emergency.",
            "Stay on the phone and follow their instructions.",
            "Only move someone who is hurt if they’re in immediate danger.",
        ]),
        SafetyProcedure(title: "Chemical spill", action: "Assess, then act", icon: .flask, steps: [
            "Spill inside: leave the area or building, then call Special Constables with the chemical, the size of the spill and anyone exposed.",
            "Hazard outside: shelter in place, seal doors, windows and vents, and turn off fans, air conditioning and heaters.",
        ]),
    ]
}
