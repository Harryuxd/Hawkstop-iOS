import SwiftUI
import HawkstopKit

struct AppEmptyState: View {
    let title: String
    let message: String
    var icon: FontAwesomeIcon = .ticket
    var compact = false
    var body: some View {
        VStack(spacing: compact ? 14 : 22) {
            ZStack {
                RoundedRectangle(cornerRadius: compact ? 20 : 25)
                    .fill(HawkstopColors.pillBackground)
                    .overlay(RoundedRectangle(cornerRadius: compact ? 20 : 25).stroke(HawkstopColors.cardStroke, lineWidth: 0.7))
                FAIcon(icon, size: compact ? 27 : 36, color: .white)
                    .shadow(color: .black.opacity(0.22), radius: 3, y: 3)
            }.frame(width: compact ? 66 : 82, height: compact ? 66 : 82).accessibilityHidden(true)
            VStack(spacing: 9) {
                Text(title).font(.brand(.title3, weight: .semibold))
                Text(message).font(.brand(.subheadline)).multilineTextAlignment(.center).lineSpacing(3)
            }.foregroundStyle(HawkstopColors.textSecondary)
        }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, compact ? 24 : 44)
    }
}

struct ProfileAvatar: View {
    @AppStorage("profileName") private var name = "Harry"
    @AppStorage("profileAvatarColorIndex") private var colorIndex = -1
    @AppStorage("profilePhotoFilename") private var photoFilename = ""
    var size: CGFloat = 34
    @State private var photo: UIImage?
    private let colors: [Color] = [Color(red: 0.36, green: 0.28, blue: 0.72), Color(red: 0.1, green: 0.47, blue: 0.53), Color(red: 0.72, green: 0.29, blue: 0.32), Color(red: 0.2, green: 0.42, blue: 0.7), Color(red: 0.48, green: 0.32, blue: 0.53)]
    var body: some View {
        Group {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Circle().fill(colors[max(0, colorIndex) % colors.count])
                    .overlay(Text(ProfileIdentity.initials(for: name)).font(.brand(size: size * 0.36, weight: .semibold, design: .rounded)).foregroundStyle(.white))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
        .onAppear { if colorIndex < 0 { colorIndex = Int.random(in: colors.indices) } }
        .task(id: photoFilename) {
            let filename = photoFilename
            photo = await Task.detached { ProfilePhotoStorage.loadImage(filename: filename) }.value
        }
    }
}

struct ProfileToolbarItem: ToolbarContent {
    var placement: ToolbarItemPlacement = .topBarLeading
    var body: some ToolbarContent {
        if #available(iOS 26, *) {
            ToolbarItem(placement: placement) { profileLink }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { profileLink }
        }
    }
    private var profileLink: some View {
        NavigationLink { ProfileView() } label: { ProfileAvatar() }
            .buttonStyle(.plain).accessibilityLabel("Profile and settings")
    }
}
