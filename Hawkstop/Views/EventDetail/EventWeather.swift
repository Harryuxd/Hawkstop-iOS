import SwiftUI
import CoreLocation
import WeatherKit
import HawkstopKit
import os

/// The forecast for the hour an event starts, at its building or, failing that, its campus.
struct EventForecast: Equatable, Sendable {
    let symbolName: String
    let celsius: Int
    let condition: String
}

/// One WeatherKit request per place per half hour, shared by every event at that place.
actor EventWeatherCache {
    static let shared = EventWeatherCache()
    private var entries: [String: (fetchedAt: Date, hours: [HourWeather], days: [DayWeather])] = [:]
    private(set) var attribution: WeatherAttribution?
    nonisolated static let log = Logger(subsystem: "ca.hawkstop.wlu", category: "Weather")

    func forecast(for event: CampusEvent, at coordinate: CLLocationCoordinate2D) async -> EventForecast? {
        // WeatherKit forecasts about ten days out; later events have no forecast yet.
        let horizon = Calendar.current.startOfDay(for: .now).addingTimeInterval(10 * 86_400)
        guard event.startDate < horizon else { return nil }
        let key = String(format: "%.2f,%.2f", coordinate.latitude, coordinate.longitude)
        let covered = entries[key]?.hours.last.map { $0.date >= event.startDate } ?? false
        if entries[key].map({ Date.now.timeIntervalSince($0.fetchedAt) > 1_800 }) != false || !covered {
            let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            // The default hourly query only reaches about a day ahead; ask through the event's start (WeatherKit serves ~10 days).
            let start = Calendar.current.startOfDay(for: .now)
            let end = min(max(event.startDate.addingTimeInterval(7_200), start.addingTimeInterval(86_400)), horizon)
            do {
                let (hourly, daily) = try await WeatherService.shared.weather(
                    for: location, including: .hourly(startDate: start, endDate: end), .daily(startDate: start, endDate: horizon))
                entries[key] = (.now, hourly.forecast, daily.forecast)
            } catch {
                Self.log.error("Forecast failed: \(error.localizedDescription, privacy: .public) \(String(describing: error), privacy: .public)")
                if entries[key] == nil { return nil }
            }
        }
        if attribution == nil {
            do { attribution = try await WeatherService.shared.attribution }
            catch { Self.log.error("Attribution failed: \(String(describing: error), privacy: .public)") }
        }
        // Apple requires its mark and legal link wherever its data appears, so no attribution means no forecast.
        guard attribution != nil, let entry = entries[key] else { return nil }
        if event.isAllDay || event.isTimeTBA {
            var toronto = Calendar(identifier: .gregorian)
            toronto.timeZone = TimeZone(identifier: "America/Toronto")!
            guard let day = entry.days.first(where: { toronto.isDate($0.date, inSameDayAs: event.startDate) }) else { return nil }
            return EventForecast(symbolName: day.symbolName, celsius: Self.celsius(day.highTemperature), condition: day.condition.description)
        }
        if let hour = entry.hours.min(by: { abs($0.date.timeIntervalSince(event.startDate)) < abs($1.date.timeIntervalSince(event.startDate)) }),
           abs(hour.date.timeIntervalSince(event.startDate)) <= 3_600 {
            return EventForecast(symbolName: hour.symbolName, celsius: Self.celsius(hour.temperature), condition: hour.condition.description)
        }
        var toronto = Calendar(identifier: .gregorian)
        toronto.timeZone = TimeZone(identifier: "America/Toronto")!
        guard let day = entry.days.first(where: { toronto.isDate($0.date, inSameDayAs: event.startDate) }) else { return nil }
        return EventForecast(symbolName: day.symbolName, celsius: Self.celsius(day.highTemperature), condition: day.condition.description)
    }

    #if DEBUG
    static func probe() async {
        let location = CLLocation(latitude: 43.4738, longitude: -80.5274)
        do {
            let current = try await WeatherService.shared.weather(for: location, including: .current)
            print("WEATHER PROBE ok: \(current.symbolName) \(current.temperature.converted(to: .celsius))")
        } catch {
            print("WEATHER PROBE failed: \(error.localizedDescription) | \(String(describing: error))")
        }
        do {
            let attribution = try await WeatherService.shared.attribution
            print("WEATHER PROBE attribution ok: \(attribution.serviceName)")
        } catch {
            print("WEATHER PROBE attribution failed: \(String(describing: error))")
        }
    }
    #endif

    private static func celsius(_ value: Measurement<UnitTemperature>) -> Int {
        Int(value.converted(to: .celsius).value.rounded())
    }
}

/// Condition symbol with the temperature beneath it; hidden until a forecast exists for the event's start.
struct EventWeatherBadge: View {
    @Environment(VenueMapStore.self) private var maps
    let event: CampusEvent
    @Binding var hasForecast: Bool
    @State private var forecast: EventForecast?
    /// Reserve the badge's height before the async forecast arrives, so it fades in without shifting the title down.
    @ScaledMetric(relativeTo: .title3) private var reservedHeight = 66

    var body: some View {
        // A ZStack, not a Group: an empty Group renders nothing, so its `.task` would never start.
        ZStack {
            Color.clear.frame(width: 0, height: 0)
            if let forecast {
                VStack(spacing: 6) {
                    Image(systemName: forecast.symbolName)
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: 30, weight: .regular))
                        .foregroundStyle(.white)
                        .frame(height: 34)
                    Text("\(forecast.celsius)°C")
                        .font(.openSans(.title3))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Forecast \(forecast.condition), \(forecast.celsius) degrees Celsius")
                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .top)))
            }
        }
        .frame(minHeight: expectsForecast ? reservedHeight : 0, alignment: .top)
        .animation(.easeInOut(duration: 0.4), value: forecast)
        .task(id: "\(event.id)|\(coordinate.map { "\($0.latitude),\($0.longitude)" } ?? "")") {
            guard event.isUpcoming(), let coordinate else { forecast = nil; hasForecast = false; return }
            forecast = await EventWeatherCache.shared.forecast(for: event, at: coordinate)
            hasForecast = forecast != nil
        }
    }

    /// Mirrors the fetch's preconditions so we only hold space for events that can actually show a forecast.
    private var expectsForecast: Bool {
        guard event.isUpcoming(), coordinate != nil else { return false }
        let horizon = Calendar.current.startOfDay(for: .now).addingTimeInterval(10 * 86_400)
        return event.startDate < horizon
    }

    private var coordinate: CLLocationCoordinate2D? {
        let venue = LaurierPlaces.resolve(event.venue, hints: [event.buildingName])
        if venue.hasPhysicalLocation || venue.latitude != nil, let coordinate = maps.coordinate(for: venue) { return coordinate }
        return campusCoordinate
    }

    /// Online events keep their campus forecast only when no building is known; online-only listings show none.
    private var campusCoordinate: CLLocationCoordinate2D? {
        let place = (event.venue.name + " " + event.venue.streetAddress).lowercased()
        guard !place.contains("online"), !place.contains("zoom"), !place.contains("virtual") else { return nil }
        switch event.venue.city.lowercased() {
        case let city where city.contains("brantford"): return CLLocationCoordinate2D(latitude: 43.1404, longitude: -80.2634)
        case let city where city.contains("waterloo"): return CLLocationCoordinate2D(latitude: 43.4738, longitude: -80.5274)
        case let city where city.contains("milton"): return CLLocationCoordinate2D(latitude: 43.5183, longitude: -79.8774)
        default: return nil
        }
    }
}

/// Apple Weather's mark and legal link, required wherever WeatherKit data is shown.
struct WeatherAttributionRow: View {
    @State private var attribution: WeatherAttribution?
    var body: some View {
        // A ZStack, not a Group: an empty Group renders nothing, so its `.task` would never start.
        ZStack {
            Color.clear.frame(width: 0, height: 0)
            if let attribution {
                Link(destination: attribution.legalPageURL) {
                    HStack(spacing: 6) {
                        AsyncImage(url: attribution.combinedMarkDarkURL) { image in
                            image.resizable().scaledToFit()
                        } placeholder: { Text(attribution.serviceName) }
                        .frame(height: 14)
                        Text("Weather data sources").underline()
                    }
                    .font(.openSans(.caption2)).foregroundStyle(.white.opacity(0.55))
                }
                .accessibilityLabel("\(attribution.serviceName) weather data sources")
            }
        }
        .task { attribution = await EventWeatherCache.shared.attribution }
    }
}
