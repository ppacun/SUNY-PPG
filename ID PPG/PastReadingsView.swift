//
//  PastReadingsView.swift
//  ID PPG
//
//  Created by Mamadou Wague on 10/29/2026

import SwiftUI
import Charts

enum ReadingActivity: String, CaseIterable, Codable {
    case none = "None"
    case light = "Light"
    case heavy = "Heavy"
}

struct SavedReading: Identifiable, Codable, Equatable {
    var id = UUID()
    let date: Date
    let bpm: Double
    let confidence: Double
    let activity: ReadingActivity
}

// Saved readings live in UserDefaults as JSON, newest reading is always first in `readings`.
final class ReadingStore: ObservableObject {
    static let shared = ReadingStore()

    @Published private(set) var readings: [SavedReading] = []
    private let key = "savedReadings"

    init() { load() }

    func add(bpm: Double, confidence: Double, activity: ReadingActivity, date: Date = Date()) {
        let reading = SavedReading(date: date, bpm: bpm, confidence: confidence, activity: activity)
        readings.insert(reading, at: 0)
        persist()
    }

    func delete(at offsets: IndexSet) {
        readings.remove(atOffsets: offsets)
        persist()
    }

    func deleteAll() {
        readings.removeAll()
        persist()
    }

    // Average BPM across all saved readings (nil if none).
    var averageBPM: Double? {
        guard !readings.isEmpty else { return nil }
        return readings.map(\.bpm).reduce(0, +) / Double(readings.count)
    }

    // Standard deviation of saved BPMs (nil with fewer than 2 readings).
    var standardDeviation: Double? {
        guard readings.count >= 2, let mean = averageBPM else { return nil }
        let sumSquares = readings.map { pow($0.bpm - mean, 2) }.reduce(0, +)
        return (sumSquares / Double(readings.count - 1)).squareRoot()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([SavedReading].self, from: data)
        else { return }
        readings = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(readings) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// Low / Strong / High compared with the resting range for the user's age.
enum RangeStatus {
    case low, strong, high

    init(bpm: Double, age: Double) {
        let range = heartRange(age: Int(age))
        let rounded = Int(bpm.rounded())
        if range.contains(rounded) {
            self = .strong
        } else if rounded < range.lowerBound {
            self = .low
        } else {
            self = .high
        }
    }

    var label: String {
        switch self {
        case .low: return "Low"
        case .strong: return "Strong"
        case .high: return "High"
        }
    }

    var color: Color {
        switch self {
        case .low: return .blue
        case .strong: return .green
        case .high: return .red
        }
    }
}

enum VarianceLevel {
    case low, moderate, high

    init(standardDeviation: Double) {
        if standardDeviation < 6 {
            self = .low
        } else if standardDeviation < 12 {
            self = .moderate
        } else {
            self = .high
        }
    }

    var label: String {
        switch self {
        case .low: return "Low"
        case .moderate: return "Moderate"
        case .high: return "High"
        }
    }

    var color: Color {
        switch self {
        case .low: return .green
        case .moderate: return .orange
        case .high: return .red
        }
    }
}

// Time window shown on the Past Readings graph.
enum ReadingRange: String, CaseIterable, Identifiable {
    case week = "Week"
    case month = "30 Days"
    case all = "All Time"

    var id: String { rawValue }

    // Number of days back from now (nil = no limit).
    var days: Int? {
        switch self {
        case .week: return 7
        case .month: return 30
        case .all: return nil
        }
    }

    var caption: String {
        switch self {
        case .week: return "Past 7 days"
        case .month: return "Past 30 days"
        case .all: return "All time"
        }
    }
}

//Past Readings screen
struct PastReadingsView: View {
    @ObservedObject private var store = ReadingStore.shared
    @AppStorage("patientAge") private var patientAge = 18.0
    @State private var confirmDeleteAll = false
    @State private var selectedReadingID: UUID?
    @State private var range: ReadingRange = .month
    @State private var activityFilter: ReadingActivity? = nil

    var body: some View {
        VStack(spacing: 0) {
            summaryHeader
                .padding()

            // Filters + graph (hidden until something is saved)
            if !store.readings.isEmpty {
                graphCard
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }

            Divider()

            if store.readings.isEmpty {
                Spacer()
                Text("No saved readings yet.\nTake a heart rate and tap Save.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                // allows the list to scroll
                List {
                    ForEach(store.readings) { reading in
                        ReadingRow(
                            reading: reading,
                            status: RangeStatus(bpm: reading.bpm, age: patientAge)
                        )
                    }
                    .onDelete { store.delete(at: $0) }
                }
                .listStyle(.plain)
            }
        }
        // Clear the graph selection if a reading is added or deleted, or when leaving the screen
        .onChange(of: store.readings.count) { _ in
            selectedReadingID = nil
        }
        // A filter change can remove the selected dot, so clear the selection
        .onChange(of: range) { _ in
            selectedReadingID = nil
        }
        .onChange(of: activityFilter) { _ in
            selectedReadingID = nil
        }
        .onDisappear {
            selectedReadingID = nil
        }
        .navigationTitle("Past Readings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button("Delete all readings", role: .destructive) {
                        confirmDeleteAll = true
                    }
                    .disabled(store.readings.isEmpty)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .toolbar {
            
            ToolbarItem(
                placement:
                        .navigationBarLeading
            ) {
                
                NavigationLink {
                    
                    HomeView()
                        .navigationBarBackButtonHidden()
                    
                } label: {
                    
                    Image(
                        systemName:
                            "chevron.left"
                    )
                }
            }
        }
        .confirmationDialog(
            "Delete all saved readings?",
            isPresented: $confirmDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete all", role: .destructive) { store.deleteAll() }
        }
    }

    // Readings that match the chosen time range and activity (newest first).
    private var filteredReadings: [SavedReading] {
        let cutoff = range.days.flatMap {
            Calendar.current.date(byAdding: .day, value: -$0, to: Date())
        }
        return store.readings.filter { reading in
            if let cutoff, reading.date < cutoff { return false }
            if let activityFilter, reading.activity != activityFilter { return false }
            return true
        }
    }

    private func graphCaption(count: Int) -> String {
        var parts = [range.caption]
        if let activityFilter { parts.append(activityFilter.rawValue) }
        parts.append("\(count) \(count == 1 ? "reading" : "readings")")
        return parts.joined(separator: " · ")
    }

    private var graphCard: some View {
        let filtered = filteredReadings
        let chipOptions: [ReadingActivity?] = [nil] + ReadingActivity.allCases.map { Optional($0) }

        return VStack(spacing: 10) {
            Picker("Time range", selection: $range) {
                ForEach(ReadingRange.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 6) {
                ForEach(chipOptions, id: \.self) { option in
                    ActivityChip(
                        title: option?.rawValue ?? "All",
                        isSelected: activityFilter == option
                    ) {
                        activityFilter = option
                    }
                }
                Spacer(minLength: 0)
            }

            if filtered.isEmpty {
                Text("No readings in this range.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
            } else {
                ReadingsGraph(
                    readings: filtered,
                    age: patientAge,
                    range: range,
                    caption: graphCaption(count: filtered.count),
                    selectedID: $selectedReadingID
                )
            }
        }
        .padding(12)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
        )
    }

    // Average circle, variance, and the Recommendations button.
    private var summaryHeader: some View {
        HStack(spacing: 16) {
            let avgColor = store.averageBPM
                .map { RangeStatus(bpm: $0, age: patientAge).color } ?? .gray

            Text(store.averageBPM.map { String(Int($0.rounded())) } ?? "--")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(avgColor)
                .frame(width: 84, height: 84)
                .background(avgColor.opacity(0.12))
                .clipShape(Circle())
                .overlay(Circle().stroke(avgColor, lineWidth: 4))

            VStack(alignment: .leading, spacing: 6) {
                Text("Your Average")
                    .font(.headline)

                HStack(spacing: 6) {
                    Text("Variance")
                    if let sd = store.standardDeviation {
                        let level = VarianceLevel(standardDeviation: sd)
                        Text(level.label)
                            .bold()
                            .foregroundStyle(level.color)
                    } else {
                        Text("--").foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)

                NavigationLink {
                    HealthRecommendationsView()
                } label: {
                    Text("Recommendations")
                        .font(.subheadline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.gray)
                        .clipShape(Capsule())
                }
            }
            Spacer()
        }
    }
}

// One saved reading: BPM circle, date / time / activity, and the Low / Strong / High label.
private struct ReadingRow: View {
    let reading: SavedReading
    let status: RangeStatus

    var body: some View {
        HStack(spacing: 16) {
            Text(String(Int(reading.bpm.rounded())))
                .font(.title2.bold())
                .foregroundStyle(status.color)
                .frame(width: 64, height: 64)
                .background(status.color.opacity(0.12))
                .clipShape(Circle())
                .overlay(Circle().stroke(status.color, lineWidth: 3))

            VStack(alignment: .leading, spacing: 2) {
                Text("Date: " + reading.date.formatted(date: .abbreviated, time: .omitted))
                Text("Time: " + reading.date.formatted(date: .omitted, time: .shortened))
                Text("Activity: " + reading.activity.rawValue)
            }
            .font(.subheadline)

            Spacer()

            Text(status.label)
                .font(.title3.bold())
                .foregroundStyle(status.color)
        }
        .padding(.vertical, 6)
    }
}

// Pill button used for the activity filter.
private struct ActivityChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color(uiColor: .systemBackground) : Color.primary)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(Capsule().fill(isSelected ? Color.primary : Color.clear))
                .overlay(Capsule().stroke(Color.secondary.opacity(0.4), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// save popup (shown from ResultsView)
struct SaveReadingSheet: View {
    let bpm: Double
    let onSave: (ReadingActivity, Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var activity: ReadingActivity = .none
    private let now = Date()

    var body: some View {
        VStack(spacing: 20) {
            Text("Save this reading")
                .font(.title2.bold())

            VStack(spacing: 4) {
                Text(now.formatted(date: .complete, time: .omitted))
                Text(now.formatted(date: .omitted, time: .shortened))
                Text("\(Int(bpm.rounded())) BPM")
                    .font(.headline)
            }
            .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 12) {
                Text("Activity").font(.headline)
                ForEach(ReadingActivity.allCases, id: \.self) { option in
                    Button {
                        activity = option
                    } label: {
                        HStack {
                            Image(systemName: activity == option ? "largecircle.fill.circle" : "circle")
                            Text(option.rawValue)
                            Spacer()
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }
            .frame(maxWidth: 260)

            Button {
                onSave(activity, now)
                dismiss()
            } label: {
                Text("Save").frame(maxWidth: 200)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Button("Cancel", role: .cancel) { dismiss() }
        }
        .padding()
        .presentationDetents([.medium])
    }
}

// How each activity looks on the graph: its own color and marker shape.
extension ReadingActivity {
    var chartColor: Color {
        switch self {
        case .none: return .primary
        case .light: return .orange
        case .heavy: return .purple
        }
    }

    var chartSymbol: BasicChartSymbolShape {
        switch self {
        case .none: return .circle
        case .light: return .square
        case .heavy: return .diamond
        }
    }

    var legendSymbol: String {
        switch self {
        case .none: return "circle.fill"
        case .light: return "square.fill"
        case .heavy: return "diamond.fill"
        }
    }
}

// Line graph of the (already filtered) readings: real dates on the x-axis.
private struct ReadingsGraph: View {
    let readings: [SavedReading]
    let age: Double
    let range: ReadingRange
    let caption: String
    @Binding var selectedID: UUID?

    @State private var isTouching = false
    @State private var movedFar = false
    @State private var selectionAtTouchStart: UUID?

    private var activitiesShown: [ReadingActivity] {
        ReadingActivity.allCases.filter { activity in
            readings.contains { $0.activity == activity }
        }
    }

    private func series(for activity: ReadingActivity) -> [SavedReading] {
        readings
            .filter { $0.activity == activity }
            .sorted { $0.date < $1.date }
    }

    // X-axis window: Week / 30 Days end now; All Time starts at the oldest reading.
    private func timeWindow(now: Date) -> (start: Date, end: Date) {
        if let days = range.days {
            let start = Calendar.current.date(byAdding: .day, value: -days, to: now)
                ?? now.addingTimeInterval(-Double(days) * 86_400)
            return (start, now)
        }
        let oldest = readings.map(\.date).min() ?? now
        return (min(oldest, now.addingTimeInterval(-86_400)), now)
    }

    // Y-axis follows the data with padding, in steps of 10.
    private func yDomain(for readings: [SavedReading]) -> ClosedRange<Double> {
        let values = readings.map { $0.bpm }

        guard let low = values.min(),
              let high = values.max() else {
            return 50...90
        }

        if high - low < 10 {
            let start = (((low + high) / 2 - 10) / 10).rounded(.down) * 10
            return start...(start + 20)
        }

        let padding = max(5.0, (high - low) * 0.15)
        let lower = ((low - padding) / 10).rounded(.down) * 10
        let upper = ((high + padding) / 10).rounded(.up) * 10
        return lower...upper
    }

    var body: some View {
        let now = Date()
        let window = timeWindow(now: now)
        let span = max(window.end.timeIntervalSince(window.start), 1)
        let pad = span * 0.06
        let xDomain = window.start.addingTimeInterval(-pad)...window.end.addingTimeInterval(pad)
        let tickCount = range == .week ? 4 : 5
        let xTicks: [Date] = (0..<tickCount).map { i in
            window.start.addingTimeInterval(span * Double(i) / Double(tickCount - 1))
        }

        let domain = yDomain(for: readings)
        let middle = (domain.lowerBound + domain.upperBound) / 2
        let yTicks = [domain.lowerBound, middle, domain.upperBound]
        let selected = readings.first { $0.id == selectedID }
        let dotSize: CGFloat = readings.count > 12 ? 22 : 40
        let shown = activitiesShown

        VStack(spacing: 8) {

            readoutCard(for: selected)

            Chart {
                if let sel = selected {
                    RuleMark(x: .value("Date", sel.date))
                        .foregroundStyle(Color.secondary.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))

                    PointMark(
                        x: .value("Date", sel.date),
                        y: .value("BPM", sel.bpm)
                    )
                    .symbolSize(450)
                    .foregroundStyle(sel.activity.chartColor.opacity(0.22))
                }
                
                ForEach(shown, id: \.self) { activity in
                    ForEach(series(for: activity)) { reading in
                        LineMark(
                            x: .value("Date", reading.date),
                            y: .value("BPM", reading.bpm),
                            series: .value("Activity", activity.rawValue)
                        )
                        .foregroundStyle(activity.chartColor)
                        .lineStyle(
                            StrokeStyle(
                                lineWidth: 2.2,
                                lineCap: .round,
                                lineJoin: .round
                            )
                        )
                    }
                }

                ForEach(readings) { reading in
                    PointMark(
                        x: .value("Date", reading.date),
                        y: .value("BPM", reading.bpm)
                    )
                    .symbol(reading.activity.chartSymbol)
                    .symbolSize(reading.id == selected?.id ? 110 : dotSize)
                    .foregroundStyle(reading.activity.chartColor)
                }
            }
            .chartXScale(domain: xDomain)
            .chartYScale(domain: domain)
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: xTicks) { _ in
                    AxisValueLabel(
                        format: Date.FormatStyle.dateTime.month(.abbreviated).day()
                    )
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: yTicks) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geo in
                    let plotFrame = geo[proxy.plotAreaFrame]

                    ZStack {
                        Path { path in
                            path.move(to: CGPoint(x: plotFrame.minX, y: plotFrame.minY - 6))
                            path.addLine(to: CGPoint(x: plotFrame.minX, y: plotFrame.maxY + 6))
                            path.move(to: CGPoint(x: plotFrame.maxX, y: plotFrame.minY - 6))
                            path.addLine(to: CGPoint(x: plotFrame.maxX, y: plotFrame.maxY + 6))
                        }
                        .stroke(
                            Color.primary,
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                        )
                        .allowsHitTesting(false)

                        // Touch layer over the whole chart
                        Rectangle()
                            .fill(Color.clear)
                            .contentShape(Rectangle())
                            .gesture(
                                touchGesture(proxy: proxy, plotFrame: plotFrame)
                            )
                    }
                }
            }
            .frame(height: 190)
            .accessibilityLabel(
                "Graph of your \(readings.count) heart rate readings"
            )

            HStack(spacing: 16) {
                ForEach(shown, id: \.self) { activity in
                    HStack(spacing: 5) {
                        Image(systemName: activity.legendSymbol)
                            .font(.system(size: 9))
                            .foregroundStyle(activity.chartColor)
                        Text(activity.rawValue)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Text(caption)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }

    // Details of the selected reading, shown above the graph.
    @ViewBuilder
    private func readoutCard(for reading: SavedReading?) -> some View {
        HStack {
            if let reading {
                let status = RangeStatus(bpm: reading.bpm, age: age)

                Text("\(Int(reading.bpm.rounded())) BPM · \(status.label)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(status.color)

                Spacer()

                Text(
                    reading.date.formatted(date: .abbreviated, time: .shortened)
                    + " · " + reading.activity.rawValue
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            } else {
                Text("Tap a point to see details")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 36)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.secondary.opacity(0.35), lineWidth: 1)
        )
    }

    // Touch down or slide: select the nearest dot.
    private func touchGesture(proxy: ChartProxy, plotFrame: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isTouching {
                    isTouching = true
                    movedFar = false
                    selectionAtTouchStart = selectedID
                }

                if abs(value.translation.width) > 10 ||
                    abs(value.translation.height) > 10 {
                    movedFar = true
                }

                if let reading = nearestReading(
                    to: value.location,
                    proxy: proxy,
                    plotFrame: plotFrame
                ) {
                    selectedID = reading.id
                }
            }
            .onEnded { value in
                if !movedFar,
                   let startID = selectionAtTouchStart,
                   let reading = nearestReading(
                       to: value.location,
                       proxy: proxy,
                       plotFrame: plotFrame
                   ),
                   reading.id == startID {
                    selectedID = nil
                }

                isTouching = false
                selectionAtTouchStart = nil
            }
    }

    // Closest dot to the finger, measured on screen (date and BPM position).
    private func nearestReading(
        to location: CGPoint,
        proxy: ChartProxy,
        plotFrame: CGRect
    ) -> SavedReading? {
        var best: SavedReading?
        var bestDistance = CGFloat.greatestFiniteMagnitude

        for reading in readings {
            guard let x = proxy.position(forX: reading.date),
                  let y = proxy.position(forY: reading.bpm) else {
                continue
            }

            let dx = plotFrame.minX + x - location.x
            let dy = plotFrame.minY + y - location.y
            let distance = dx * dx + dy * dy

            if distance < bestDistance {
                bestDistance = distance
                best = reading
            }
        }

        return best
    }
}

struct PastReadingsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            PastReadingsView()
        }
    }
}
// MARK: - Heart Rate Range

private func heartRange(
    age: Int
) -> ClosedRange<Int> {

    let minimum: Int

    switch age {

    case 0:
        minimum = 80

    case 1...2:
        minimum = 80

    case 3...5:
        minimum = 80

    case 6...12:
        minimum = 70

    default:
        minimum = 60
    }

    let maximum: Int

    if age >= 13 {
        maximum = Int(
            (208.0 - (0.7 * Double(age))).rounded()
        )
    } else {

        switch age {

        case 0:
            maximum = 160

        case 1...2:
            maximum = 130

        case 3...5:
            maximum = 110

        case 6...12:
            maximum = 100

        default:
            maximum = 100
        }
    }

    return minimum...maximum
}



