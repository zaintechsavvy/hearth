import Foundation

extension DemoHome {
    private static let toronto = WeatherPlace(name: "Toronto", latitude: 43.65, longitude: -79.38)
    private static let lisbon = WeatherPlace(name: "Lisbon", latitude: 38.72, longitude: -9.14)
    private static let sampleStops = [TransitStop(key: "sample:king-spadina", name: "King St at Spadina"), TransitStop(key: "sample:union", name: "Union Station")]

    static var everyday: DemoArea {
        func tile(_ id: String, _ kind: String, _ size: TileSize, _ cell: (Int, Int), _ options: TileOptions = TileOptions()) -> SavedTile {
            SavedTile(id: "tile-\(id)", kind: kind, size: size, options: options, at: ["8": Cell(column: cell.0, row: cell.1)])
        }
        var here = TileOptions(), away = TileOptions(), one = TileOptions(), both = TileOptions()
        here.place = toronto
        away.place = lisbon
        away.units = "F"
        one.stops = [sampleStops[0]]
        both.stops = sampleStops
        let now = Date()
        let reminders = [
            Reminder(id: "r1", title: "Book the furnace service", dueAt: ISO8601.string(now.addingTimeInterval(-3 * 3600))),
            Reminder(id: "r2", title: "Pick up dry cleaning", dueAt: ISO8601.string(now.addingTimeInterval(5 * 3600))),
            Reminder(id: "r3", title: "Renew library books", dueAt: ISO8601.string(now.addingTimeInterval(2 * 86_400))),
            Reminder(id: "r4", title: "Water the herb garden"),
            Reminder(id: "r5", title: "Order more coffee beans"),
            Reminder(id: "r6", title: "Call about the gutters", doneAt: ISO8601.string(now.addingTimeInterval(-86_400))),
        ]
        return DemoArea(
            page: DashboardPage(id: "everyday", name: "Everyday", layout: [
                tile("weather-week", "weather", TileSize(4, 2), (0, 0), here),
                tile("clock-large", "clock", TileSize(2, 2), (4, 0)),
                tile("weather-today", "weather", TileSize(2, 2), (6, 0), away),
                tile("calendar-agenda", "calendar", TileSize(2, 3), (0, 2)),
                tile("reminders-list", "reminders", TileSize(2, 3), (2, 2)),
                tile("departures-board", "departures", TileSize(4, 2), (4, 2), both),
                tile("weather-now", "weather", TileSize(2, 1), (4, 4), here),
                tile("clock-card", "clock", TileSize(2, 1), (6, 4)),
                tile("calendar-wide", "calendar", TileSize(4, 2), (0, 5)),
                tile("departures-few", "departures", TileSize(2, 2), (4, 5), one),
                tile("reminders-short", "reminders", TileSize(2, 2), (6, 5)),
                tile("calendar-next", "calendar", TileSize(2, 2), (0, 7)),
                tile("weather-setup", "weather", TileSize(2, 1), (2, 7)),
            ]),
            data: ["reminders": JSONValue(reminders)],
            perform: { home, name, args in
                var items: [Reminder] = home.value("reminders") ?? []
                switch name {
                case "addReminder":
                    guard let title = args.first?["title"]?.string else { throw APIError(status: 400, message: "Write the reminder first.") }
                    items.insert(Reminder(id: UUID().uuidString, title: title, dueAt: args.first?["dueAt"]?.string), at: 0)
                case "setReminderDone":
                    guard let id = args.first?.string, let index = items.firstIndex(where: { $0.id == id }) else { return DemoReply() }
                    items[index].doneAt = args[1].bool == true ? ISO8601.string(Date()) : nil
                case "removeReminder":
                    items.removeAll { $0.id == args.first?.string }
                case "saveLayout":
                    guard let layout = args.first?.decode([SavedTile].self), let page = args[1].string else { return nil }
                    home.setLayout(layout, page: page)
                    return DemoReply()
                default:
                    return nil
                }
                home.set("reminders", items)
                return DemoReply()
            }
        )
    }

    static func reminders(_ home: DemoHome) -> [Reminder] {
        let items: [Reminder] = home.value("reminders") ?? []
        let open = items.filter { $0.doneAt == nil }.sorted { ($0.dueAt ?? "~") < ($1.dueAt ?? "~") }
        return open + items.filter { $0.doneAt != nil }.sorted { ($0.doneAt ?? "") > ($1.doneAt ?? "") }
    }

    static func forecast(_ place: WeatherPlace) -> Forecast {
        let warm = place.latitude < 40
        let base = warm ? 16.0 : 3.0
        let codes = warm ? [1, 0, 2, 3, 61, 1, 0] : [2, 3, 71, 0, 1, 61, 3]
        let calendar = Calendar.current
        let hour = calendar.dateInterval(of: .hour, for: Date())?.start ?? Date()
        let wall = DateFormatter()
        wall.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let hourly = (0..<12).map { index -> Forecast.Hour in
            let time = hour.addingTimeInterval(Double(index) * 3600)
            let angle: Double = Double(calendar.component(.hour, from: time) - 9) / 24 * 2 * Double.pi
            let curve: Double = sin(angle)
            return Forecast.Hour(time: wall.string(from: time), temperature: base + curve * 4, code: index < 4 ? codes[0] : index < 8 ? 3 : codes[2])
        }
        let daily = (0..<7).map { index -> Forecast.Day in
            let high: Double = base + 4 + Double(index % 3) * 1.5 - (index == 2 ? 3 : 0)
            let low: Double = base - 4 + Double(index % 2)
            let rain: Double = [61, 71].contains(codes[index]) ? 70 : index == 3 ? 30 : 10
            return Forecast.Day(date: LocalDay.key(Date().addingTimeInterval(Double(index) * 86_400)), high: high, low: low, code: codes[index], rain: rain)
        }
        let day = (7...17).contains(calendar.component(.hour, from: Date()))
        return Forecast(timezone: TimeZone.current.identifier, current: Forecast.Now(temperature: hourly[0].temperature, feelsLike: hourly[0].temperature - 2.5, humidity: warm ? 62 : 74, wind: warm ? 14 : 22, code: codes[0], day: day, time: hourly[0].time),
                        hourly: hourly, daily: daily)
    }

    static func places(_ query: String) -> PlaceList {
        let all = [
            PlaceChoice(name: "Toronto", region: "Ontario, Canada", latitude: 43.65, longitude: -79.38),
            PlaceChoice(name: "Lisbon", region: "Lisbon, Portugal", latitude: 38.72, longitude: -9.14),
            PlaceChoice(name: "London", region: "England, United Kingdom", latitude: 51.51, longitude: -0.13),
            PlaceChoice(name: "Los Angeles", region: "California, United States", latitude: 34.05, longitude: -118.24),
            PlaceChoice(name: "Tokyo", region: "Tokyo, Japan", latitude: 35.69, longitude: 139.69),
            PlaceChoice(name: "Vancouver", region: "British Columbia, Canada", latitude: 49.28, longitude: -123.12),
        ]
        return PlaceList(places: all.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.region.localizedCaseInsensitiveContains(query) })
    }

    static func agenda(_ home: DemoHome) -> Agenda {
        let today = Calendar.current.startOfDay(for: Date())
        func at(_ day: Int, _ hour: Double, _ length: Double = 1) -> (String, String) {
            let start = today.addingTimeInterval(Double(day) * 86_400 + hour * 3600)
            return (ISO8601.string(start), ISO8601.string(start.addingTimeInterval(length * 3600)))
        }
        func event(_ id: String, _ calendar: String, _ title: String, _ day: Int, _ hour: Double?, _ length: Double = 1, location: String? = nil) -> CalendarEvent {
            guard let hour else {
                let key = LocalDay.key(today.addingTimeInterval(Double(day) * 86_400 + 43_200))
                return CalendarEvent(id: id, calendarId: calendar, title: title, start: key, end: key, allDay: true, location: location)
            }
            let (start, end) = at(day, hour, length)
            return CalendarEvent(id: id, calendarId: calendar, title: title, start: start, end: end, allDay: false, location: location)
        }
        return Agenda(calendars: [.init(id: "family", name: "Family", color: "rose"), .init(id: "work", name: "Alex's work", color: "blue")], events: [
            event("e1", "family", "Recycling pickup", 0, nil),
            event("e2", "work", "Design review", 0, 10, location: "Room 4"),
            event("e3", "family", "Dentist for Sam", 0, 15.5, location: "Queen St Dental"),
            event("e4", "family", "Dinner reservation", 0, 19, 2, location: "Bar Isabel"),
            event("e5", "work", "Planning", 1, 9.5, 1.5),
            event("e6", "family", "Swim lesson", 1, 17),
            event("e7", "family", "Sam's birthday", 3, nil),
            event("e8", "family", "Furnace service", 4, 8, 2),
            event("e9", "family", "Flight to Lisbon", 9, nil),
        ], errors: [])
    }

    static func departures(_ stops: [TransitStop]) -> [Departure] {
        let routes: [(String, String, String, Double)] = [("504", "#da251d", "King to Dundas West", 2), ("1", "#f8c300", "Line 1 to Vaughan", 3), ("510", "#da251d", "Spadina to Union", 5),
                                                          ("504", "#da251d", "King to Broadview", 9), ("6", "#0082c9", "Bay to Dupont", 12), ("1", "#f8c300", "Line 1 to Finch", 14),
                                                          ("510", "#da251d", "Spadina to Spadina Station", 18), ("504", "#da251d", "King to Dundas West", 24), ("6", "#0082c9", "Bay to Queens Quay", 31), ("1", "#f8c300", "Line 1 to Vaughan", 38)]
        let minute = floor(Date().timeIntervalSince1970 / 60) * 60
        return routes.enumerated().map { index, route in
            Departure(id: "d\(index)", stop: stops[index % max(1, stops.count)].name, route: route.0, color: route.1, headsign: route.2,
                      at: ISO8601.string(Date(timeIntervalSince1970: minute + route.3 * 60)), live: index % 3 != 2, delay: nil, canceled: index == 5)
        }
    }

    static func stops(_ query: String) -> StopList {
        let all = [
            StopChoice(key: "sample:king-spadina", name: "King St at Spadina", code: "4321", distance: 180, routes: ["504", "510"]),
            StopChoice(key: "sample:union", name: "Union Station", code: nil, distance: 950, routes: ["1", "6"]),
            StopChoice(key: "sample:queen-spadina", name: "Queen St at Spadina", code: "4312", distance: 420, routes: ["501", "510"]),
            StopChoice(key: "sample:st-andrew", name: "St Andrew Station", code: nil, distance: 1300, routes: ["1"]),
        ]
        return StopList(stops: query.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(query) }, near: true)
    }
}
