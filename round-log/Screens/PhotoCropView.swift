import SwiftUI

struct PhotoCropView: View {
    let image: UIImage
    let onSet: (PhotoCrop) -> Void
    let onCancel: () -> Void

    @State private var crop: PhotoCrop
    @State private var pinch: CGFloat = 1
    @State private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let maxScale: CGFloat = 5

    init(image: UIImage, crop: PhotoCrop = PhotoCrop(), onSet: @escaping (PhotoCrop) -> Void, onCancel: @escaping () -> Void) {
        self.image = image
        self.onSet = onSet
        self.onCancel = onCancel
        _crop = State(initialValue: crop)
    }

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width - 48, geo.size.height - 260)
            let circle = CGRect(x: (geo.size.width - d) / 2, y: (geo.size.height - d) / 2 - 20, width: d, height: d)
            let live = liveCrop(d: d)
            let fit = d / min(image.size.width, image.size.height)
            let shown = fit * live.scale

            ZStack {
                Color.bg.ignoresSafeArea()

                Image(uiImage: image)
                    .resizable()
                    .frame(width: image.size.width * shown, height: image.size.height * shown)
                    .position(x: circle.midX + live.x * d, y: circle.midY + live.y * d)
                    .accessibilityHidden(true)

                Path { p in
                    p.addRect(CGRect(origin: .zero, size: geo.size).insetBy(dx: -200, dy: -200))
                    p.addEllipse(in: circle)
                }
                .fill(Color.bg.opacity(0.82), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)
                Circle()
                    .strokeBorder(Color.ink.opacity(0.25), lineWidth: 1)
                    .frame(width: d, height: d)
                    .position(x: circle.midX, y: circle.midY)
                    .allowsHitTesting(false)

                VStack {
                    Text("Move and scale")
                        .font(.inter(17, .semibold)).foregroundStyle(Color.ink)
                        .padding(.top, 18)
                    Spacer()
                    HStack {
                        Button("Cancel", action: onCancel)
                            .font(.inter(17)).foregroundStyle(Color.ink)
                            .frame(height: 50).padding(.horizontal, 8)
                        Spacer()
                        Button {
                            Haptics.tick()
                            onSet(clamped(crop, d: d))
                        } label: {
                            Text("Set photo")
                                .font(.inter(17, .semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 24).frame(height: 50)
                                .background(Capsule().fill(Color(hex: 0x1A1A1A)))
                        }
                        .buttonStyle(PressScaleStyle(scale: 0.97))
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SimultaneousGesture(
                    MagnifyGesture().onChanged { pinch = $0.magnification }.onEnded { _ in commit(d: d) },
                    DragGesture(minimumDistance: 1).onChanged { drag = $0.translation }.onEnded { _ in commit(d: d) }
                )
            )
            .onTapGesture(count: 2) {
                withAnimation(settle) { crop = PhotoCrop() }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Zoom in") { withAnimation(settle) { crop = clamped(PhotoCrop(scale: crop.scale * 1.25, x: crop.x, y: crop.y), d: d) } }
            .accessibilityAction(named: "Zoom out") { withAnimation(settle) { crop = clamped(PhotoCrop(scale: crop.scale / 1.25, x: crop.x, y: crop.y), d: d) } }
        }
        .statusBarHidden()
    }

    private var settle: Animation { reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.85) }

    private func liveCrop(d: CGFloat) -> PhotoCrop {
        let s = min(max(crop.scale * pinch, 0.6), Self.maxScale * 1.2)
        return PhotoCrop(scale: s, x: crop.x + drag.width / d, y: crop.y + drag.height / d)
    }

    private func commit(d: CGFloat) {
        let next = clamped(liveCrop(d: d), d: d)
        pinch = 1
        drag = .zero
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { crop = liveCrop(d: d) }
        withAnimation(settle) { crop = next }
    }

    private func clamped(_ c: PhotoCrop, d: CGFloat) -> PhotoCrop {
        let s = min(max(c.scale, 1), Self.maxScale)
        let m = min(image.size.width, image.size.height)
        let maxX = (image.size.width * s / m - 1) / 2
        let maxY = (image.size.height * s / m - 1) / 2
        return PhotoCrop(scale: s, x: min(max(c.x, -maxX), maxX), y: min(max(c.y, -maxY), maxY))
    }
}

struct AvatarView: View {
    var name: String
    var size: CGFloat
    var fill: Color = Color(hex: 0xE4E4E1)
    var ink: Color = .ink

    var body: some View {
        let photo = ProfilePhoto.shared.avatar
        ZStack {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                Circle().fill(fill)
                if let first = name.trimmingCharacters(in: .whitespaces).first {
                    Text(String(first).uppercased()).font(.inter(size * 0.375, .semibold))
                } else {
                    Image(systemName: "person.fill").font(.system(size: size * 0.375, weight: .medium))
                }
            }
        }
        .foregroundStyle(ink)
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
