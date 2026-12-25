import PowerstageCore
import SwiftUI

extension Medal {
  init?(trophyLevel: Int) {
    guard let medal = [Medal.bronze, .silver, .gold].first(where: { $0.level == trophyLevel }) else { return nil }
    self = medal
  }
}

/// What was just earned.
struct NewsList: View {
  let news: [News]

  var body: some View {
    VStack(alignment: .leading, spacing: 10 * u) {
      ForEach(news, id: \.self) { item in
        HStack(spacing: 12 * u) {
          switch item {
          case .trophy(let trophy, let level, let money):
            if let medal = Medal(trophyLevel: level) { MedalIcon(medal: medal, size: 26) }
            Text("\(trophy.name), \(formatMoney(money))").type(24)
          case .livery(let car, let livery):
            Image(systemName: "paintbrush.fill").font(.system(size: 24 * u)).foregroundStyle(green)
            Text("New \(car.shortName) livery, \(car.liveries[livery].name)").type(24)
          }
        }
      }
    }
  }
}

struct NextTrophy: View {
  let hud: Hud

  var body: some View {
    if let record = hud.career?.record, let trophy = record.next {
      Text("Next trophy: \(trophy.name.lowercased()), \(Int(record[trophy])) of \(Int(trophy.steps[record.level(of: trophy)]))").type(22, .demiBold).foregroundStyle(muted)
    }
  }
}

struct DealsScreen: View {
  let hud: Hud

  var body: some View {
    if let career = hud.career, let rally = career.nextRally {
      VStack(alignment: .leading, spacing: 16 * u) {
        Text(rally.name.uppercased()).type(64, .heavyItalic)
        Text("Choose a sponsor. It pays if you reach its goal in this rally.").type(26, .demiBold)
        VStack(spacing: 14 * u) {
          ForEach(career.offers.indices, id: \.self) { index in
            let deal = career.offers[index]
            MenuButton(hud: hud, item: .deal(index), color: .white.opacity(0.1)) {
              HStack {
                VStack(alignment: .leading, spacing: 9 * u) {
                  Text(deal.goal.text).type(32)
                  Text(deal.sponsor).type(22, .demiBold).foregroundStyle(muted)
                }
                Spacer(minLength: 20 * u)
                Text(formatMoney(deal.reward)).type(36)
              }
              .padding(.vertical, 18 * u)
              .padding(.horizontal, 20 * u)
            }
          }
        }
        .padding(.vertical, 8 * u)
        Legend(rows: [[("A", "Sign and start"), ("B", "Back")]])
      }
      .frame(width: 780 * u)
      .padding(.vertical, 26 * u)
      .padding(.horizontal, 32 * u)
      .panelled()
    }
  }
}

struct DailyScreen: View {
  let hud: Hud

  var body: some View {
    if let daily = hud.daily, let career = hud.career {
      let streak = career.streak(on: daily.day)
      let best = career.dailyBest(on: daily.day)
      VStack(alignment: .leading, spacing: 16 * u) {
        Text("STAGE OF THE DAY").type(64, .heavyItalic)
        Text("A new road every day, the same for everyone.").type(26, .demiBold)
        HStack(spacing: 40 * u) {
          fact("Surface", daily.course.stage.surfaceName + (daily.course.isNight ? ", night" : ""))
          fact("Length", daily.kilometres.map { String(format: "%.1f km", $0) } ?? " ")
          fact("Car, standard parts", daily.car.shortName)
        }
        .padding(.vertical, 6 * u)
        HStack(spacing: 14 * u) {
          ForEach([Medal.bronze, .silver, .gold], id: \.self) { medal in
            HStack(spacing: 12 * u) {
              MedalIcon(medal: medal, size: 34)
              VStack(alignment: .leading, spacing: 7 * u) {
                Text(daily.times[medal].map(formatTime) ?? " ").type(32)
                Text(formatMoney(career.dailyMoney(medal, streak: best == nil ? streak + 1 : max(1, streak)))).type(21, .demiBold).foregroundStyle(muted)
              }
              Spacer(minLength: 0)
            }
            .padding(14 * u)
            .frame(maxWidth: .infinity)
            .background(.white.opacity(career.dailyMedal(on: daily.day) == medal ? 0.24 : 0.07), in: .rect(cornerRadius: 3 * u))
          }
        }
        HStack(spacing: 40 * u) {
          fact("Your best today", best.map(formatTime) ?? "Not driven yet")
          fact("Days in a row", "\(streak)")
        }
        .padding(.vertical, 6 * u)
        BigButton(hud: hud, item: .driveDaily, title: daily.kilometres == nil ? "Measuring the road" : best == nil ? "Drive" : "Drive again", isMain: daily.kilometres != nil)
        Legend(rows: [[("A", "Drive"), ("B", "Back")]])
      }
      .frame(width: 780 * u, alignment: .leading)
      .padding(.vertical, 26 * u)
      .padding(.horizontal, 32 * u)
      .panelled()
    }
  }

  private func fact(_ name: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 7 * u) {
      Label(text: name)
      Text(value).type(34)
    }
  }
}

extension StageId {
  fileprivate var surfaceName: String {
    switch self {
    case .snow, .vargasen: "Snow"
    case .sand: "Sand"
    case .tarmac, .turini: "Tarmac"
    case .ouninpohja, .pasture: "Gravel"
    case .frost: "Snowy tarmac"
    }
  }
}

struct DriverScreen: View {
  let hud: Hud

  var body: some View {
    if let career = hud.career {
      let record = career.record
      VStack(alignment: .leading, spacing: 16 * u) {
        HStack(alignment: .firstTextBaseline) {
          Text("TROPHIES").type(64, .heavyItalic)
          Spacer()
          Text("\(Trophy.allCases.reduce(0) { $0 + record.level(of: $1) }) of \(Trophy.allCases.count * 3)").type(44)
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12 * u), count: 3), spacing: 12 * u) {
          ForEach(Trophy.allCases, id: \.self) { card($0, record) }
        }
        BigButton(hud: hud, item: .title, title: "Back")
      }
      .frame(width: 1000 * u)
      .padding(.vertical, 26 * u)
      .padding(.horizontal, 32 * u)
      .panelled()
    }
  }

  private func card(_ trophy: Trophy, _ record: DriverRecord) -> some View {
    let level = record.level(of: trophy)
    let next = trophy.steps[min(level, trophy.steps.count - 1)]
    let share = min(1, record[trophy] / next)
    return VStack(alignment: .leading, spacing: 11 * u) {
      HStack(spacing: 7 * u) {
        Text(trophy.name).type(23)
        Spacer(minLength: 0)
        ForEach(1..<4, id: \.self) { step in
          if let medal = Medal(trophyLevel: step) { MedalIcon(medal: medal, size: 20).opacity(step <= level ? 1 : 0.18).saturation(step <= level ? 1 : 0) }
        }
      }
      HStack(spacing: 12 * u) {
        GeometryReader { area in
          Color.white.opacity(0.16).overlay(alignment: .leading) { Color.white.frame(width: area.size.width * share) }
        }
        .frame(height: 7 * u)
        Text(level == trophy.steps.count ? "\(Int(record[trophy]))" : "\(Int(record[trophy])) of \(Int(next))").type(20, .demiBold)
      }
    }
    .padding(14 * u)
    .frame(maxWidth: .infinity)
    .background(.white.opacity(0.07), in: .rect(cornerRadius: 3 * u))
  }
}
