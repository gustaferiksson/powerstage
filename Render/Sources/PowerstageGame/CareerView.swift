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

private struct Purse: View {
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
      if career.standings.isEmpty {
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
          BigButton(hud: hud, item: .season(season.number), title: "Start season \(season.number)", isMain: season.number == seasons.count)
        }
      }
    } else {
      BigButton(hud: hud, item: .rally, title: rallyTitle(career), isMain: true)
    }
    HStack(spacing: 14 * u) {
      BigButton(hud: hud, item: .garage, title: career.progress == nil ? "Garage" : "Service")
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

struct GarageScreen: View {
  let hud: Hud

  var body: some View {
    if let career = hud.career {
      let car = career.selected.setup.car
      VStack(alignment: .leading, spacing: 14 * u) {
        Purse(title: "Garage", career: career)
        HStack(spacing: 10 * u) { ForEach(CarId.allCases, id: \.self) { carCard($0, career) } }
        Label(text: figures(of: shownCar(career), career))
        ForEach(componentRows, id: \.self) { row in
          HStack(spacing: 10 * u) { ForEach(row, id: \.self) { partCard($0, car, career) } }
        }
        if let part = hud.openPart {
          HStack(spacing: 10 * u) { ForEach(0...Component.maxLevel, id: \.self) { levelCard(part, $0, career) } }
        } else if hud.isPainting {
          HStack(spacing: 10 * u) { ForEach(car.liveries, id: \.number) { liveryCard($0, career) } }
        } else {
          HStack(spacing: 10 * u) { ForEach(DamagePart.allCases, id: \.self) { repairCard($0, career) } }
        }
        Text(advice(career)).type(24, .demiBold).foregroundStyle(muted)
        Legend(rows: [[("A", hud.isPainting ? "Use" : hud.openPart == nil ? "Select" : "Buy or fit"), ("B", "Back")]])
      }
      .frame(width: 900 * u)
      .padding(.vertical, 24 * u)
      .padding(.horizontal, 30 * u)
      .panelled()
    }
  }

  private func shownCar(_ career: Career) -> CarId {
    if case .car(let car) = hud.selection { car } else { career.selected.setup.car }
  }

  private func figures(of car: CarId, _ career: Career) -> String {
    let spec = career.cars.first { $0.setup.car == car }?.spec ?? CarSetup(car).spec()
    let wheels = switch spec.drivetrain {
    case .front: "Front-wheel drive"
    case .rear: "Rear-wheel drive"
    case .all: "Four-wheel drive"
    }
    return "\(car.name)   \(Int((spec.power / 735.5).rounded())) hp   \(Int(spec.mass)) kg   \(wheels)"
  }

  private func carCard(_ car: CarId, _ career: Career) -> some View {
    let isUsed = career.selected.setup.car == car
    return MenuButton(hud: hud, item: .car(car), color: isUsed ? .white : .white.opacity(0.1)) {
      VStack(alignment: .leading, spacing: 7 * u) {
        Text(car.shortName).type(24)
        Text(isUsed ? "In use" : career.owns(car) ? "Owned" : formatMoney(car.price)).type(19, .demiBold)
      }
      .foregroundStyle(isUsed ? ink : career.owns(car) || career.money >= car.price ? .white : muted)
      .padding(12 * u)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func partCard(_ part: Component, _ car: CarId, _ career: Career) -> some View {
    let level = career.selected.setup[part]
    let bought = career.boughtLevel(of: part)
    let price = career.price(of: part)
    return MenuButton(hud: hud, item: .component(part), color: .white.opacity(hud.openPart == part ? 0.3 : 0.1)) {
      VStack(alignment: .leading, spacing: 9 * u) {
        Text(part.name(for: car)).type(23)
        HStack(spacing: 5 * u) {
          ForEach(0..<Component.maxLevel, id: \.self) { step in
            Color.white.opacity(step < level ? 1 : step < bought ? 0.45 : 0.18).frame(width: 26 * u, height: 8 * u)
          }
          Spacer(minLength: 0)
          Text(price.map(formatMoney) ?? "All bought").type(19, .demiBold).foregroundStyle((price ?? 0) > career.money ? muted : .white)
        }
      }
      .padding(12 * u)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func levelCard(_ part: Component, _ level: Int, _ career: Career) -> some View {
    let bought = career.boughtLevel(of: part)
    let isFitted = career.selected.setup[part] == level
    let price = level == bought + 1 ? career.price(of: part) : nil
    let status = isFitted ? "Fitted" : level <= bought ? "Bought" : price.map(formatMoney) ?? "Buy level \(level - 1) first"
    return MenuButton(hud: hud, item: .level(part, level), color: isFitted ? .white : .white.opacity(0.1)) {
      HStack {
        Text(level == 0 ? "Standard" : "Level \(level)").type(22)
        Spacer(minLength: 0)
        Text(status).type(19, .demiBold)
      }
      .foregroundStyle(isFitted ? ink : level <= bought || (price ?? .max) <= career.money ? .white : muted)
      .padding(12 * u)
      .frame(maxWidth: .infinity)
    }
  }

  private func liveryCard(_ livery: Livery, _ career: Career) -> some View {
    let isUsed = career.selected.livery == livery.number
    let isEarned = career.record(of: career.selected.setup.car).hasEarned(livery.number)
    return MenuButton(hud: hud, item: .livery(livery.number), color: isUsed ? .white : .white.opacity(0.1)) {
      HStack {
        Text(livery.name).type(22)
        Spacer(minLength: 0)
        if !isEarned { Image(systemName: "lock.fill").font(.system(size: 18 * u)) }
      }
      .foregroundStyle(isUsed ? ink : isEarned ? .white : muted)
      .padding(12 * u)
      .frame(maxWidth: .infinity)
    }
  }

  private func repairCard(_ part: DamagePart, _ career: Career) -> some View {
    let cost = career.repairCost(part)
    return MenuButton(hud: hud, item: .repair(part), color: cost > 0 ? red.opacity(0.55) : .white.opacity(0.1)) {
      HStack {
        Text("Repair \(part.rawValue)").type(22, .demiBold)
        Spacer(minLength: 0)
        Text(cost > 0 ? formatMoney(cost) : "Fine").type(22)
      }
      .padding(12 * u)
      .frame(maxWidth: .infinity)
    }
  }

  private func advice(_ career: Career) -> String {
    switch hud.selection {
    case .component(let part): return part.effect(for: career.selected.setup.car, level: career.selected.setup[part])
    case .level(let part, let level): return part.effect(for: career.selected.setup.car, level: level)
    case .livery(let livery): return career.record(of: career.selected.setup.car).hasEarned(livery) ? "Press A to use this livery." : CarRecord.task(for: livery)
    case .repair: return "Damage makes the car slower until it is repaired."
    case .car(let car):
      if career.selected.setup.car == car { return "The car you drive. Press A to change its livery." }
      if career.owns(car) { return career.progress == nil ? "Press A to use this car." : "You cannot change car during a rally." }
      if career.money < car.price { return "You need \(formatMoney(car.price - career.money)) more." }
      return hud.armed == .car(car) ? "Press A again to buy it." : "Press A to buy."
    default: return " "
    }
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
      if !rally.hasRetired {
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
