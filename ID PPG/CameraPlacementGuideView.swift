import SwiftUI
import AVFoundation

struct CameraPlacementGuideView: View {

    @Environment(\.dismiss)
    private var dismiss

    @AppStorage("hasSeenCameraGuide")
    private var hasSeenCameraGuide = false

    @State private var fingerOffset: CGSize =
        CGSize(width: 120, height: 145)

    @State private var fingerOpacity = 0.0

    @State private var cameraPulse = false
    @State private var flashPulse = false

    private let layout =
        CameraLayoutDetector.detect()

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
            Color(
                uiColor: .systemBackground
            )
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


            Text(
                """
                Look at the camera preview and slowly move the pad of your fingertip toward the highlighted rear camera.
                """
            )
            .font(.body)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(
                horizontal: false,
                vertical: true
            )


            Text(
                """
                Cover the highlighted camera and flash until the preview turns red. Keep the other camera lenses uncovered.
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

        ZStack {

            RoundedRectangle(
                cornerRadius: 42,
                style: .continuous
            )
            .fill(
                Color(
                    uiColor:
                        .secondarySystemBackground
                )
            )
            .frame(
                width: 260,
                height: 355
            )


            VStack {

                HStack {

                    ZStack {

                        RoundedRectangle(
                            cornerRadius: 30,
                            style: .continuous
                        )
                        .fill(
                            Color(
                                uiColor:
                                    .tertiarySystemBackground
                            )
                        )
                        .frame(
                            width: 158,
                            height: 158
                        )


                        cameraLayoutGraphic
                    }

                    Spacer()
                }
                .padding(.leading, 20)
                .padding(.top, 20)

                Spacer()
            }


            fingerGraphic
                .offset(
                    x: fingerOffset.width,
                    y: fingerOffset.height
                )
                .opacity(
                    fingerOpacity
                )
        }
        .frame(
            width: 280,
            height: 375
        )
    }


    // MARK: - Camera Layout

    @ViewBuilder
    private var cameraLayoutGraphic: some View {

        switch layout {

        case .single:

            ZStack {

                lens(
                    x: -26,
                    y: -20,
                    highlighted: true
                )

                flash(
                    x: 38,
                    y: 34
                )
            }


        case .dualVertical:

            ZStack {

                lens(
                    x: -34,
                    y: -36,
                    highlighted: true
                )

                lens(
                    x: -34,
                    y: 38,
                    highlighted: false
                )

                flash(
                    x: 38,
                    y: 4
                )
            }


        case .dualDiagonal:

            ZStack {

                lens(
                    x: -36,
                    y: -36,
                    highlighted: false
                )

                lens(
                    x: 36,
                    y: 36,
                    highlighted: true
                )

                flash(
                    x: 38,
                    y: -36
                )
            }


        case .triple:

            ZStack {

                lens(
                    x: -38,
                    y: -38,
                    highlighted: true
                )

                lens(
                    x: 38,
                    y: -38,
                    highlighted: false
                )

                lens(
                    x: -38,
                    y: 38,
                    highlighted: false
                )

                flash(
                    x: 38,
                    y: 38
                )
            }
        }
    }


    // MARK: - Lens

    private func lens(
        x: CGFloat,
        y: CGFloat,
        highlighted: Bool
    ) -> some View {

        ZStack {

            Circle()
                .fill(.black)
                .frame(
                    width: 54,
                    height: 54
                )


            Circle()
                .fill(
                    Color.blue.opacity(0.22)
                )
                .frame(
                    width: 33,
                    height: 33
                )


            if highlighted {

                Circle()
                    .stroke(
                        Color.green,
                        lineWidth: 4
                    )
                    .frame(
                        width: 66,
                        height: 66
                    )
                    .scaleEffect(
                        cameraPulse
                        ? 1.12
                        : 1
                    )
                    .opacity(
                        cameraPulse
                        ? 0.45
                        : 1
                    )


                Text("1×")
                    .font(.caption2)
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Color.green
                    )
                    .clipShape(
                        Capsule()
                    )
                    .offset(
                        y: 43
                    )
            }
        }
        .offset(
            x: x,
            y: y
        )
    }


    // MARK: - Flash

    private func flash(
        x: CGFloat,
        y: CGFloat
    ) -> some View {

        ZStack {

            Circle()
                .fill(
                    Color.yellow
                        .opacity(0.92)
                )
                .frame(
                    width: 38,
                    height: 38
                )


            Circle()
                .stroke(
                    Color.yellow,
                    lineWidth: 5
                )
                .frame(
                    width: 53,
                    height: 53
                )
                .scaleEffect(
                    flashPulse
                    ? 1.18
                    : 1
                )
                .opacity(
                    flashPulse
                    ? 0.25
                    : 0.70
                )
        }
        .offset(
            x: x,
            y: y
        )
    }


    // MARK: - Finger

    private var fingerGraphic: some View {

        ZStack {

            Capsule()
                .fill(
                    Color(
                        red: 0.88,
                        green: 0.66,
                        blue: 0.54
                    )
                )
                .frame(
                    width: 72,
                    height: 165
                )


            Capsule()
                .stroke(
                    Color.black.opacity(0.10),
                    lineWidth: 2
                )
                .frame(
                    width: 72,
                    height: 165
                )


            RoundedRectangle(
                cornerRadius: 13,
                style: .continuous
            )
            .fill(
                Color.white.opacity(0.30)
            )
            .frame(
                width: 37,
                height: 34
            )
            .offset(
                y: -50
            )
        }
        .rotationEffect(
            .degrees(-18)
        )
    }


    // MARK: - Button

    private var bottomButton: some View {

        Button {

            finishGuide()

        } label: {

            Text("Open Camera")
                .fontWeight(.semibold)
                .frame(
                    maxWidth: .infinity
                )
                .frame(
                    height: 52
                )
        }
        .buttonStyle(
            .borderedProminent
        )
        .tint(.red)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }


    // MARK: - Animation

    private func startAnimation() {

        fingerOpacity = 0

        fingerOffset =
            CGSize(
                width: 120,
                height: 150
            )


        withAnimation(
            .easeOut(
                duration: 0.35
            )
        ) {

            fingerOpacity = 1
        }


        withAnimation(
            .easeInOut(
                duration: 1.5
            )
            .repeatForever(
                autoreverses: true
            )
        ) {

            fingerOffset =
                targetFingerPosition
        }


        withAnimation(
            .easeInOut(
                duration: 0.8
            )
            .repeatForever(
                autoreverses: true
            )
        ) {

            cameraPulse = true
            flashPulse = true
        }
    }


    // MARK: - Finger Target

    private var targetFingerPosition: CGSize {

        switch layout {

        case .single:

            return CGSize(
                width: -48,
                height: -53
            )


        case .dualVertical:

            return CGSize(
                width: -57,
                height: -67
            )


        case .dualDiagonal:

            return CGSize(
                width: 15,
                height: 5
            )


        case .triple:

            return CGSize(
                width: -58,
                height: -68
            )
        }
    }


    // MARK: - Finish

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

private enum CameraGuideLayout {

    case single
    case dualVertical
    case dualDiagonal
    case triple
}


// MARK: - Camera Layout Detector

private enum CameraLayoutDetector {

    static func detect()
        -> CameraGuideLayout {

        let discovery =
            AVCaptureDevice
                .DiscoverySession(
                    deviceTypes: [
                        .builtInWideAngleCamera,
                        .builtInUltraWideCamera,
                        .builtInTelephotoCamera
                    ],
                    mediaType: .video,
                    position: .back
                )


        let devices =
            discovery.devices


        let hasWide =
            devices.contains {
                $0.deviceType
                    == .builtInWideAngleCamera
            }


        let hasUltraWide =
            devices.contains {
                $0.deviceType
                    == .builtInUltraWideCamera
            }


        let hasTelephoto =
            devices.contains {
                $0.deviceType
                    == .builtInTelephotoCamera
            }


        if hasWide &&
            hasUltraWide &&
            hasTelephoto {

            return .triple
        }


        if hasWide &&
            hasUltraWide {

            return .dualDiagonal
        }


        if hasWide &&
            hasTelephoto {

            return .dualVertical
        }


        return .single
    }
}


// MARK: - Preview

struct CameraPlacementGuideView_Previews:
    PreviewProvider {

    static var previews:
        some View {

        CameraPlacementGuideView {

        }
    }
}
