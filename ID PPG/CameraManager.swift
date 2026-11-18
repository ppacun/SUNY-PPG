//
//  CameraView.swift
//  ID PPG
//
//  Created by Dylan Gonzalez on 29/9/2026.
//
import AVFoundation

class CameraManager: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let CFPS = 60
    let session = AVCaptureSession()
    let minimumSeconds = 3.0//var for dynamic timming
    private var cameraDevice: AVCaptureDevice?
    private var isRecording = false
    private var csvURL: URL?
    @Published var lastCSVURL: URL?
    @Published var avgRed: Int = 0
    @Published var avgGreen: Int = 0
    @Published var avgBlue: Int = 0
    @Published var centerRed: Int = 0
    @Published var centerGreen: Int = 0
    @Published var centerBlue: Int = 0
    @Published var leftRed: Int = 0
    @Published var leftGreen: Int = 0
    @Published var leftBlue: Int = 0
    @Published var rightRed: Int = 0
    @Published var rightGreen: Int = 0
    @Published var rightBlue: Int = 0
    @Published var topRed: Int = 0
    @Published var topGreen: Int = 0
    @Published var topBlue: Int = 0
    @Published var bottomRed: Int = 0
    @Published var bottomGreen: Int = 0
    @Published var bottomBlue: Int = 0
    
    // for the integration from dylans camera code to mine (yaren's) pulse signal processor code
    // Track B: Pulse signal processing
    @Published var estimatedBPM: Double?
    @Published var signalScore: Double = 0
    @Published var finalQualityPCT: Double = 0
    @Published var finalQualityLabel: String = "Poor Signal"
    private var fingerCovered = false //this is for the signal quality, to make sure the finge ris positioned correctly during reading
    @Published var filteredWaves: [Double] = []

    private let pulseProcessor = PulseSignalProcessor()
    private let bpmStabilizer = BPMStabilizer()
    private let beatDetector = PPGBeatDetector()
    
    private let signalQualityAnalyzer = SignalQualityAnalyzer()
    
    @Published var latestDetectedBeatTime: TimeInterval?
    private var previousBeatTime : TimeInterval?
    private var latestBPMforQuality: Double?
    private var pulseSamples: [PPGSample] = []
    private var frameCounter = 0
    private var waveFrameCounter = 0 //to prevent laggy waveform
    //end of the code i added for integration- yaren
    private var scrollingWaveBuffer: [Double] = []
    private var lastDisplayedWaveTime: TimeInterval?
    private var waveformBaseline: Double?
    private let cameraQueue = DispatchQueue(label: "camera.queue")

    override init() {
        super.init()
        setupCamera()
    }
    //also for integration:
    
    // Track B: Receive RGB measurements from the camera
    private func processPulseSample(
        timestamp: TimeInterval,
        red: Int,
        green: Int,
        blue: Int
    ) {
        let sample = PPGSample(
            timestamp: timestamp,
            red: Double(red),
            green: Double(green),
            blue: Double(blue)
        )

        pulseSamples.append(sample)

        // Keep the most recent 12 seconds
        pulseSamples.removeAll {
            timestamp - $0.timestamp > 12.0
        }
        waveFrameCounter += 1
        if waveFrameCounter >= 3 {
            waveFrameCounter = 0
            if pulseSamples.count >= 151,
               let resampled = pulseProcessor.resample(pulseSamples) {
                let detrended = pulseProcessor.detrend(resampled)
                let filtered = pulseProcessor.bandpassFilter(detrended)
                guard let firstSample = pulseSamples.first else { return }
                let waveformStartTime = firstSample.timestamp
                let filterDelaySamples = 75
                let finalCount = max(0, filtered.count - filterDelaySamples)
                
                for i in 0..<finalCount {
                    let sampleTime = waveformStartTime + Double(i) / pulseProcessor.sampleRate
                    if let lastTime = lastDisplayedWaveTime, sampleTime <= lastTime + 0.0001 {
                        continue
                    }
                    let value = filtered[i]
                    scrollingWaveBuffer.append(value)
                    lastDisplayedWaveTime = sampleTime
                    
                    //a pulse peak from the filtered PPG signal
                    if let detectedTime = beatDetector.process(
                        value: value,
                        time: sampleTime
                    ) {
                        //check the time between detected pulse peaks
                        if let previous = previousBeatTime {
                            let interval = detectedTime - previous

                            //send beat interval to Signal Quality during recording
                            if isRecording, let bpm = latestBPMforQuality {
                                signalQualityAnalyzer.addBeatInterval(interval, bpm: bpm)
                            }
                        }

                        previousBeatTime = detectedTime
                        
                        DispatchQueue.main.async {
                            self.latestDetectedBeatTime = detectedTime
                        }
                    }
                }
                if scrollingWaveBuffer.count > 150 {
                    scrollingWaveBuffer.removeFirst(scrollingWaveBuffer.count - 150)
                }
                let displayedWaves = scrollingWaveBuffer
                DispatchQueue.main.async {
                    self.filteredWaves = displayedWaves
                }
            }
        }

        frameCounter += 1

        // Process approximately once every 30 frames
        guard frameCounter >= 30 else {
            return
        }

        frameCounter = 0

        // Wait until at least 10 seconds of data is available
        guard let first = pulseSamples.first,
              timestamp - first.timestamp >= minimumSeconds else {//made dynamic
            return
        }


        let result = pulseProcessor.estimate(
            from: pulseSamples
        )

        // Smooth BPM and reject sudden jumps
        let stableBPM = result.flatMap {
            bpmStabilizer.stabilize($0.bpm)
        }
        //store bpm for beat consistency
        latestBPMforQuality = stableBPM
        //sending fft and bpm calculaytion to signalquality analyzer
        if isRecording, let result = result, let bpm = stableBPM {
            signalQualityAnalyzer.add(
                fftScore: result.signalScore,
                bpm: bpm,
                fingerCovered: fingerCovered,
                timestamp: timestamp
            )
        }
        DispatchQueue.main.async {
            self.estimatedBPM = stableBPM
            self.signalScore = result?.signalScore ?? 0
        }

    }
    //end of added code

    private func saveReading(
        avgRed: Int,
        avgGreen: Int,
        avgBlue: Int
    ) {
        guard isRecording,
              let url = csvURL else {
            return
        }

        let timestamp = Date().timeIntervalSince1970

        let row = "\(timestamp),\(avgRed),\(avgGreen),\(avgBlue)\n"

        guard let data = row.data(using: .utf8) else {
            return
        }

        do {
            let fileHandle = try FileHandle(forWritingTo: url)

            fileHandle.seekToEndOfFile()
            fileHandle.write(data)

            try fileHandle.close()

        } catch {
            print("Could not write CSV:", error)
        }
    }
    //finger coverage info from readingview for the signal quality check
    func updateFingerCoverage(_ covered: Bool) {
        cameraQueue.async {
            self.fingerCovered = covered
            if self.isRecording {
                self.signalQualityAnalyzer.addFingerCoverage(covered)
            }
        }
    }
    
    func startRecording() {
        cameraQueue.async {
            self.pulseSamples.removeAll()
            self.bpmStabilizer.reset()
            self.beatDetector.reset()
            self.previousBeatTime = nil
            self.latestBPMforQuality = nil
            self.signalQualityAnalyzer.reset()

            self.frameCounter = 0
            self.waveFrameCounter = 0
            self.scrollingWaveBuffer.removeAll()
            self.lastDisplayedWaveTime = nil

            DispatchQueue.main.async {
                self.estimatedBPM = nil
                self.signalScore = 0
                self.filteredWaves = []
                self.latestDetectedBeatTime = nil
                self.finalQualityPCT = 0
                self.finalQualityLabel = "Poor Signal"
            }
        }
        let documents = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]

        let fileName = "PPG_\(Int(Date().timeIntervalSince1970)).csv"
        let url = documents.appendingPathComponent(fileName)

        csvURL = url
        lastCSVURL = url

        let header = "timestamp,avgRed,avgGreen,avgBlue\n"

        do {
            try header.write(
                to: url,
                atomically: true,
                encoding: .utf8
            )

            isRecording = true

            print("Recording started:")
            print(url)

        } catch {
            print("Could not create CSV:", error)
        }
    }
    func lockCameraSettings() {
        guard let device = cameraDevice else { return }

        do {
            try device.lockForConfiguration()

            if device.isExposureModeSupported(.locked) {
                device.exposureMode = .locked
            }

            if device.isWhiteBalanceModeSupported(.locked) {
                device.whiteBalanceMode = .locked
            }

            if device.isFocusModeSupported(.locked) {
                device.focusMode = .locked
            }

            device.unlockForConfiguration()

        } catch {
            print("Could not lock camera settings:", error)
        }
    }
    func stopRecording() {
        isRecording = false

        if let url = csvURL {
            print("Recording stopped:")
            print(url)
        }
    }
    //to get the final signal quality after the reading ends
    func finishRecording(completion: @escaping () -> Void) {
        cameraQueue.async {
            self.isRecording = false

            let quality = self.signalQualityAnalyzer.finalQuality()

            DispatchQueue.main.async {
                self.finalQualityPCT = quality.percent
                self.finalQualityLabel = quality.label
                completion()
            }
        }
    }
    
    private func setupCamera() {
        session.beginConfiguration()
        session.sessionPreset = .low
        guard let camera = AVCaptureDevice.default(
            .builtInWideAngleCamera,
            for: .video,
            position: .back
        ) else {
            return
        }

        cameraDevice = camera

        do {
            let input = try AVCaptureDeviceInput(device: camera)

            if session.canAddInput(input) {
                session.addInput(input)
            }

        } catch {
            print("Camera input error:", error)
        }
        do{
            try camera.lockForConfiguration()
            camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(CFPS))
            camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale:  CMTimeScale(CFPS))
            camera.unlockForConfiguration()
        }catch{
            print("Could not set FPS to 30")
        }

        // Get raw video frames
        let videoOutput = AVCaptureVideoDataOutput()

        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String:
                kCVPixelFormatType_32BGRA
        ]

        videoOutput.alwaysDiscardsLateVideoFrames = true

        videoOutput.setSampleBufferDelegate(
            self,
            queue: cameraQueue
        )

        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        session.commitConfiguration()

        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {

        guard let pixelBuffer =
            CMSampleBufferGetImageBuffer(sampleBuffer)
        else {
            return
        }

        CVPixelBufferLockBaseAddress(
            pixelBuffer,
            .readOnly
        )

        guard let baseAddress =
            CVPixelBufferGetBaseAddress(pixelBuffer)
        else {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)
            return
        }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)

        // Center of camera frame
        let centerX = width / 2
        let centerY = height / 2

        let leftX = width / 4
        let rightX = (width * 3) / 4

        let topY = height / 4
        let bottomY = (height * 3) / 4

        let buffer = baseAddress.assumingMemoryBound(to: UInt8.self)
        
        //isntead of looking at five individual pixels, i'll try to look at five regions of pixels. that way the camera will collect more information
        func averageRegion(centerX: Int, centerY: Int, radius: Int = 10)
            -> (red: Double, green: Double, blue: Double) {

            var redSum = 0.0
            var greenSum = 0.0
            var blueSum = 0.0
            var count = 0

            // Stay within the camera frame boundaries.
            let minX = max(0, centerX - radius)
            let maxX = min(width - 1, centerX + radius)
            let minY = max(0, centerY - radius)
            let maxY = min(height - 1, centerY + radius)

            for y in minY...maxY {
                for x in minX...maxX {
                    let index = y * bytesPerRow + x * 4

                    // Camera pixel format: BGRA
                    blueSum += Double(buffer[index])
                    greenSum += Double(buffer[index + 1])
                    redSum += Double(buffer[index + 2])
                    count += 1
                }
            }

            let total = Double(count)

            return (
                red: redSum / total,
                green: greenSum / total,
                blue: blueSum / total
            )
        }
        //end of addition for region pixel. we were looking at 5 pixels per frame before now 2205 pixel camples across 5 regions

        func pixelIndex(x: Int, y: Int) -> Int {
            return y * bytesPerRow + x * 4
        }

        let centerPixelIndex = pixelIndex(
            x: centerX,
            y: centerY
        )

        let leftPixelIndex = pixelIndex(
            x: leftX,
            y: centerY
        )

        let rightPixelIndex = pixelIndex(
            x: rightX,
            y: centerY
        )

        let topPixelIndex = pixelIndex(
            x: centerX,
            y: topY
        )

        let bottomPixelIndex = pixelIndex(
            x: centerX,
            y: bottomY
        )

        // BGRA format
        let centerBlueValue = buffer[centerPixelIndex]
        let centerGreenValue = buffer[centerPixelIndex + 1]
        let centerRedValue = buffer[centerPixelIndex + 2]
        let leftBlueValue = buffer[leftPixelIndex]
        let leftGreenValue = buffer[leftPixelIndex + 1]
        let leftRedValue = buffer[leftPixelIndex + 2]
        let rightBlueValue = buffer[rightPixelIndex]
        let rightGreenValue = buffer[rightPixelIndex + 1]
        let rightRedValue = buffer[rightPixelIndex + 2]
        let topBlueValue = buffer[topPixelIndex]
        let topGreenValue = buffer[topPixelIndex + 1]
        let topRedValue = buffer[topPixelIndex + 2]
        let bottomBlueValue = buffer[bottomPixelIndex]
        let bottomGreenValue = buffer[bottomPixelIndex + 1]
        let bottomRedValue = buffer[bottomPixelIndex + 2]
        
        //replaced with the letAvg sections bceause avgR represented the average of five red pixels now avgR represents the average of 2205 red pixels
        let centerRegion = averageRegion(centerX: centerX, centerY: centerY)
        let leftRegion = averageRegion(centerX: leftX, centerY: centerY)
        let rightRegion = averageRegion(centerX: rightX, centerY: centerY)
        let topRegion = averageRegion(centerX: centerX, centerY: topY)
        let bottomRegion = averageRegion(centerX: centerX, centerY: bottomY)

        //combine the five regions
        let avgR = Int((centerRegion.red + leftRegion.red +
                        rightRegion.red + topRegion.red +
                        bottomRegion.red) / 5.0)

        let avgG = Int((centerRegion.green + leftRegion.green +
                        rightRegion.green + topRegion.green +
                        bottomRegion.green) / 5.0)

        let avgB = Int((centerRegion.blue + leftRegion.blue +
                        rightRegion.blue + topRegion.blue +
                        bottomRegion.blue) / 5.0)
        //end of addition

        CVPixelBufferUnlockBaseAddress(
            pixelBuffer,
            .readOnly
        )
        saveReading(
            avgRed: avgR,
            avgGreen: avgG,
            avgBlue: avgB
        )
        //adding here for the integration-yaren
        // Track B: Send live RGB measurements to BPM processor
        let timestamp = CMSampleBufferGetPresentationTimeStamp(
            sampleBuffer
        ).seconds

        if timestamp.isFinite {
            processPulseSample(
                timestamp: timestamp,
                red: avgR,
                green: avgG,
                blue: avgB
            )
        }
        //end of added code
        
        DispatchQueue.main.async {
            self.centerRed = Int(centerRedValue)
            self.centerGreen = Int(centerGreenValue)
            self.centerBlue = Int(centerBlueValue)
            self.rightRed = Int(rightRedValue)
            self.rightGreen = Int(rightGreenValue)
            self.rightBlue = Int(rightBlueValue)
            self.leftRed = Int(leftRedValue)
            self.leftGreen = Int(leftGreenValue)
            self.leftBlue = Int(leftBlueValue)
            self.bottomRed = Int(bottomRedValue)
            self.bottomGreen = Int(bottomGreenValue)
            self.bottomBlue = Int(bottomBlueValue)
            self.topRed = Int(topRedValue)
            self.topGreen = Int(topGreenValue)
            self.topBlue = Int(topBlueValue)
            self.avgRed = avgR
            self.avgGreen = avgG
            self.avgBlue = avgB
        }
    }

    func turnFlashlightOn() {
        guard let device = cameraDevice,
              device.hasTorch else {
            return
        }

        do {
            try device.lockForConfiguration()

            try device.setTorchModeOn(level: 0.25)

            device.unlockForConfiguration()

        } catch {
            print("Could not turn flashlight on:", error)
        }
    }

    func turnFlashlightOff() {
        guard let device = cameraDevice,
              device.hasTorch else {
            return
        }

        do {
            try device.lockForConfiguration()

            device.torchMode = .off

            device.unlockForConfiguration()

        } catch {
            print("Could not turn flashlight off:", error)
        }
    }
}
