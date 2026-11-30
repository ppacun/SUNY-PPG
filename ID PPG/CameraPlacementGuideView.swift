import SwiftUI
import AVFoundation
import Darwin

struct CameraPlacementGuideView: View {

    @Environment(\.dismiss)
    private var dismiss

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @AppStorage("hasSeenCameraGuide")
    private var hasSeenCameraGuide = false

    @State private var fingerMoving = false
    @State private var cameraPulse = false

    private let layout = CameraLayoutDetector.detect()

    let onComplete: () -> Void

    var body: some View {

        VStack(spacing: 0) {

            topBar

            Spacer()

            VStack(spacing: 28) {

                cameraIllustration

                instructionSection
            }

            Spacer()

            bottomButton
        }
        .background(
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()
        )
        .onAppear {
            startAnimation()
        }
    }


    // MARK: - Top Bar

    private var topBar: some View {

        HStack {

            Spacer()

            Button("Skip") {
                finishGuide()
            }
            .font(.body)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
    }


    // MARK: - Instructions

    private var instructionSection: some View {

        VStack(spacing: 12) {

            Text("Find the 1× Camera")
                .font(.title)
                .fontWeight(.bold)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)

            if layout.mainLensIndex == nil {

                Text(
                    """
                    Look at the live camera preview and slowly move the pad of your fingertip across the rear camera lenses until the preview turns red.
                    """
                )
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            } else {

                Text(
                    """
                    Look at the camera preview and slowly move the pad of your fingertip toward the highlighted rear camera.
                    """
                )
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }

            Text(
                """
                Cover the measurement camera and flash until the preview turns red. Keep the other camera lenses uncovered and apply gentle pressure.
                """
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(
                horizontal: false,
                vertical: true
            )
        }
        .padding(.horizontal, 30)
    }


    // MARK: - Camera Illustration

    private var cameraIllustration: some View {

        ZStack(alignment: .topLeading) {

            RoundedRectangle(
                cornerRadius: 42,
                style: .continuous
            )
            .fill(
                Color(uiColor: .secondarySystemBackground)
            )
            .overlay {

                RoundedRectangle(
                    cornerRadius: 42,
                    style: .continuous
                )
                .stroke(
                    Color.secondary.opacity(0.20),
                    lineWidth: 2
                )
            }
            .frame(
                width: 260,
                height: 355
            )

            if layout == .unknown {

                unknownCameraGraphic
                    .frame(
                        width: 260,
                        height: 355
                    )

            } else {

                ZStack(alignment: .topLeading) {

                    cameraBump

                    ForEach(
                        layout.lensPositions.indices,
                        id: \.self
                    ) { index in

                        lens(
                            highlighted:
                                index == layout.mainLensIndex
                        )
                        .position(
                            layout.lensPositions[index]
                        )
                    }

                    flashGraphic
                        .position(
                            layout.flashPosition
                        )

                    if let lidar = layout.lidarPosition {

                        lidarGraphic
                            .position(lidar)
                    }
                }
                .frame(
                    width: 230,
                    height: 175
                )
                .padding(.leading, 15)
                .padding(.top, 15)

                if layout.mainLensIndex != nil {

                    fingerGraphic
                        .position(
                            fingerMoving
                                ? targetFingerPosition
                                : startingFingerPosition
                        )
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(
            width: 260,
            height: 355
        )
        .padding(.vertical, 10)
    }


    // MARK: - Camera Bump

    private var cameraBump: some View {

        RoundedRectangle(
            cornerRadius: layout.bumpCornerRadius,
            style: .continuous
        )
        .fill(
            Color(uiColor: .tertiarySystemBackground)
        )
        .overlay {

            RoundedRectangle(
                cornerRadius: layout.bumpCornerRadius,
                style: .continuous
            )
            .stroke(
                Color.secondary.opacity(0.15),
                lineWidth: 1
            )
        }
        .frame(
            width: layout.bumpWidth,
            height: layout.bumpHeight
        )
    }


    // MARK: - Camera Lens

    private func lens(
        highlighted: Bool
    ) -> some View {

        ZStack {

            Circle()
                .fill(Color.gray.opacity(0.5))
                .frame(
                    width: 64,
                    height: 64
                )

            Circle()
                .fill(Color.black)
                .frame(
                    width: 56,
                    height: 56
                )

            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color.blue.opacity(0.5),
                            Color.black
                        ],
                        center: .center,
                        startRadius: 1,
                        endRadius: 24
                    )
                )
                .frame(
                    width: 43,
                    height: 43
                )

            Circle()
                .fill(
                    Color.blue.opacity(0.25)
                )
                .frame(
                    width: 18,
                    height: 18
                )

            if highlighted {

                Circle()
                    .stroke(
                        Color.green,
                        lineWidth: 4
                    )
                    .frame(
                        width: 74,
                        height: 74
                    )
                    .scaleEffect(
                        cameraPulse ? 1.10 : 1
                    )
                    .opacity(
                        cameraPulse ? 0.55 : 1
                    )

                Text("1×")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.green)
                    .clipShape(Capsule())
                    .offset(y: 43)
            }
        }
        .frame(
            width: 74,
            height: 74
        )
    }


    // MARK: - Flash

    private var flashGraphic: some View {

        ZStack {

            Circle()
                .fill(
                    Color.gray.opacity(0.30)
                )
                .frame(
                    width: 28,
                    height: 28
                )

            Circle()
                .fill(
                    Color.yellow.opacity(0.9)
                )
                .frame(
                    width: 22,
                    height: 22
                )

            Circle()
                .stroke(
                    Color.yellow,
                    lineWidth: 3
                )
                .frame(
                    width: 35,
                    height: 35
                )
                .scaleEffect(
                    cameraPulse ? 1.18 : 1
                )
                .opacity(
                    cameraPulse ? 0.30 : 0.85
                )
        }
        .frame(
            width: 35,
            height: 35
        )
    }


    // MARK: - LiDAR

    private var lidarGraphic: some View {

        ZStack {

            Circle()
                .fill(
                    Color.gray.opacity(0.5)
                )
                .frame(
                    width: 30,
                    height: 30
                )

            Circle()
                .fill(Color.black)
                .frame(
                    width: 24,
                    height: 24
                )

            Circle()
                .fill(
                    Color.blue.opacity(0.15)
                )
                .frame(
                    width: 12,
                    height: 12
                )
        }
    }


    // MARK: - Finger

    private var fingerGraphic: some View {

        ZStack {

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [

                            Color(
                                red: 0.94,
                                green: 0.76,
                                blue: 0.64
                            ),

                            Color(
                                red: 0.84,
                                green: 0.60,
                                blue: 0.48
                            )
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(
                    width: 68,
                    height: 165
                )

            Capsule()
                .stroke(
                    Color.black.opacity(0.10),
                    lineWidth: 1
                )
                .frame(
                    width: 68,
                    height: 165
                )

            RoundedRectangle(
                cornerRadius: 14,
                style: .continuous
            )
            .fill(
                Color.white.opacity(0.25)
            )
            .frame(
                width: 38,
                height: 32
            )
            .offset(y: -48)
        }
        .rotationEffect(
            .degrees(-25)
        )
        .shadow(
            color: .black.opacity(0.15),
            radius: 6,
            x: 2,
            y: 4
        )
    }


    // MARK: - Unknown Camera Graphic

    private var unknownCameraGraphic: some View {

        VStack(spacing: 20) {

            Image(systemName: "camera.fill")
                .font(
                    .system(
                        size: 60,
                        weight: .medium
                    )
                )
                .foregroundStyle(.secondary)

            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 65))
                .foregroundStyle(.secondary)

            Text("Use the Live Preview")
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
        }
    }


    // MARK: - Finger Positions

    private var startingFingerPosition: CGPoint {

        CGPoint(
            x: 205,
            y: 275
        )
    }

    private var targetFingerPosition: CGPoint {

        guard let index = layout.mainLensIndex,
              layout.lensPositions.indices.contains(index)
        else {
            return startingFingerPosition
        }

        let mainLens = layout.lensPositions[index]

        return CGPoint(
            x: mainLens.x + 40,
            y: mainLens.y + 75
        )
    }


    // MARK: - Bottom Button

    private var bottomButton: some View {

        Button {

            finishGuide()

        } label: {

            Text("Open Camera")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
        }
        .buttonStyle(.borderedProminent)
        .tint(.red)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }


    // MARK: - Animation

    private func startAnimation() {

        fingerMoving = false
        cameraPulse = false

        guard layout != .unknown else {
            return
        }

        guard !reduceMotion else {

            fingerMoving = true

            return
        }

        withAnimation(
            .easeInOut(duration: 1.8)
                .repeatForever(
                    autoreverses: true
                )
        ) {

            fingerMoving = true
        }

        withAnimation(
            .easeInOut(duration: 0.85)
                .repeatForever(
                    autoreverses: true
                )
        ) {

            cameraPulse = true
        }
    }


    // MARK: - Finish Guide

    private func finishGuide() {

        hasSeenCameraGuide = true

        dismiss()

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.15
        ) {

            onComplete()
        }
    }
}


// MARK: - Camera Layout

private enum CameraGuideLayout: Equatable {

    case single

    case singlePlateau

    case dualVerticalOld

    case dualVerticalNew

    case dualDiagonal

    case dualHorizontal

    case triple

    case triplePlateau

    case unknown


    // MARK: - Lens Positions

    var lensPositions: [CGPoint] {

        switch self {

        case .single:

            return [
                CGPoint(x: 45, y: 45)
            ]


        case .singlePlateau:

            return [
                CGPoint(x: 45, y: 45)
            ]


        case .dualVerticalOld,
             .dualVerticalNew:

            return [
                CGPoint(x: 45, y: 45),
                CGPoint(x: 45, y: 120)
            ]


        case .dualDiagonal:

            return [
                CGPoint(x: 45, y: 45),
                CGPoint(x: 120, y: 120)
            ]


        case .dualHorizontal:

            return [
                CGPoint(x: 45, y: 45),
                CGPoint(x: 120, y: 45)
            ]


        case .triple,
             .triplePlateau:

            return [
                CGPoint(x: 45, y: 45),
                CGPoint(x: 45, y: 125),
                CGPoint(x: 125, y: 85)
            ]


        case .unknown:

            return []
        }
    }


    // MARK: - Main Camera Index

    var mainLensIndex: Int? {

        switch self {

        case .single,
             .singlePlateau:

            return 0


        case .dualVerticalOld,
             .dualVerticalNew:

            return 0


        case .dualDiagonal:

            return 1


        case .dualHorizontal:

            return 1


        case .triple,
             .triplePlateau:

           
            return 1


        case .unknown:

            return 1
        }
    }


    // MARK: - Flash Position

    var flashPosition: CGPoint {

        switch self {

        case .single:

            return CGPoint(
                x: 100,
                y: 45
            )


        case .singlePlateau:

            return CGPoint(
                x: 195,
                y: 45
            )


        case .dualVerticalOld:

            return CGPoint(
                x: 120,
                y: 45
            )


        case .dualVerticalNew:

            return CGPoint(
                x: 125,
                y: 82
            )


        case .dualDiagonal:

            return CGPoint(
                x: 125,
                y: 40
            )


        case .dualHorizontal:

            return CGPoint(
                x: 185,
                y: 45
            )


        case .triple:

            return CGPoint(
                x: 125,
                y: 25
            )


        case .triplePlateau:

            return CGPoint(
                x: 195,
                y: 35
            )


        case .unknown:

            return .zero
        }
    }


    // MARK: - LiDAR Position

    var lidarPosition: CGPoint? {

        switch self {

        case .triplePlateau:

            return CGPoint(
                x: 195,
                y: 135
            )

        default:

            return nil
        }
    }


    // MARK: - Camera Bump Width

    var bumpWidth: CGFloat {

        switch self {

        case .single,
             .dualVerticalNew:

            return 90


        case .dualVerticalOld,
             .dualDiagonal:

            return 165


        case .triple:

            return 175


        case .singlePlateau,
             .dualHorizontal,
             .triplePlateau:

            return 230


        case .unknown:

            return 0
        }
    }


    // MARK: - Camera Bump Height

    var bumpHeight: CGFloat {

        switch self {

        case .single,
             .singlePlateau,
             .dualHorizontal:

            return 90


        case .dualVerticalOld,
             .dualVerticalNew,
             .dualDiagonal:

            return 165


        case .triple,
             .triplePlateau:

            return 175


        case .unknown:

            return 0
        }
    }


    // MARK: - Camera Bump Corner Radius

    var bumpCornerRadius: CGFloat {

        switch self {

        case .singlePlateau,
             .dualHorizontal:

            return 42


        default:

            return 30
        }
    }
}


// MARK: - Camera Layout Detector

private enum CameraLayoutDetector {

    static func modelIdentifier() -> String {

        #if targetEnvironment(simulator)

        return ProcessInfo.processInfo
            .environment["SIMULATOR_MODEL_IDENTIFIER"]
            ?? "Unknown"

        #else

        var systemInfo = utsname()

        uname(&systemInfo)

        return Mirror(
            reflecting: systemInfo.machine
        )
        .children
        .compactMap {
            $0.value as? Int8
        }
        .prefix {
            $0 != 0
        }
        .map {
            String(
                UnicodeScalar(
                    UInt8(bitPattern: $0)
                )
            )
        }
        .joined()

        #endif
    }


    static func detect() -> CameraGuideLayout {

        let model = modelIdentifier()

        print("Detected iPhone model: \(model)")

        switch model {

        // MARK: - Single Camera
        // iPhone 8
        // iPhone XR
        // iPhone SE 2
        // iPhone SE 3
        // iPhone 16e
        // iPhone 17e

        case "iPhone10,1",
             "iPhone10,4",
             "iPhone11,8",
             "iPhone12,8",
             "iPhone14,6",
             "iPhone17,5",
             "iPhone18,5":

            return .single


        // MARK: - iPhone Air

        case "iPhone18,4":

            return .singlePlateau


        // MARK: - Older Vertical Cameras
        // iPhone 11
        // iPhone 12
        // iPhone 12 mini

        case "iPhone12,1",
             "iPhone13,1",
             "iPhone13,2":

            return .dualVerticalOld


        // MARK: - Diagonal Cameras
        // iPhone 13 / mini
        // iPhone 14 / Plus
        // iPhone 15 / Plus

        case "iPhone14,4",
             "iPhone14,5",
             "iPhone14,7",
             "iPhone14,8",
             "iPhone15,4",
             "iPhone15,5":

            return .dualDiagonal


        // MARK: - New Vertical Cameras
        // iPhone 16
        // iPhone 16 Plus
        // iPhone 17

        case "iPhone17,3",
             "iPhone17,4",
             "iPhone18,3":

            return .dualVerticalNew


        // MARK: - Horizontal Cameras
        // iPhone Duo

        case "iPhone19,4":

            return .dualHorizontal


        // MARK: - Traditional Triple Cameras
        // iPhone 11 Pro through iPhone 16 Pro

        case "iPhone12,3",
             "iPhone12,5",
             "iPhone13,3",
             "iPhone13,4",
             "iPhone14,2",
             "iPhone14,3",
             "iPhone15,2",
             "iPhone15,3",
             "iPhone16,1",
             "iPhone16,2",
             "iPhone17,1",
             "iPhone17,2":

            return .triple


        // MARK: - Triple Camera Plateau
        // iPhone 17 Pro
        // iPhone 17 Pro Max
        // iPhone 18 Pro
        // iPhone 18 Pro Max

        case "iPhone18,1",
             "iPhone18,2",
             "iPhone19,2",
             "iPhone19,3":

            return .triplePlateau


        // MARK: - Unknown Devices

        default:

            print(
                "Unmapped camera layout: \(model)"
            )

            return .unknown
        }
    }
}


// MARK: - Preview

struct CameraPlacementGuideView_Previews: PreviewProvider {

    static var previews: some View {

        CameraPlacementGuideView {

        }
    }
}
