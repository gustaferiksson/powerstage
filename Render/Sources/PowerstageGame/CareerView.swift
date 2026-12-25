import PowerstageCore
import SwiftUI

let green = Color(red: 0.37, green: 0.88, blue: 0.56)

func formatMoney(_ amount: Int) -> String { "€ " + amount.formatted(.number.grouping(.automatic).locale(Locale(identifier: "sv_SE"))) }

extension CarId {
  var shortName: String {
    switch self {
    case .golf: "Golf GTI"
    case .volvo: "Volvo 240"
    case .escort: "Escort"
    case .delta: "Delta"
    case .impreza: "Impreza"
    case .yaris: "GR Yaris"
    }
  }
}

extension Course {
  var title: String { (length == .half ? "Half " : "") + stage.definition.name + (isNight ? ", night" : "") }
}

struct Purse: View {
  let title: String
  let career: Career

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(title.uppercased()).type(64, .heavyItalic)
      Spacer()
      Text(formatMoney(career.money)).type(44)
    }
  }
}

struct CareerScreen: View {
  let hud: Hud

  var body: some View {
    if let career = hud.career {
      VStack(alignment: .leading, spacing: 16 * u) {
        Purse(title: career.season.name, career: career)
        Label(text: "Season \(career.season.number), for \(career.season.cars.map(\.shortName).joined(separator: " or "))")
        HStack(alignment: .top, spacing: 28 * u) {
          VStack(alignment: .leading, spacing: 10 * u) {
            ForEach(career.season.rallies.indices, id: \.self) { index in RallyRow(career: career, index: index) }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          VStack(alignment: .leading, spacing: 16 * u) {
            standings(career)
            if let deal = career.progress?.deal {
              VStack(alignment: .leading, spacing: 8 * u) {
                Label(text: "\(deal.sponsor), \(formatMoney(deal.reward))")
                Text(deal.goal.text + (deal.goal == .lightDamage ? ", now \(Int(career.worn * 100)) %" : "")).type(24)
              }
            }
          }
          .frame(width: 370 * u)
        }
        buttons(career)
        Legend(rows: [[("A", "Select"), ("B", "Back")]])
      }
      .frame(width: 880 * u)
      .padding(.vertical, 26 * u)
      .padding(.horizontal, 32 * u)
      .panelled()
    }
  }

  @ViewBuilder private func standings(_ career: Career) -> some View {
    VStack(spacing: 5 * u) {
      if career.standings.isEmpty, career.progress?.again == nil {
        ForEach(career.championship) { TableRow(position: $0.position, name: $0.name, value: "\($0.points) p", isPlayer: $0.isPlayer) }
      } else {
        ForEach(career.standings) { TableRow(position: $0.position, name: $0.name, value: $0.gap == 0 ? formatTime($0.total) : String(format: "+%.1f", $0.gap), isPlayer: $0.isPlayer) }
      }
    }
  }

  @ViewBuilder private func buttons(_ career: Career) -> some View {
    let seasons = career.startableSeasons
    if !seasons.isEmpty {
      HStack(spacing: 14 * u) {
        ForEach(seasons.reversed(), id: \.number) { season in
          BigButton(hud: hud, item: .season(season.number), title: "\(career.driven(in: season.number).map { $0 < season.rallies.count } == true ? "Go on with" : "Start") season \(season.number)", isMain: season.number == seasons.count)
        }
      }
    } else {
      BigButton(hud: hud, item: .rally, title: rallyTitle(career), isMain: true)
    }
    HStack(spacing: 14 * u) {
      BigButton(hud: hud, item: .garage, title: career.progress == nil ? "Garage" : "Service")
      if career.progress == nil { BigButton(hud: hud, item: .seasons, title: "Seasons and results") }
      if career.progress != nil { BigButton(hud: hud, item: .retire, title: hud.armed == .retire ? "Press again to retire" : "Retire") }
    }
  }

  private func rallyTitle(_ career: Career) -> String {
    guard let rally = career.nextRally else { return "" }
    if let progress = career.progress {
      let penalty = career.nextPenalty > 0 ? ", \(Int(career.nextPenalty)) s penalty" : ""
      return "Drive stage \(progress.stage + 1) of \(rally.courses.count)\(penalty)"
    }
    return career.canEnter ? "Enter \(rally.name)" : "Get a \(career.season.cars.map(\.shortName).joined(separator: " or "))"
  }
}

private struct RallyRow: View {
  let career: Career
  let index: Int

  var body: some View {
    let rally = career.season.rallies[index]
    let isNext = index == career.rallyIndex
    VStack(alignment: .leading, spacing: 6 * u) {
      HStack {
        Text(rally.name).type(28)
        Spacer(minLength: 0)
        Label(text: index < career.rallyIndex ? "Done" : "\(rally.courses.count) stages", color: index < career.rallyIndex ? green : muted)
      }
      ForEach(isNext ? rally.courses.indices : 0..<0, id: \.self) { stage in
        let times = career.progress?.times ?? []
        HStack {
          Text(rally.courses[stage].title).type(21, .demiBold).foregroundStyle(muted)
          Spacer(minLength: 0)
          if times.indices.contains(stage) { Text(formatTime(times[stage])).type(21) }
        }
      }
    }
    .padding(12 * u)
    .background(.white.opacity(isNext ? 0.16 : 0.05), in: .rect(cornerRadius: 3 * u))
  }
}

private struct TableRow: View {
  let position: Int
  let name: String
  let value: String
  let isPlayer: Bool

  var body: some View {
    HStack(spacing: 12 * u) {
      Text("\(position)").type(22).frame(width: 24 * u, alignment: .trailing)
      Text(name).type(22, isPlayer ? .bold : .demiBold)
      Spacer(minLength: 0)
      Text(value).type(22)
    }
    .foregroundStyle(isPlayer ? ink : .white)
    .padding(.vertical, 6 * u)
    .padding(.horizontal, 12 * u)
    .background(isPlayer ? .white : .white.opacity(0.07), in: .rect(cornerRadius: 3 * u))
  }
}

struct ReportScreen: View {
  let hud: Hud

  var body: some View {
    let rally = hud.report?.rally ?? hud.retired
    let news = hud.report?.news ?? []
    HStack(alignment: .top, spacing: 32 * u) {
      standings(rally).frame(width: 640 * u)
      if rally != nil || !news.isEmpty {
        VStack(alignment: .leading, spacing: 22 * u) {
          if let rally { RallySummary(rally: rally) }
          NewsList(news: news)
          NextTrophy(hud: hud)
        }
        .frame(width: 520 * u, alignment: .leading)
      }
    }
    .padding(.vertical, 26 * u)
    .padding(.horizontal, 32 * u)
    .panelled()
  }

  private func standings(_ rally: RallyReport?) -> some View {
    VStack(alignment: .leading, spacing: 14 * u) {
      if let report = hud.report {
        Label(text: "Stage finished\(report.penalty > 0 ? ", with \(Int(report.penalty)) s penalty" : "")")
        HStack(alignment: .firstTextBaseline, spacing: 24 * u) {
          Text(formatTime(report.seconds)).type(80)
          Text("Place \(report.position) on the stage").type(28)
        }
      }
      VStack(spacing: 5 * u) {
        ForEach(rally?.standings ?? hud.report?.standings ?? []) { row in
          if !(row.isPlayer && rally?.hasRetired == true) {
            TableRow(position: row.position, name: "\(row.name), \(row.car.shortName)", value: row.gap == 0 ? formatTime(row.total) : String(format: "+%.1f", row.gap), isPlayer: row.isPlayer)
          }
        }
      }
      HStack(spacing: 16 * u) {
        BigButton(hud: hud, item: .carryOn, title: "Continue", isMain: true)
        if hud.mode == .finished { BigButton(hud: hud, item: .replay, title: "Replay") }
      }
    }
  }
}

private struct RallySummary: View {
  let rally: RallyReport

  var body: some View {
    VStack(alignment: .leading, spacing: 10 * u) {
      Text(rally.hasRetired ? "Retired from \(rally.name)" : "\(rally.name), place \(rally.position)").type(34)
      if rally.isAgain {
        if let previous = rally.previous { Text("Your best was place \(previous.position), \(formatTime(previous.total))").type(24, .demiBold) }
        if rally.prize > 0 { Text("A better place pays \(formatMoney(rally.prize))").type(24, .demiBold).foregroundStyle(green) }
      } else if !rally.hasRetired {
        Text("\(rally.points) \(rally.points == 1 ? "point" : "points") and \(formatMoney(rally.prize)) in prize money").type(24, .demiBold)
        if rally.stageWins > 0 { Text("\(rally.stageWins) stage \(rally.stageWins == 1 ? "win" : "wins"), \(formatMoney(rally.stageWinMoney))").type(24, .demiBold) }
      }
      if let deal = rally.deal {
        Text(rally.isDealMet ? "\(deal.sponsor) pays \(formatMoney(deal.reward))" : "\(deal.sponsor) pays nothing").type(24, .demiBold).foregroundStyle(rally.isDealMet ? green : muted)
        Text(deal.goal.text).type(21, .demiBold).foregroundStyle(muted)
      }
      if let season = rally.season {
        Text(season.isChampion ? "You are the champion" : "Place \(season.position) in the championship").type(34).foregroundStyle(season.isChampion ? green : .white)
        Text("Season bonus \(formatMoney(season.bonus))").type(24, .demiBold)
        if let next = season.unlocked { Text("\(next.name) is open").type(24, .demiBold) }
      }
    }
  }
}
